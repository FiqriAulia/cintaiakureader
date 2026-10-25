import Foundation

public enum PackType: Int32 {
    case none = 0, lzss = 1, huffman = 2, deflate = 3, deflateOrNone = 4
}

public enum IndexVariant { case old, huffmanNotAtTail }

public struct PacEntry {
    public let name: String
    public let offset: Int
    /// Ukuran setelah dekompresi.
    public let unpackedSize: Int
    /// Ukuran tersimpan di arsip (terkompresi bila `isPacked`).
    public let size: Int
    public let isPacked: Bool
}

/// Pembaca berkas acak lewat `pread`: TIDAK memetakan berkas ke ruang alamat. Memetakan 13 arsip (7,3 GB) membuat total ruang alamat virtual 8,6 GB dan iPadOS menghentikan aplikasi
/// saat alokasi berikutnya gagal (laporan crash `EXC_BREAKPOINT` di `Data.init`, `mapped file 7.1G`); membaca per entri hanya memakai buffer sebesar entri.
final class ArchiveFile {
    let size: Int
    private let fd: Int32
    init(_ url: URL) throws {
        fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { throw CocoaError(.fileReadNoSuchFile) }
        var st = stat()
        guard fstat(fd, &st) == 0 else { close(fd); throw CocoaError(.fileReadUnknown) }
        size = Int(st.st_size)
    }
    deinit { close(fd) }
    /// Baca `range` (dipotong di akhir berkas). Gagal baca ⇒ galat, bukan data pendek.
    func read(_ range: Range<Int>) throws -> Data {
        let lo = max(0, range.lowerBound), hi = min(size, range.upperBound)
        guard hi > lo else { return Data() }
        var buf = Data(count: hi - lo)
        let n = buf.withUnsafeMutableBytes { raw -> Int in
            var done = 0
            while done < raw.count {
                let r = pread(fd, raw.baseAddress!.advanced(by: done), raw.count - done, off_t(lo + done))
                if r <= 0 { break }
                done += r
            }
            return done
        }
        guard n == hi - lo else { throw CocoaError(.fileReadUnknown) }
        return buf
    }
}

/// Satu arsip NeXAS `.pac`. Dibaca per entri lewat `pread` (tanpa mmap, tanpa memuat seluruh berkas ke RAM).
public final class CintaiAkuReaderArchive {
    public let url: URL
    public let packType: PackType
    public let entries: [PacEntry]
    /// Varian index yang dipakai arsip ini (hanya informasi; tidak mengubah perilaku parsing).
    public let indexVariant: IndexVariant
    private let file: ArchiveFile

    private static let maxNameLength = 0x40

    public init(path: URL) throws {
        url = path
        file = try ArchiveFile(path)
        let head = try file.read(0..<12)
        guard head.count >= 12, head.prefix(4) == Data([0x50, 0x41, 0x43, 0x00]) else {
            throw CintaiAkuReaderError.notAPac(path.lastPathComponent)
        }
        let count = Int(Self.i32(head, 4))
        let rawType = Self.i32(head, 8)
        guard count > 0, count < 0x40000 else {
            throw CintaiAkuReaderError.invalidIndex("jumlah entri \(count)")
        }
        guard let type = PackType(rawValue: rawType) else {
            throw CintaiAkuReaderError.unsupportedCompression(rawType)
        }
        packType = type

        // Sama seperti GARbro: coba varian index lama dulu, lalu varian baru (di ekor file).
        if let dir = try Self.readOld(file, count: count, type: rawType) {
            entries = dir
            indexVariant = .old
        } else if let dir = try Self.readNew(file, count: count, type: rawType) {
            entries = dir
            indexVariant = .huffmanNotAtTail
        } else {
            throw CintaiAkuReaderError.invalidIndex("\(path.lastPathComponent): format index tidak dikenali")
        }
    }

