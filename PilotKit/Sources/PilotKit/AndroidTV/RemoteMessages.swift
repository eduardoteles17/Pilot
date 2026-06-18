import Foundation

// Subset of remotemessage.proto sufficient to perform the handshake, respond
// to pings, and inject key events. Voice, IME, and app-link launching are
// intentionally omitted from this initial implementation.

enum RemoteDirection: Int32 {
    case unknown = 0
    case startLong = 1
    case endLong = 2
    case short = 3
}

public enum AndroidKeyCode: Int32, Sendable {
    case dpadUp = 19
    case dpadDown = 20
    case dpadLeft = 21
    case dpadRight = 22
    case dpadCenter = 23
    case back = 4
    case home = 3
    case mediaPlayPause = 85
    case mediaPrevious = 88
    case mediaNext = 87
    case volumeUp = 24
    case volumeDown = 25
    case volumeMute = 164
    case power = 26
}

struct RemoteDeviceInfo: ProtoMessage {
    var model: String = ""
    var vendor: String = ""
    var unknown1: Int32 = 0
    var unknown2: String = ""
    var packageName: String = ""
    var appVersion: String = ""

    init() {}

    init(unknown1: Int32 = 1, unknown2: String = "1", packageName: String = "atvremote", appVersion: String = "1.0.0") {
        self.unknown1 = unknown1
        self.unknown2 = unknown2
        self.packageName = packageName
        self.appVersion = appVersion
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: model = try reader.readString()
        case 2: vendor = try reader.readString()
        case 3: unknown1 = Int32(truncatingIfNeeded: try reader.readVarint())
        case 4: unknown2 = try reader.readString()
        case 5: packageName = try reader.readString()
        case 6: appVersion = try reader.readString()
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeString(field: 1, model)
        writer.writeString(field: 2, vendor)
        writer.writeInt32(field: 3, unknown1)
        writer.writeString(field: 4, unknown2)
        writer.writeString(field: 5, packageName)
        writer.writeString(field: 6, appVersion)
    }
}

struct RemoteConfigure: ProtoMessage {
    var code1: Int32 = 0
    var deviceInfo: RemoteDeviceInfo = RemoteDeviceInfo()

    init() {}

    init(code1: Int32, deviceInfo: RemoteDeviceInfo) {
        self.code1 = code1
        self.deviceInfo = deviceInfo
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: code1 = Int32(truncatingIfNeeded: try reader.readVarint())
        case 2:
            let bytes = try reader.readLengthDelimited()
            deviceInfo = try RemoteDeviceInfo(decoding: bytes)
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, code1)
        writer.writeSubmessage(field: 2, deviceInfo)
    }
}

struct RemoteSetActive: ProtoMessage {
    var active: Int32 = 0

    init() {}

    init(active: Int32) { self.active = active }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: active = Int32(truncatingIfNeeded: try reader.readVarint())
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, active)
    }
}

struct RemotePingRequest: ProtoMessage {
    var val1: Int32 = 0
    var val2: Int32 = 0

    init() {}

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: val1 = Int32(truncatingIfNeeded: try reader.readVarint())
        case 2: val2 = Int32(truncatingIfNeeded: try reader.readVarint())
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, val1)
        writer.writeInt32(field: 2, val2)
    }
}

struct RemotePingResponse: ProtoMessage {
    var val1: Int32 = 0

    init() {}

    init(val1: Int32) { self.val1 = val1 }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: val1 = Int32(truncatingIfNeeded: try reader.readVarint())
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, val1)
    }
}

struct RemoteKeyInject: ProtoMessage {
    var keyCode: Int32 = 0
    var direction: Int32 = 0

    init() {}

    init(keyCode: Int32, direction: RemoteDirection = .short) {
        self.keyCode = keyCode
        self.direction = direction.rawValue
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: keyCode = Int32(truncatingIfNeeded: try reader.readVarint())
        case 2: direction = Int32(truncatingIfNeeded: try reader.readVarint())
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, keyCode)
        writer.writeInt32(field: 2, direction)
    }
}

struct RemoteStart: ProtoMessage {
    var started: Bool = false

    init() {}

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: started = (try reader.readVarint()) != 0
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        if started {
            writer.writeTag(field: 1, wire: .varint)
            writer.writeVarint(1)
        }
    }
}

struct RemoteTextFieldStatus: ProtoMessage {
    var counterField: Int32 = 0
    var value: String = ""
    var start: Int32 = 0
    var end: Int32 = 0
    var label: String = ""

    init() {}

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: counterField = Int32(truncatingIfNeeded: try reader.readVarint())
        case 2: value = try reader.readString()
        case 3: start = Int32(truncatingIfNeeded: try reader.readVarint())
        case 4: end = Int32(truncatingIfNeeded: try reader.readVarint())
        case 6: label = try reader.readString()
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {}
}

struct RemoteImeShowRequest: ProtoMessage {
    var textFieldStatus: RemoteTextFieldStatus = RemoteTextFieldStatus()

    init() {}

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 2:
            let b = try reader.readLengthDelimited()
            textFieldStatus = try RemoteTextFieldStatus(decoding: b)
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {}
}

struct RemoteImeObject: ProtoMessage {
    var start: Int32 = 0
    var end: Int32 = 0
    var value: String = ""

    init() {}

