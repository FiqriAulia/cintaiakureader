import Foundation

/// Berkas `.spm` di Stand.pac (definisi sprite berdiri). HANYA kepala yang dipahami (docs/asset-formats.md):
///   "SPM VER-2.00\0" (13 byte), u32 jumlahBagian, u32 (selalu 1?), u32 lebar, u32 tinggi, i32 kiri, atas, kanan, bawah.
/// Lebar/tinggi sama dengan ukuran PNG pasangannya; (kanan-kiri, bawah-atas) = (lebar, tinggi).
/// Rekaman per bagian belum didekode; nama PNG bagian diambil dengan memindai string "*.png".
public struct SpmFile {
    public static let magic = Array("SPM VER-2.00".utf8) + [0]
    public let partCount: Int
    public let flag: Int32
    public let width: Int, height: Int
    public let left: Int, top: Int, right: Int, bottom: Int
    public let partNames: [String]

    public init(data: Data) throws {
        guard data.count >= 13 + 32, Array(data.prefix(13)) == SpmFile.magic else { throw CintaiAkuReaderError.corruptData("bukan SPM VER-2.00") }
        func i32(_ o: Int) -> Int32 {
            let i = data.startIndex + o
            return Int32(bitPattern: UInt32(data[i]) | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2]) << 16 | UInt32(data[i + 3]) << 24)
        }
        partCount = Int(i32(13)); flag = i32(17)
        width = Int(i32(21)); height = Int(i32(25))
        left = Int(i32(29)); top = Int(i32(33)); right = Int(i32(37)); bottom = Int(i32(41))
        // pindai string ASCII berakhiran ".png" diikuti 0x00
        var names: [String] = []
        var run: [UInt8] = []
        for b in data[(data.startIndex + 45)...] {
            if b == 0 {
                if run.count > 4, run.suffix(4).elementsEqual(Array(".png".utf8)) { names.append(String(decoding: run, as: UTF8.self)) }
                run.removeAll(keepingCapacity: true)
            } else if b >= 0x20 && b < 0x7f { run.append(b) } else { run.removeAll(keepingCapacity: true) }
        }
        partNames = names
    }
}

public func pngSize(_ d: Data) -> (width: Int, height: Int)? {
    guard d.count >= 24, d.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else { return nil }
    func be(_ o: Int) -> Int { Int(d[d.startIndex + o]) << 24 | Int(d[d.startIndex + o + 1]) << 16 | Int(d[d.startIndex + o + 2]) << 8 | Int(d[d.startIndex + o + 3]) }
    return (be(16), be(20))
}

/// Lebar/tinggi dari header BMP ("BM", BITMAPINFOHEADER di offset 14) tanpa mendekode piksel.
public func bmpSize(_ d: Data) -> (width: Int, height: Int)? {
    guard d.count >= 26, d[d.startIndex] == 0x42, d[d.startIndex + 1] == 0x4D else { return nil }
    func le(_ o: Int) -> Int32 {
        let i = d.startIndex + o
        return Int32(bitPattern: UInt32(d[i]) | UInt32(d[i + 1]) << 8 | UInt32(d[i + 2]) << 16 | UInt32(d[i + 3]) << 24)
    }
    return (Int(le(18)), Int(abs(le(22))))
}

public func imageSize(_ d: Data) -> (width: Int, height: Int)? { pngSize(d) ?? bmpSize(d) }
