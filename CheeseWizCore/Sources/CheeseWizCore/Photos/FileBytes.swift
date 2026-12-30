import Foundation

/// A file's bytes, read without ever going past their end.
struct FileBytes {
    private let buffer: UnsafeRawBufferPointer
    var isLittleEndian = false

    init(_ buffer: UnsafeRawBufferPointer) {
        self.buffer = buffer
    }

    var count: Int { buffer.count }

    func integer(at position: Int, byteCount: Int) -> Int? {
        guard position >= 0, position <= count - byteCount else { return nil }
        var value: UInt64 = 0
        for step in 0..<byteCount {
            let offset = isLittleEndian ? byteCount - 1 - step : step
            value = value << 8 | UInt64(buffer[position + offset])
        }
        return Int(exactly: value)
    }

    func text(at position: Int, byteCount: Int) -> String? {
        guard position >= 0, position <= count - byteCount else { return nil }
        return String(bytes: buffer[position..<(position + byteCount)], encoding: .isoLatin1)
    }

    func firstPosition(of byte: UInt8, from position: Int) -> Int? {
        guard position >= 0, position < count, let start = buffer.baseAddress,
            let found = memchr(start + position, Int32(byte), count - position)
        else { return nil }
        return UnsafeRawPointer(found) - start
    }
}
