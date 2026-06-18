import Foundation

enum PairingMessageType: Int32 {
    case unknown = 0
    case pairingRequest = 10
    case pairingRequestAck = 11
    case pairingOption = 20
    case pairingOptionAck = 21
    case pairingConfiguration = 30
    case pairingConfigurationAck = 31
    case pairingSecret = 40
    case pairingSecretAck = 41
}

enum PairingStatus: Int32 {
    case unknown = 0
    case ok = 200
    case error = 400
    case badConfiguration = 401
    case badSecret = 402
}

enum PairingRole: Int32 {
    case unknown = 0
    case input = 1
    case output = 2
}

enum PairingEncodingType: Int32 {
    case unknown = 0
    case alphanumeric = 1
    case numeric = 2
    case hexadecimal = 3
    case qrCode = 4
}

struct PairingEncoding: ProtoMessage {
    var type: PairingEncodingType = .unknown
    var symbolLength: UInt32 = 0

    init() {}

    init(type: PairingEncodingType, symbolLength: UInt32) {
        self.type = type
        self.symbolLength = symbolLength
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1:
            let raw = Int32(truncatingIfNeeded: try reader.readVarint())
            type = PairingEncodingType(rawValue: raw) ?? .unknown
        case 2:
            symbolLength = UInt32(truncatingIfNeeded: try reader.readVarint())
        default:
            try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeEnum(field: 1, type)
        writer.writeUInt32(field: 2, symbolLength)
    }
}

struct PairingRequest: ProtoMessage {
    var serviceName: String = ""
    var clientName: String = ""

    init() {}

    init(serviceName: String, clientName: String) {
        self.serviceName = serviceName
        self.clientName = clientName
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: serviceName = try reader.readString()
        case 2: clientName = try reader.readString()
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeString(field: 1, serviceName)
        writer.writeString(field: 2, clientName)
    }
}

struct PairingRequestAck: ProtoMessage {
    var serverName: String = ""

    init() {}

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: serverName = try reader.readString()
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeString(field: 1, serverName)
    }
}

struct PairingOption: ProtoMessage {
    var inputEncodings: [PairingEncoding] = []
    var outputEncodings: [PairingEncoding] = []
    var preferredRole: PairingRole = .unknown

    init() {}

    init(
        inputEncodings: [PairingEncoding],
        outputEncodings: [PairingEncoding],
        preferredRole: PairingRole
    ) {
        self.inputEncodings = inputEncodings
        self.outputEncodings = outputEncodings
        self.preferredRole = preferredRole
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1:
            let bytes = try reader.readLengthDelimited()
            inputEncodings.append(try PairingEncoding(decoding: bytes))
        case 2:
            let bytes = try reader.readLengthDelimited()
            outputEncodings.append(try PairingEncoding(decoding: bytes))
        case 3:
            let raw = Int32(truncatingIfNeeded: try reader.readVarint())
            preferredRole = PairingRole(rawValue: raw) ?? .unknown
        default:
            try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        for encoding in inputEncodings {
            writer.writeSubmessage(field: 1, encoding)
        }
        for encoding in outputEncodings {
            writer.writeSubmessage(field: 2, encoding)
        }
        writer.writeEnum(field: 3, preferredRole)
    }
}

struct PairingConfiguration: ProtoMessage {
    var encoding: PairingEncoding = PairingEncoding()
    var clientRole: PairingRole = .unknown

    init() {}

    init(encoding: PairingEncoding, clientRole: PairingRole) {
        self.encoding = encoding
        self.clientRole = clientRole
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1:
            let bytes = try reader.readLengthDelimited()
            encoding = try PairingEncoding(decoding: bytes)
        case 2:
            let raw = Int32(truncatingIfNeeded: try reader.readVarint())
            clientRole = PairingRole(rawValue: raw) ?? .unknown
        default:
            try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeSubmessage(field: 1, encoding)
        writer.writeEnum(field: 2, clientRole)
    }
}

struct PairingSecret: ProtoMessage {
    var secret: Data = Data()

    init() {}

    init(secret: Data) {
        self.secret = secret
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: secret = try reader.readLengthDelimited()
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeBytes(field: 1, secret)
    }
}

struct PairingOuterMessage: ProtoMessage {
    var protocolVersion: UInt32 = 2
    var status: PairingStatus = .ok
    var pairingRequest: PairingRequest?
    var pairingRequestAck: PairingRequestAck?
    var pairingOption: PairingOption?
    var pairingConfiguration: PairingConfiguration?
    var pairingConfigurationAck: Bool = false
    var pairingSecret: PairingSecret?
    var pairingSecretAck: PairingSecret?

    init() {}

    init(status: PairingStatus = .ok, protocolVersion: UInt32 = 2) {
        self.status = status
        self.protocolVersion = protocolVersion
    }

    static func request(_ payload: PairingRequest) -> Self {
        var m = Self()
        m.pairingRequest = payload
        return m
    }

    static func option(_ payload: PairingOption) -> Self {
        var m = Self()
        m.pairingOption = payload
        return m
    }

    static func configuration(_ payload: PairingConfiguration) -> Self {
        var m = Self()
        m.pairingConfiguration = payload
        return m
    }

    static func secret(_ payload: PairingSecret) -> Self {
        var m = Self()
        m.pairingSecret = payload
        return m
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1:
            protocolVersion = UInt32(truncatingIfNeeded: try reader.readVarint())
        case 2:
            let raw = Int32(truncatingIfNeeded: try reader.readVarint())
            status = PairingStatus(rawValue: raw) ?? .unknown
        case 10:
            let bytes = try reader.readLengthDelimited()
            pairingRequest = try PairingRequest(decoding: bytes)
        case 11:
            let bytes = try reader.readLengthDelimited()
            pairingRequestAck = try PairingRequestAck(decoding: bytes)
        case 20:
            let bytes = try reader.readLengthDelimited()
            pairingOption = try PairingOption(decoding: bytes)
        case 30:
            let bytes = try reader.readLengthDelimited()
            pairingConfiguration = try PairingConfiguration(decoding: bytes)
        case 31:
            _ = try reader.readLengthDelimited()
            pairingConfigurationAck = true
        case 40:
            let bytes = try reader.readLengthDelimited()
            pairingSecret = try PairingSecret(decoding: bytes)
        case 41:
            let bytes = try reader.readLengthDelimited()
            pairingSecretAck = try PairingSecret(decoding: bytes)
        default:
            try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeUInt32(field: 1, protocolVersion)
        writer.writeEnum(field: 2, status)
        if let r = pairingRequest { writer.writeSubmessage(field: 10, r) }
        if let r = pairingRequestAck { writer.writeSubmessage(field: 11, r) }
        if let r = pairingOption { writer.writeSubmessage(field: 20, r) }
        if let r = pairingConfiguration { writer.writeSubmessage(field: 30, r) }
        if let r = pairingSecret { writer.writeSubmessage(field: 40, r) }
    }
}
