import Foundation

/// Persegi `.spm` (kiri, atas, kanan, bawah) — urutan 4 dword yang dibaca `CAnime::Load` (`FUN_0052d850`).
public struct SpmRect: Equatable {
    public var left: Int32, top: Int32, right: Int32, bottom: Int32
    public init(left: Int32, top: Int32, right: Int32, bottom: Int32) { self.left = left; self.top = top; self.right = right; self.bottom = bottom }
    public var width: Int { Int(right) - Int(left) }
    public var height: Int { Int(bottom) - Int(top) }
}

/// Satu sel gambar: PNG `names[nameIndex]`, irisan sumber `src` (piksel PNG) digambar ke `dest` (relatif terhadap jangkar sprite).
/// Terverifikasi dari kode pembaca (urutan dan ukuran baca) dan data (semua .spm di korpus habis tepat di EOF, lihat tes/CLI `spmstats`).
/// Arti `extra` (3 dword; di korpus berisi 0,0,0 atau 0,256,0) belum diketahui.
public struct SpmCell: Equatable {
    public var nameIndex: Int
    public var dest: SpmRect
    public var width: Int32, height: Int32
    public var src: SpmRect
    public var extra: [Int32]
}

/// "Bagian" (grup) ke-i = varian ke-i: `stand.dat` kolom 4 = indeks bagian ini. Terdiri dari `cells` (urutan gambar: sel 0 dulu).
public struct SpmPart: Equatable {
    public var width: Int32, height: Int32
    public var rect: SpmRect
    /// 3 dword sesudah rect (0 di korpus); arti belum diketahui.
    public var extra: [Int32]
    /// Bitmask 32 bit: bit i berarti ada `maskEntries` untuk indeks i (28 byte = 7 dword; arti belum diketahui). Nol di sampel yang diperiksa.
    public var mask: UInt32
    public var maskEntries: [(index: Int, values: [Int32])]
    public var cells: [SpmCell]

    public static func == (a: SpmPart, b: SpmPart) -> Bool {
        a.width == b.width && a.height == b.height && a.rect == b.rect && a.extra == b.extra && a.mask == b.mask && a.cells == b.cells
            && a.maskEntries.count == b.maskEntries.count
            && zip(a.maskEntries, b.maskEntries).allSatisfy { $0.index == $1.index && $0.values == $1.values }
    }
}

/// Satu gerakan (animasi): nama (Shift-JIS, dibaca `String` berbasis byte), dua dword, lalu bingkai: (dword, `partCountP` dword per bingkai).
/// Semantik waktu/nilai belum diketahui.
public struct SpmMotion {
    public var name: [UInt8]
    public var a: Int32, b: Int32
    public var frames: [(first: Int32, values: [Int32])]
    public var nameString: String { String(data: Data(name), encoding: .shiftJIS) ?? String(decoding: name, as: UTF8.self) }
}

/// `.spm` penuh menurut `FUN_0052d850` (`CAnime::Load`, docs/script-format.md §13.4). Urutan berkas:
///
///     "SPM VER-2.00\0"                               magic, string berakhiran NUL
///     u32 N                                          jumlah bagian
///     N × bagian: u32 K, u32 lebar, u32 tinggi, rect(4×i32), 3×i32, u32 mask,
///                 popcount(mask) × 28 byte, K × sel(56 byte: u32 nama, rect dest, i32 w, i32 h, rect src, 3×i32)
///     u32 M, M × string NUL                          nama PNG (indeks = `SpmCell.nameIndex`)
///     u32 P, u32 Q, Q × gerakan                      (gerakan: string NUL, u32 F, 2×i32, F × (i32 + P×i32))
///     (opsional) ekor tak dibaca loader ini          — ada di sebagian berkas (mis. TitleMenu.spm); disimpan di `trailing`
public struct SpmDocument {
    public static let magic = "SPM VER-2.00"
    public let parts: [SpmPart]
    public let names: [String]
    public let valuesPerFrame: Int
    public let motions: [SpmMotion]
    public let trailing: Data

