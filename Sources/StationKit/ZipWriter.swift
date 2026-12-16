import Foundation

/// A small ZIP writer (stored, no compression). Used to package PowerPoint
/// files and Markdown reports with their screenshots. Images are already
/// compressed, and XML parts are small, so skipping deflate costs little.
public struct ZipWriter {
    private struct Entry {
        var name: Data
        var crc: UInt32
        var size: UInt32
        var offset: UInt32
    }

    private var output = Data()
    private var entries: [Entry] = []

    public init() {}

    public mutating func add(path: String, data: Data) {
        let name = Data(path.utf8)
        let crc = CRC32.checksum(data)
        let offset = UInt32(output.count)
        output.append(le32(0x04034b50))
        output.append(le16(20))          // version needed
        output.append(le16(0x0800))      // UTF-8 names
        output.append(le16(0))           // stored
        output.append(le16(0))           // time
        output.append(le16(0x21))        // date: 1980-01-01
        output.append(le32(crc))
        output.append(le32(UInt32(data.count)))
        output.append(le32(UInt32(data.count)))
        output.append(le16(UInt16(name.count)))
        output.append(le16(0))
        output.append(name)
        output.append(data)
        entries.append(Entry(name: name, crc: crc, size: UInt32(data.count), offset: offset))
    }

    public mutating func add(path: String, text: String) {
        add(path: path, data: Data(text.utf8))
    }

    public func finish() -> Data {
        var out = output
        let start = UInt32(out.count)
        for e in entries {
            out.append(le32(0x02014b50))
            out.append(le16(20))         // made by
            out.append(le16(20))         // needed
            out.append(le16(0x0800))
            out.append(le16(0))
            out.append(le16(0))
            out.append(le16(0x21))
            out.append(le32(e.crc))
            out.append(le32(e.size))
            out.append(le32(e.size))
            out.append(le16(UInt16(e.name.count)))
            out.append(le16(0))          // extra
            out.append(le16(0))          // comment
            out.append(le16(0))          // disk
            out.append(le16(0))          // internal attrs
            out.append(le32(0))          // external attrs
            out.append(le32(e.offset))
            out.append(e.name)
        }
        let size = UInt32(out.count) - start
        out.append(le32(0x06054b50))
        out.append(le16(0))
        out.append(le16(0))
        out.append(le16(UInt16(entries.count)))
        out.append(le16(UInt16(entries.count)))
        out.append(le32(size))
        out.append(le32(start))
        out.append(le16(0))
        return out
    }

    private func le16(_ v: UInt16) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
    private func le32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
}

enum CRC32 {
    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }
}
