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

    /// Walks the certificate DER directly to pull RSA modulus + exponent.
    /// Avoids `SecKeyCopyExternalRepresentation`, which the system treats
    /// as a key "export" and prompts the user for their login-keychain
    /// password the first time it's called.
    private func publicKeyComponents() -> (modulus: Data, exponent: Data) {
        guard let result = ClientIdentity.extractRSAComponents(fromCertificateDER: certificateDER) else {
            return (Data(), Data())
        }
        return result
    }

    static func extractRSAComponents(fromCertificateDER der: Data) -> (modulus: Data, exponent: Data)? {
        guard let outer = try? DER.parse(Array(der)),
              case let .constructed(certFields) = outer.content else { return nil }
        let certFieldsArray = Array(certFields)
        guard !certFieldsArray.isEmpty else { return nil }

        let tbs = certFieldsArray[0]
        guard case let .constructed(tbsFields) = tbs.content else { return nil }
        let tbsArray = Array(tbsFields)

        // For our v3 certificates (with explicit [0] version): position 6 is
        // the SubjectPublicKeyInfo. Layout: [0] version, INTEGER serial,
        // AlgorithmIdentifier, issuer Name, Validity, subject Name, SPKI, ...
        guard tbsArray.count > 6 else { return nil }
        let spki = tbsArray[6]
        guard case let .constructed(spkiFields) = spki.content else { return nil }
        let spkiArray = Array(spkiFields)
        guard spkiArray.count >= 2 else { return nil }

        // The second SPKI field is a BIT STRING whose payload is a SEQUENCE
        // { modulus INTEGER, publicExponent INTEGER } per PKCS#1.
        guard case let .primitive(bitContent) = spkiArray[1].content else { return nil }
        let bitBytes = Array(bitContent)
        guard bitBytes.count > 1, bitBytes[0] == 0x00 else { return nil }
        let rsaPubKeyBytes = Array(bitBytes[1...])

        guard let rsaPub = try? DER.parse(rsaPubKeyBytes),
              case let .constructed(rsaFields) = rsaPub.content else { return nil }
        let rsaArray = Array(rsaFields)
        guard rsaArray.count >= 2,
              case let .primitive(modBytes) = rsaArray[0].content,
              case let .primitive(expBytes) = rsaArray[1].content else { return nil }

        var modulus = Array(modBytes)
        if modulus.first == 0x00 { modulus.removeFirst() }
        var exponent = Array(expBytes)
        if exponent.first == 0x00 { exponent.removeFirst() }
        return (Data(modulus), Data(exponent))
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
        let tag = labels.key.data(using: .utf8)!
        // Sweep both the legacy file-based keychain (default) and the modern
        // data-protection keychain; the previous key may live in either.
        for variant in [false, true] {
            var byLabel: [String: Any] = [
                kSecClass as String: kSecClassKey,
                kSecAttrLabel as String: labels.key
            ]
            var byTag: [String: Any] = [
                kSecClass as String: kSecClassKey,
                kSecAttrApplicationTag as String: tag
            ]
            if variant {
                byLabel[kSecUseDataProtectionKeychain as String] = true
                byTag[kSecUseDataProtectionKeychain as String] = true
            }
            SecItemDelete(byLabel as CFDictionary)
            SecItemDelete(byTag as CFDictionary)
        }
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
        guard let certData = UserDefaults.standard.data(forKey: certLabel) else {
            identityLogger.info("loadExisting(\(certLabel, privacy: .public)): no cert in UserDefaults")
            return nil
        }
        guard let secCert = SecCertificateCreateWithData(nil, certData as CFData) else {
            return nil
        }

        // The key lives in the data-protection keychain. Find it by matching
        // public-key bytes against the cert's public key.
        let keyQuery: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecUseDataProtectionKeychain as String: true,
            kSecReturnRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var keysRef: AnyObject?
        let keysStatus = SecItemCopyMatching(keyQuery as CFDictionary, &keysRef)
        guard keysStatus == errSecSuccess, let keys = keysRef as? [SecKey] else {
            identityLogger.info("loadExisting: data-protection key search status=\(keysStatus, privacy: .public)")
            return nil
        }

        guard let certPub = SecCertificateCopyKey(secCert) else { return nil }
        var certPubError: Unmanaged<CFError>?
        guard let certPubData = SecKeyCopyExternalRepresentation(certPub, &certPubError) as Data? else {
            return nil
        }

        for candidate in keys {
            guard let candidatePub = SecKeyCopyPublicKey(candidate) else { continue }
            var error: Unmanaged<CFError>?
            guard let candidateData = SecKeyCopyExternalRepresentation(candidatePub, &error) as Data? else {
                continue
            }
            if candidateData == certPubData {
                var identity: SecIdentity?
                let status = SecIdentityCreateWithCertificate(nil, secCert, &identity)
                identityLogger.info("loadExisting: identity status=\(status, privacy: .public)")
                if status == errSecSuccess, let identity {
                    return ClientIdentity(certificateDER: certData, secIdentity: identity)
                }
            }
        }
        return nil
    }

    private static func create(host: String, labels: (key: String, cert: String)) throws -> ClientIdentity {
        // Data-protection keychain — no UI ACL prompts, persists in the app's
        // sandbox container. Requires keychain-access-groups in entitlements
        // and a provisioning profile from Xcode's automatic signing.
        let keyGenAttrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048,
            kSecAttrLabel as String: labels.key,
            kSecUseDataProtectionKeychain as String: true,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrLabel as String: labels.key,
                kSecAttrApplicationTag as String: labels.key.data(using: .utf8)!,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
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
