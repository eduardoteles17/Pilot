import Crypto
import Foundation
import os
import Security
import SwiftASN1
import X509
import _CryptoExtras

private let identityLogger = Logger(subsystem: "dev.pilot", category: "identity")

private final class IdentityCache: @unchecked Sendable {
    static let shared = IdentityCache()
    private let lock = OSAllocatedUnfairLock<[String: ClientIdentity]>(initialState: [:])

    func get(_ host: String) -> ClientIdentity? {
        lock.withLock { $0[host] }
    }
    func set(_ host: String, _ identity: ClientIdentity) {
        lock.withLock { $0[host] = identity }
    }
    func reset(_ host: String) {
        lock.withLock { $0.removeValue(forKey: host) }
    }
}

private func certFingerprintSHA1(_ der: Data) -> String {
    Data(Insecure.SHA1.hash(data: der)).hexString
}

/// A long-lived RSA-2048 keypair + self-signed X.509 certificate used as the
/// client identity for the Android TV Remote v2 TLS handshake. The certificate's
/// Common Name and Subject Alternative Name include the target TV's hostname —
/// the TV's pairing service uses those fields to recognise the client on later
/// (post-pairing) connections.
public struct ClientIdentity: @unchecked Sendable {
    public let certificateDER: Data
    public let secIdentity: SecIdentity

    public var rsaModulus: Data {
        publicKeyComponents().modulus
    }

    public var rsaExponent: Data {
        publicKeyComponents().exponent
    }

    private func publicKeyComponents() -> (modulus: Data, exponent: Data) {
        var cert: SecCertificate?
        SecIdentityCopyCertificate(secIdentity, &cert)
        guard let cert,
              let pub = SecCertificateCopyKey(cert) else {
            return (Data(), Data())
        }
        var error: Unmanaged<CFError>?
        guard let extRep = SecKeyCopyExternalRepresentation(pub, &error) as Data? else {
            return (Data(), Data())
        }
        let mod = ClientIdentity.unsignedBytes(of: extRep, fieldIndex: 0) ?? Data()
        let exp = ClientIdentity.unsignedBytes(of: extRep, fieldIndex: 1) ?? Data()
        return (mod, exp)
    }

    static func unsignedBytes(of pkcs1: Data, fieldIndex: Int) -> Data? {
        guard let parsed = try? DER.parse(Array(pkcs1)) else { return nil }
        guard case let .constructed(elements) = parsed.content else { return nil }
        let array = Array(elements)
        guard fieldIndex < array.count else { return nil }
        guard case let .primitive(integerBytes) = array[fieldIndex].content else { return nil }
        var bytes = Array(integerBytes)
        if bytes.first == 0x00 { bytes.removeFirst() }
        return Data(bytes)
    }
}

public enum ClientIdentityError: Error {
    case keyImportFailed(OSStatus)
    case certificateImportFailed
    case keychainAddFailed(OSStatus)
    case identityNotFound(OSStatus)
}

public enum ClientIdentityStore {
    /// Returns a client identity whose certificate's Common Name matches the
    /// given host. The identity is cached in memory for the lifetime of the
    /// process; this guarantees the pairing and control connections present
    /// the SAME cert to the TV (the TV's allowlist is keyed by exact bytes).
    public static func loadOrCreate(forHost host: String) throws -> ClientIdentity {
        if let cached = IdentityCache.shared.get(host) {
            let sha = certFingerprintSHA1(cached.certificateDER)
            identityLogger.info("cache hit \(host, privacy: .public) · sha1=\(sha, privacy: .public)")
            return cached
        }
        let labels = labels(for: host)
        if let existing = try loadExisting(certLabel: labels.cert) {
            let sha = certFingerprintSHA1(existing.certificateDER)
            identityLogger.info("loaded existing identity \(host, privacy: .public) · sha1=\(sha, privacy: .public)")
            IdentityCache.shared.set(host, existing)
            return existing
        }
        let new = try create(host: host, labels: labels)
        let sha = certFingerprintSHA1(new.certificateDER)
        identityLogger.info("CREATED NEW identity \(host, privacy: .public) · sha1=\(sha, privacy: .public)")
        IdentityCache.shared.set(host, new)
        return new
    }

    public static func reset(forHost host: String) {
        let labels = labels(for: host)
        SecItemDelete([
            kSecClass as String: kSecClassKey,
            kSecAttrLabel as String: labels.key
        ] as CFDictionary)
        UserDefaults.standard.removeObject(forKey: labels.cert)
        IdentityCache.shared.reset(host)
    }

    /// One-shot cleanup of leftover entries from previous Pilot builds whose
    /// labels don't match the current per-host scheme. Run at app launch so
    /// a fresh keychain state is reachable for new certs.
    public static func purgeLegacy() {
        let legacyLabels = ["dev.pilot.client.cert", "dev.pilot.client.key"]
        for label in legacyLabels {
            SecItemDelete([
                kSecClass as String: kSecClassCertificate,
                kSecAttrLabel as String: label
            ] as CFDictionary)
            SecItemDelete([
                kSecClass as String: kSecClassKey,
                kSecAttrLabel as String: label
            ] as CFDictionary)
        }
        // Also clear orphaned RSA keys / certs from CN=atvremote (the earliest
        // cert shape) — these are matched by issuer subject string, not label.
        SecItemDelete([
            kSecClass as String: kSecClassCertificate,
            kSecMatchSubjectContains as String: "atvremote"
        ] as CFDictionary)
    }