    init(start: Int32, end: Int32, value: String) {
        self.start = start
        self.end = end
        self.value = value
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: start = Int32(truncatingIfNeeded: try reader.readVarint())
        case 2: end = Int32(truncatingIfNeeded: try reader.readVarint())
        case 3: value = try reader.readString()
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, start)
        writer.writeInt32(field: 2, end)
        writer.writeString(field: 3, value)
    }
}

struct RemoteEditInfo: ProtoMessage {
    var insert: Int32 = 0
    var textFieldStatus: RemoteImeObject = RemoteImeObject()

    init() {}

    init(insert: Int32, textFieldStatus: RemoteImeObject) {
        self.insert = insert
        self.textFieldStatus = textFieldStatus
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: insert = Int32(truncatingIfNeeded: try reader.readVarint())
        case 2:
            let b = try reader.readLengthDelimited()
            textFieldStatus = try RemoteImeObject(decoding: b)
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, insert)
        writer.writeSubmessage(field: 2, textFieldStatus)
    }
}

struct RemoteImeBatchEdit: ProtoMessage {
    var imeCounter: Int32 = 0
    var fieldCounter: Int32 = 0
    var editInfo: [RemoteEditInfo] = []

    init() {}

    init(imeCounter: Int32, fieldCounter: Int32, editInfo: [RemoteEditInfo]) {
        self.imeCounter = imeCounter
        self.fieldCounter = fieldCounter
        self.editInfo = editInfo
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: imeCounter = Int32(truncatingIfNeeded: try reader.readVarint())
        case 2: fieldCounter = Int32(truncatingIfNeeded: try reader.readVarint())
        case 3:
            let b = try reader.readLengthDelimited()
            editInfo.append(try RemoteEditInfo(decoding: b))
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeInt32(field: 1, imeCounter)
        writer.writeInt32(field: 2, fieldCounter)
        for info in editInfo {
            writer.writeSubmessage(field: 3, info)
        }
    }
}

struct RemoteAppLinkLaunchRequest: ProtoMessage {
    var appLink: String = ""

    init() {}

    init(appLink: String) { self.appLink = appLink }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1: appLink = try reader.readString()
        default: try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        writer.writeString(field: 1, appLink)
    }
}

struct RemoteMessage: ProtoMessage {
    var configure: RemoteConfigure?
    var setActive: RemoteSetActive?
    var pingRequest: RemotePingRequest?
    var pingResponse: RemotePingResponse?
    var keyInject: RemoteKeyInject?
    var imeBatchEdit: RemoteImeBatchEdit?
    var imeShowRequest: RemoteImeShowRequest?
    var start: RemoteStart?
    var appLinkLaunchRequest: RemoteAppLinkLaunchRequest?

    init() {}

    static func configure(_ payload: RemoteConfigure) -> Self {
        var m = Self()
        m.configure = payload
        return m
    }

    static func setActive(_ payload: RemoteSetActive) -> Self {
        var m = Self()
        m.setActive = payload
        return m
    }

    static func pingResponse(_ payload: RemotePingResponse) -> Self {
        var m = Self()
        m.pingResponse = payload
        return m
    }

    static func keyInject(_ payload: RemoteKeyInject) -> Self {
        var m = Self()
        m.keyInject = payload
        return m
    }

    static func imeBatchEdit(_ payload: RemoteImeBatchEdit) -> Self {
        var m = Self()
        m.imeBatchEdit = payload
        return m
    }

    static func appLinkLaunch(_ payload: RemoteAppLinkLaunchRequest) -> Self {
        var m = Self()
        m.appLinkLaunchRequest = payload
        return m
    }

    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws {
        switch field {
        case 1:
            let b = try reader.readLengthDelimited()
            configure = try RemoteConfigure(decoding: b)
        case 2:
            let b = try reader.readLengthDelimited()
            setActive = try RemoteSetActive(decoding: b)
        case 8:
            let b = try reader.readLengthDelimited()
            pingRequest = try RemotePingRequest(decoding: b)
        case 9:
            let b = try reader.readLengthDelimited()
            pingResponse = try RemotePingResponse(decoding: b)
        case 10:
            let b = try reader.readLengthDelimited()
            keyInject = try RemoteKeyInject(decoding: b)
        case 21:
            let b = try reader.readLengthDelimited()
            imeBatchEdit = try RemoteImeBatchEdit(decoding: b)
        case 22:
            let b = try reader.readLengthDelimited()
            imeShowRequest = try RemoteImeShowRequest(decoding: b)
        case 40:
            let b = try reader.readLengthDelimited()
            start = try RemoteStart(decoding: b)
        case 90:
            let b = try reader.readLengthDelimited()
            appLinkLaunchRequest = try RemoteAppLinkLaunchRequest(decoding: b)
        default:
            try reader.skip(wire: wire)
        }
    }

    func encode(into writer: inout ProtoWriter) {
        if let p = configure { writer.writeSubmessage(field: 1, p) }
        if let p = setActive { writer.writeSubmessage(field: 2, p) }
        if let p = pingResponse { writer.writeSubmessage(field: 9, p) }
        if let p = keyInject { writer.writeSubmessage(field: 10, p) }
        if let p = imeBatchEdit { writer.writeSubmessage(field: 21, p) }
        if let p = appLinkLaunchRequest { writer.writeSubmessage(field: 90, p) }
    }
}
