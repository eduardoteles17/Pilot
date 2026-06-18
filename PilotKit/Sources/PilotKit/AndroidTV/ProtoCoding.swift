import Foundation

enum ProtoWireType: Int {
    case varint = 0
    case fixed64 = 1
    case lengthDelimited = 2
    case fixed32 = 5
}

enum ProtoError: Error {
    case unexpectedEndOfData
    case varintOverflow
    case invalidUTF8
    case unknownWireType(Int)
    case unexpectedFieldNumber(Int)
}

struct ProtoWriter {
    private(set) var data = Data()

    mutating func writeVarint(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        data.append(UInt8(v))
    }

    mutating func writeTag(field: Int, wire: ProtoWireType) {
        writeVarint(UInt64((field << 3) | wire.rawValue))
    }

    mutating func writeString(field: Int, _ value: String) {
        guard !value.isEmpty else { return }
        let bytes = Data(value.utf8)
        writeTag(field: field, wire: .lengthDelimited)
        writeVarint(UInt64(bytes.count))
        data.append(bytes)
    }

    mutating func writeBytes(field: Int, _ value: Data) {
        guard !value.isEmpty else { return }
        writeTag(field: field, wire: .lengthDelimited)
        writeVarint(UInt64(value.count))
        data.append(value)
    }

    mutating func writeUInt32(field: Int, _ value: UInt32) {
        guard value != 0 else { return }
        writeTag(field: field, wire: .varint)
        writeVarint(UInt64(value))
    }

    mutating func writeInt32(field: Int, _ value: Int32) {
        guard value != 0 else { return }
        writeTag(field: field, wire: .varint)
        writeVarint(UInt64(UInt32(bitPattern: value)))
    }

    mutating func writeEnum<E: RawRepresentable>(field: Int, _ value: E) where E.RawValue == Int32 {
        writeInt32(field: field, value.rawValue)
    }

    mutating func writeSubmessage<M: ProtoMessage>(field: Int, _ message: M) {
        let nested = message.encoded()
        writeBytes(field: field, nested)
    }
}

struct ProtoReader {
    private let data: Data
    private var offset: Int

    init(_ data: Data) {
        self.data = data
        self.offset = data.startIndex
    }

    var isAtEnd: Bool { offset >= data.endIndex }

    mutating func readVarint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        repeat {
            guard offset < data.endIndex else { throw ProtoError.unexpectedEndOfData }
            let byte = data[offset]
            offset += 1
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
            if shift >= 64 { throw ProtoError.varintOverflow }
        } while true
    }

    mutating func readTag() throws -> (field: Int, wire: ProtoWireType)? {
        guard !isAtEnd else { return nil }
        let raw = try readVarint()
        let field = Int(raw >> 3)
        guard let wire = ProtoWireType(rawValue: Int(raw & 0x07)) else {
            throw ProtoError.unknownWireType(Int(raw & 0x07))
        }
        return (field, wire)
    }

    mutating func readLengthDelimited() throws -> Data {
        let length = Int(try readVarint())
        guard offset + length <= data.endIndex else { throw ProtoError.unexpectedEndOfData }
        let slice = data[offset..<(offset + length)]
        offset += length
        return Data(slice)
    }

    mutating func readString() throws -> String {
        let bytes = try readLengthDelimited()
        guard let s = String(data: bytes, encoding: .utf8) else {
            throw ProtoError.invalidUTF8
        }
        return s
    }

    mutating func skip(wire: ProtoWireType) throws {
        switch wire {
        case .varint: _ = try readVarint()
        case .lengthDelimited: _ = try readLengthDelimited()
        case .fixed64:
            guard offset + 8 <= data.endIndex else { throw ProtoError.unexpectedEndOfData }
            offset += 8
        case .fixed32:
            guard offset + 4 <= data.endIndex else { throw ProtoError.unexpectedEndOfData }
            offset += 4
        }
    }
}

protocol ProtoMessage {
    init()
    mutating func decode(field: Int, wire: ProtoWireType, reader: inout ProtoReader) throws
    func encode(into writer: inout ProtoWriter)
}

extension ProtoMessage {
    func encoded() -> Data {
        var writer = ProtoWriter()
        encode(into: &writer)
        return writer.data
    }

    init(decoding data: Data) throws {
        self.init()
        var reader = ProtoReader(data)
        while let tag = try reader.readTag() {
            try decode(field: tag.field, wire: tag.wire, reader: &reader)
        }
    }
}