    /// Baca dan dekompresi satu entri.
    public func read(_ entry: PacEntry) throws -> Data {
        let slice = try file.read(entry.offset..<(entry.offset + entry.size))
        guard entry.isPacked else { return slice }
        return try slice.withUnsafeBytes { raw in
            switch packType {
            case .deflate, .deflateOrNone:
                return try Inflate.zlibDecode(raw, unpackedSize: entry.unpackedSize)
            case .huffman:
                return try HuffmanDecoder.decode(raw, unpackedSize: entry.unpackedSize)
            case .lzss:
                throw CintaiAkuReaderError.unsupportedCompression(packType.rawValue)
            case .none:
                return Data(raw)
            }
        }
    }

    // MARK: - Index

    /// Varian lama: tabel entri langsung di offset 0xC, nama 0x20 atau 0x40 byte.
    private static func readOld(_ file: ArchiveFile, count: Int, type: Int32) throws -> [PacEntry]? {
        for nameLen in [0x20, 0x40] {
            let buf = try file.read(0..<(0xC + count * (nameLen + 12)))      // hanya wilayah index di awal berkas
            if let dir = parse(buf, at: 0xC, count: count, nameLen: nameLen, type: type, maxOffset: file.size) {
                return dir
            }
        }
        return nil
    }

    /// Varian baru: 4 byte terakhir = ukuran index; index disimpan di-NOT lalu dikompres Huffman.
    private static func readNew(_ file: ArchiveFile, count: Int, type: Int32) throws -> [PacEntry]? {
        let max = file.size
        guard max >= 16 else { return nil }
        let indexSize = Int(u32(try file.read((max - 4)..<max), 0))
        let unpacked = count * 0x4C
        guard indexSize < max, indexSize <= unpacked * 2 else { return nil }
        var packed = try file.read((max - 4 - indexSize)..<(max - 4))
        for i in packed.indices { packed[i] = ~packed[i] }
        let index = try packed.withUnsafeBytes {
            try HuffmanDecoder.decode($0, unpackedSize: unpacked)
        }
        return parse(index, at: 0, count: count, nameLen: maxNameLength, type: type, maxOffset: max)
    }

    private static func parse(_ buf: Data, at start: Int, count: Int, nameLen: Int,
                              type: Int32, maxOffset: Int) -> [PacEntry]? {
        let recSize = nameLen + 12
        guard start + count * recSize <= buf.count else { return nil }
        var out: [PacEntry] = []
        out.reserveCapacity(count)
        var p = buf.startIndex + start
        for _ in 0..<count {
            let nameBytes = buf[p..<(p + nameLen)].prefix { $0 != 0 }
            guard let name = cp932(nameBytes),
                  !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            let offset = Int(u32(buf, p + nameLen - buf.startIndex))
            let unpackedSize = Int(u32(buf, p + nameLen + 4 - buf.startIndex))
            let size = Int(u32(buf, p + nameLen + 8 - buf.startIndex))
            // GARbro: Entry.CheckPlacement
            guard offset < maxOffset, size <= maxOffset, offset <= maxOffset - size else { return nil }
            let packed = type != 0 && (type != 4 || size != unpackedSize)
            out.append(PacEntry(name: name, offset: offset, unpackedSize: unpackedSize,
                                size: size, isPacked: packed))
            p += recSize
        }
        return out
    }

    private static func cp932(_ bytes: Data) -> String? {
        let enc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.dosJapanese.rawValue)))
        return String(data: Data(bytes), encoding: enc)
    }

    private static func u32(_ d: Data, _ o: Int) -> UInt32 {
        let i = d.startIndex + o
        return UInt32(d[i]) | UInt32(d[i + 1]) << 8 | UInt32(d[i + 2]) << 16 | UInt32(d[i + 3]) << 24
    }
    private static func i32(_ d: Data, _ o: Int) -> Int32 { Int32(bitPattern: u32(d, o)) }
}