    private static func labels(for host: String) -> (key: String, cert: String) {
        let safe = host.replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "%", with: "_")
        return (key: "dev.pilot.client.key.\(safe)", cert: "dev.pilot.client.cert.\(safe)")
    }

    private static func loadExisting(certLabel: String) throws -> ClientIdentity? {
        // Cert DER lives in UserDefaults — Keychain's cert-by-label storage
        // is unreliable for kSecValueRef adds (the label gets silently
        // dropped). Cert material is public; only the private key needs
        // Keychain protection.
        guard let certData = UserDefaults.standard.data(forKey: certLabel) else {
            identityLogger.info("loadExisting(\(certLabel, privacy: .public)): no cert in UserDefaults")
            return nil
        }
        guard let secCert = SecCertificateCreateWithData(nil, certData as CFData) else {
            return nil
        }

        var identity: SecIdentity?
        let identityStatus = SecIdentityCreateWithCertificate(nil, secCert, &identity)
        identityLogger.info("loadExisting(\(certLabel, privacy: .public)): SecIdentityCreateWithCertificate status=\(identityStatus, privacy: .public)")
        guard identityStatus == errSecSuccess, let identity else { return nil }

        return ClientIdentity(certificateDER: certData, secIdentity: identity)
    }

    private static func create(host: String, labels: (key: String, cert: String)) throws -> ClientIdentity {
        let keyGenAttrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048,
            kSecAttrLabel as String: labels.key,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrLabel as String: labels.key,
                kSecAttrApplicationTag as String: labels.key.data(using: .utf8)!
            ]
        ]
        var keyGenError: Unmanaged<CFError>?
        guard let secKey = SecKeyCreateRandomKey(keyGenAttrs as CFDictionary, &keyGenError) else {
            throw (keyGenError?.takeRetainedValue() as? Error)
                ?? ClientIdentityError.keyImportFailed(0)
        }

        var exportError: Unmanaged<CFError>?
        guard let pkcs1 = SecKeyCopyExternalRepresentation(secKey, &exportError) as Data? else {
            throw (exportError?.takeRetainedValue() as? Error)
                ?? ClientIdentityError.keyImportFailed(0)
        }
        let rsaKey = try _RSA.Signing.PrivateKey(derRepresentation: pkcs1)
        let certKey = Certificate.PrivateKey(rsaKey)

        // Subject = single CN matching the TV's host. SAN repeats the host as
        // a DNS name. BasicConstraints with ca=true mirrors what
        // androidtvremote2's certificate_generator.py produces — required for
        // the TV to accept the cert on post-pairing connections.
        let subject = try DistinguishedName {
            CommonName(host)
        }

        let san = try SubjectAlternativeNames([.dnsName(host)])
        let basicConstraints = BasicConstraints.isCertificateAuthority(maxPathLength: 0)

        var extensions = Certificate.Extensions()
        try extensions.append(Certificate.Extension(basicConstraints, critical: false))
        try extensions.append(Certificate.Extension(san, critical: false))

        // Random 16-byte serial. Keychain identifies certs by (issuer, serial)
        // for duplicate detection; a fixed serial means every re-generation
        // collides with previously-stored certs and SecItemAdd rejects with
        // errSecDuplicateItem, breaking persistence across launches.
        var serialBytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<16 { serialBytes[i] = UInt8.random(in: 0...255) }
        serialBytes[0] = serialBytes[0] & 0x7F | 0x40  // positive, big-ish

        let now = Date()
        let cert = try Certificate(
            version: .v3,
            serialNumber: Certificate.SerialNumber(bytes: serialBytes),
            publicKey: certKey.publicKey,
            notValidBefore: now,
            notValidAfter: now.addingTimeInterval(60 * 60 * 24 * 365 * 10),
            issuer: subject,
            subject: subject,
            signatureAlgorithm: .sha256WithRSAEncryption,
            extensions: extensions,
            issuerPrivateKey: certKey
        )

        var serializer = DER.Serializer()
        try cert.serialize(into: &serializer)
        let certDER = Data(serializer.serializedBytes)

        guard let secCert = SecCertificateCreateWithData(nil, certDER as CFData) else {
            throw ClientIdentityError.certificateImportFailed
        }

        UserDefaults.standard.set(certDER, forKey: labels.cert)
        identityLogger.info("cert saved to UserDefaults (\(certDER.count, privacy: .public) bytes)")

        var identity: SecIdentity?
        let identityStatus = SecIdentityCreateWithCertificate(nil, secCert, &identity)
        guard identityStatus == errSecSuccess, let identity else {
            throw ClientIdentityError.identityNotFound(identityStatus)
        }

        return ClientIdentity(certificateDER: certDER, secIdentity: identity)
    }
}