    public init(data: Data) throws {
        let d = [UInt8](data)
        var p = 0
        func fail(_ m: String) -> CintaiAkuReaderError { .corruptData("spm: \(m) @\(p)") }
        func need(_ n: Int) throws { if n < 0 || p + n > d.count { throw fail("data habis (butuh \(n))") } }
        func i32() throws -> Int32 {
            try need(4); defer { p += 4 }
            return Int32(bitPattern: UInt32(d[p]) | UInt32(d[p + 1]) << 8 | UInt32(d[p + 2]) << 16 | UInt32(d[p + 3]) << 24)
        }
        func u32() throws -> UInt32 { UInt32(bitPattern: try i32()) }
        func count(_ minBytesEach: Int) throws -> Int {
            let n = Int(try u32())
            // setiap elemen paling sedikit `minBytesEach` byte → batas wajar supaya berkas rusak tidak mengalokasi besar
            if n > (d.count - p) / max(1, minBytesEach) + 1 { throw fail("jumlah \(n) tak masuk akal") }
            return n
        }
        func cstr() throws -> [UInt8] {
            guard let e = d[p...].firstIndex(of: 0) else { throw fail("string tanpa NUL") }
            defer { p = e + 1 }
            return Array(d[p..<e])
        }
        func rect() throws -> SpmRect { SpmRect(left: try i32(), top: try i32(), right: try i32(), bottom: try i32()) }

        guard String(decoding: try cstr(), as: UTF8.self) == SpmDocument.magic else { throw CintaiAkuReaderError.corruptData("bukan SPM VER-2.00") }
        let n = try count(36)
        var parts: [SpmPart] = []
        parts.reserveCapacity(n)
        for _ in 0..<n {
            let k = try count(56)
            let w = try i32(), h = try i32()
            let r = try rect()
            let extra = [try i32(), try i32(), try i32()]
            let mask = try u32()
            var entries: [(Int, [Int32])] = []
            for i in 0..<32 where mask >> UInt32(i) & 1 == 1 {
                entries.append((i, try (0..<7).map { _ in try i32() }))
            }
            var cells: [SpmCell] = []
            for _ in 0..<k {
                let ni = Int(try u32())
                let dest = try rect()
                let cw = try i32(), ch = try i32()
                let src = try rect()
                cells.append(SpmCell(nameIndex: ni, dest: dest, width: cw, height: ch, src: src, extra: [try i32(), try i32(), try i32()]))
            }
            parts.append(SpmPart(width: w, height: h, rect: r, extra: extra, mask: mask, maskEntries: entries, cells: cells))
        }
        let m = try count(1)
        names = try (0..<m).map { _ in SpmDocument.decodeName(try cstr()) }
        let pv = try count(0)
        let q = try count(9)
        valuesPerFrame = pv
        var motions: [SpmMotion] = []
        for _ in 0..<q {
            let nm = try cstr()
            let f = try count(4 + 4 * pv)
            let a = try i32(), b = try i32()
            var frames: [(Int32, [Int32])] = []
            frames.reserveCapacity(f)
            for _ in 0..<f { frames.append((try i32(), try (0..<pv).map { _ in try i32() })) }
            motions.append(SpmMotion(name: nm, a: a, b: b, frames: frames))
        }
        self.parts = parts
        self.motions = motions
        trailing = Data(d[p...])
    }

    /// Nama PNG yang dipakai sel (`nil` bila indeks di luar daftar nama).
    /// Nama PNG sel: CP932 (nama berkas di `.pac` juga CP932, mis. `割れ01_00000.png`); UTF-8 hanya cadangan bila bukan CP932 sah. Sebelumnya selalu UTF-8 → nama Jepang rusak dan sel tidak ditemukan.
    public static func decodeName(_ bytes: [UInt8]) -> String {
        let enc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosJapanese.rawValue)))
        return String(data: Data(bytes), encoding: enc) ?? String(decoding: bytes, as: UTF8.self)
    }

    public func pngName(_ cell: SpmCell) -> String? { cell.nameIndex >= 0 && cell.nameIndex < names.count ? names[cell.nameIndex] : nil }
}
