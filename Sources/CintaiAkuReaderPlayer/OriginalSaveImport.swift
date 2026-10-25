import Foundation
import CintaiAkuReader

/// Pembaca berkas simpanan ASLI Majikoi S (`Save\Config.dat`, `Save\Script.dat`) [V byte-per-byte pada sampel 100 %; penulis `FUN_0057d340` dan `FUN_0043c220`-padanan S].
///
/// `Config.dat`: `u32 0x6e`, judul game CP932 + NUL, lalu vektor berurutan; tiap vektor = `u32 ukuranMentah` (0 = kosong, selesai) atau `u32 ukuranMentah, u32 ukuranTermampat, zlib`.
/// Urutan [V exe]: (0) struktur pengaturan `0x829930` (721 bilangan; variabel Config `0x82a0d0…` ada di dalamnya), (1) variabel global `0x83a5e0` (1000; `0x4c/0x4d`),
/// (2) `0x83a610` BGM sudah didengar (56), (3) `0x83a5f0` latar/CG sudah dilihat (2243 = baris `visual.dat`), (4) `0x83a600` (48), (5) `0x83a630` (103), (6) `0x83a640` (103; warna), (7) 36 bilangan
/// (warna teks per kelompok), (8) `0x83a620` peristiwa sudah dilihat (187; −1 = baris yang tak pernah tersedia), (9) kosong, (10) 103.
/// `Script.dat`: `u32 jumlah`, lalu per skrip: nama + NUL, `u32 mentah, u32 termampat, zlib`, lalu vektor kedua (`u32 mentah`, bila > 0 `u32 termampat` + zlib) = satu byte "sudah dibaca" per pernyataan (opcode 29).
public enum OriginalSaveImport {
    public struct Config {
        /// Tabel dalam bentuk `PlayerEngine.flagTables` (kunci = id penyetel/tabel yang dipakai player).
        public var tables: FlagTables = [:]
        /// Vektor mentah menurut urutan berkas (untuk pemeriksaan).
        public var vectors: [[Int32]] = []
    }

    static func u32(_ d: Data, _ o: Int) throws -> Int {
        guard o >= 0, o + 4 <= d.count else { throw CintaiAkuReaderError.corruptData("berkas simpanan terpotong") }
        let i = d.startIndex + o
        return Int(UInt32(d[i]) | UInt32(d[i + 1]) << 8 | UInt32(d[i + 2]) << 16 | UInt32(d[i + 3]) << 24)
    }

    public static func parseConfig(_ d: Data) throws -> Config {
        guard try u32(d, 0) == 0x6e, let nul = d[(d.startIndex + 4)...].firstIndex(of: 0) else { throw CintaiAkuReaderError.corruptData("bukan Config.dat Majikoi S") }
        var o = nul - d.startIndex + 1
        var vectors: [[Int32]] = []
        while o + 4 <= d.count {
            let raw = try u32(d, o); o += 4
            if raw == 0 { vectors.append([]); continue }
            let comp = try u32(d, o); o += 4
            guard o + comp <= d.count else { throw CintaiAkuReaderError.corruptData("blok Config.dat terpotong") }
            let z = try Zlib.inflate(d.subdata(in: (d.startIndex + o)..<(d.startIndex + o + comp)), size: raw); o += comp
            vectors.append((0..<(raw / 4)).map { k in Int32(bitPattern: UInt32(z[z.startIndex + 4 * k]) | UInt32(z[z.startIndex + 4 * k + 1]) << 8 | UInt32(z[z.startIndex + 4 * k + 2]) << 16 | UInt32(z[z.startIndex + 4 * k + 3]) << 24) })
        }
        var c = Config(); c.vectors = vectors
        func table(_ i: Int, positiveOnly: Bool, keys: [Int]) {
            guard i < vectors.count else { return }
            var t: [Int32: Int32] = [:]
            for (k, v) in vectors[i].enumerated() where positiveOnly ? v > 0 : v != 0 { t[Int32(k)] = v }
            for key in keys { c.tables[key] = t }
        }
        table(1, positiveOnly: false, keys: [0x4d])             // variabel global
        table(2, positiveOnly: true, keys: [0x164, 0x50])       // BGM didengar
        table(3, positiveOnly: true, keys: [0x162, 0x4e])       // latar/CG dilihat
        table(4, positiveOnly: false, keys: [0x52])
        table(8, positiveOnly: true, keys: [0x168])             // peristiwa dilihat
        return c
    }

    /// Nama skrip (huruf asli berkas) → byte "sudah dibaca" per pernyataan.
    public static func parseScriptDat(_ d: Data) throws -> [(name: String, flags: [UInt8])] {
        let n = try u32(d, 0); var o = 4
        var out: [(String, [UInt8])] = []
        let cp932 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosJapanese.rawValue)))
        for _ in 0..<n {
            if o >= d.count { break }       // simpanan baru: `u32 jumlah` = 100 tetapi hanya skrip yang pernah dimainkan ditulis (sampel 4 skrip / 1235 bita) [V]
            guard let nul = d[(d.startIndex + o)...].firstIndex(of: 0) else { throw CintaiAkuReaderError.corruptData("Script.dat terpotong") }
            let name = String(data: d.subdata(in: (d.startIndex + o)..<nul), encoding: cp932) ?? ""
            o = nul - d.startIndex + 1
            let raw = try u32(d, o), comp = try u32(d, o + 4); o += 8
            guard o + comp <= d.count else { throw CintaiAkuReaderError.corruptData("blok Script.dat terpotong") }
            let z = raw == 0 ? Data() : try Zlib.inflate(d.subdata(in: (d.startIndex + o)..<(d.startIndex + o + comp)), size: raw)
            o += comp
            // vektor kedua per skrip: `u32 mentah` (0 = kosong) lalu bila ada `u32 termampat` + zlib (mis. 5 bilangan di `X2_0001_0`; kemungkinan pilihan yang sudah dipilih) [V struktur, D arti]
            let raw2 = try u32(d, o); o += 4
            if raw2 > 0 { let comp2 = try u32(d, o); o += 4 + comp2 }
            out.append((name, [UInt8](z)))
        }
        return out
    }
}

/// Berkas simpanan slot ASLI Majikoi S (`Save\Save%03d.dat`) [V byte-per-byte pada 7 sampel + 2 simpanan otomatis; arti tiap nilai ditandai per bagian].
///
/// Tata letak: lima blok `u32 mentah, u32 termampat, zlib` lalu `u32 n` + n blok:
///  0. metadata slot: `u32 0, u32 jumlahBil`, `jumlahBil × (nama CP932 + NUL, i32)`, `u32 jumlahStr`, `jumlahStr × (nama + NUL, nilai + NUL)`. Bilangan: キャラクター番号 (pembicara), セーブ時/分/秒/日/月/年 (waktu simpan),
///     イベント番号; string: イベント名, セーブタグ, メッセージ (teks pesan saat disimpan) [V]. Simpanan otomatis tidak punya キャラクター番号.
///  1. gambar kecil 48 × 36 BGRA (6912 bita), 2. gambar slot 144 × 108 BGRA (62208 bita) [V: gambar tampak seperti tangkapan layar].
///  3. tabel variabel sistem bernama: `u32 0, u32 n`, `n × (nama + NUL, i32)` (66…105 entri: スクリプトラベル, スクリプト行数, クイックジャンプカウンター, バンク番号, BGM音量, ボイス音量, …), disusul tabel string/bilangan lain [struktur sebagian].
///  4. riwayat pesan (backlog): entri 1040 bita `i32 pembicara, i32 nomor-ekspresi (−1 = tak ada), i32 1, i32 hitungan-panggilan, teks pesan mentah CP932 + NUL (… sisa memori mentah)` [V: jumlah entri = jumlah pesan terbaca sejak awal skrip;
///     hitungan-panggilan = `PlayerEngine.stats.calls` saat pesan itu tampil, cocok dengan mesin kita pada 5 pesan yang diperiksa].
///  vektor n blok (n = 1): tabel nama→nilai variabel skrip (`システムファイル名` = System.dat, `スクリプトファイル名` = skrip aktif, …) [struktur sebagian; nama skrip dipakai].
///  ekor: `u32 0` + satu blok kecil (4 atau 8 bita; arti belum diketahui).
/// Posisi: `スクリプトラベル` = operand opcode 29 terakhir yang dijalankan, `スクリプト行数` = operand opcode 44 terakhir [V: label 828/1692/10620 dan baris 41/93/429 cocok dengan `(29, N)` dan `(44, N)` di `A1_0500_0.bin`],
/// `クイックジャンプカウンター` = jumlah panggilan yang sudah dijalankan [V: 27/91/593 = `stats.calls` mesin kita pada pesan yang sama].
extension OriginalSaveImport {
    public struct SSave {
        public struct BacklogEntry: Equatable { public var speaker: Int, face: Int, calls: Int; public var text: String }
        public var metaInts: [(name: String, value: Int)] = []
        public var metaStrings: [(name: String, value: String)] = []
        public var registry: [(name: String, value: Int)] = []
        public var backlog: [BacklogEntry] = []
        public var script = "", systemFile = ""
        /// 144 × 108 BGRA.
        public var thumbnail = Data()
        public var tail = Data()
        /// Pilihan yang sudah diambil menurut riwayat pesan: entri pembicara −1 berteks `【選択肢】` memuat semua opsi, yang terpilih diawali `＞` (yang lain `　`) [V pada slot 6/7: "＞<opsi A> 　<opsi B>" vs "　<opsi A> ＞<opsi B>"].
        public var choices: [Int] {
            backlog.filter { $0.speaker == -1 && $0.text.hasPrefix("【選択肢】") }.compactMap { e in
                var idx = -1, n = 0
                for ch in e.text.dropFirst(5) where ch == "＞" || ch == "　" { if ch == "＞" { idx = n }; n += 1 }
                return idx >= 0 ? idx : nil
            }
        }
        public func reg(_ name: String) -> Int? { registry.first { $0.name == name }?.value }
        public func meta(_ name: String) -> Int? { metaInts.first { $0.name == name }?.value }
        public func metaString(_ name: String) -> String? { metaStrings.first { $0.name == name }?.value }
        public var label: Int { reg("スクリプトラベル") ?? -1 }
        public var line: Int { reg("スクリプト行数") ?? -1 }
        public var calls: Int { reg("クイックジャンプカウンター") ?? -1 }
        public var date: Date? {
            var c = DateComponents(); c.year = meta("セーブ年"); c.month = meta("セーブ月"); c.day = meta("セーブ日"); c.hour = meta("セーブ時"); c.minute = meta("セーブ分"); c.second = meta("セーブ秒")
            return c.year == nil ? nil : Calendar(identifier: .gregorian).date(from: c)
        }
    }

    static let cp932 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosJapanese.rawValue)))

    /// Pembaca byte berurutan untuk blok simpanan.
    struct SaveReader {
        let d: Data; var o = 0
        init(_ d: Data) { self.d = d }
        mutating func u32() throws -> Int { let v = try OriginalSaveImport.u32(d, o); o += 4; return v }
        mutating func i32() throws -> Int { Int(Int32(truncatingIfNeeded: try u32())) }
        mutating func cstr() throws -> String {
            guard let nul = d[(d.startIndex + o)...].firstIndex(of: 0) else { throw CintaiAkuReaderError.corruptData("string simpanan terpotong") }
            let s = String(data: d.subdata(in: (d.startIndex + o)..<nul), encoding: OriginalSaveImport.cp932) ?? ""
            o = nul - d.startIndex + 1; return s
        }
        mutating func block() throws -> Data {
            let raw = try u32(), comp = try u32()
            guard o + comp <= d.count else { throw CintaiAkuReaderError.corruptData("blok simpanan terpotong") }
            let z = raw == 0 ? Data() : try Zlib.inflate(d.subdata(in: (d.startIndex + o)..<(d.startIndex + o + comp)), size: raw)
            o += comp; return z
        }
    }

    public static func parseSave(_ d: Data) throws -> SSave {
        var r = SaveReader(d), s = SSave()
        let b0 = try r.block(), b1 = try r.block(), b2 = try r.block(), b3 = try r.block(), b4 = try r.block()
        _ = b1
        var m = SaveReader(b0)
        _ = try m.u32(); let ni = try m.u32()
        guard ni < 1000 else { throw CintaiAkuReaderError.corruptData("bukan Save%03d.dat Majikoi S") }
        for _ in 0..<ni { let n = try m.cstr(); s.metaInts.append((n, try m.i32())) }
        let ns = try m.u32(); guard ns < 1000 else { throw CintaiAkuReaderError.corruptData("bukan Save%03d.dat Majikoi S") }
        for _ in 0..<ns { let n = try m.cstr(); s.metaStrings.append((n, try m.cstr())) }
        guard b2.count == 144 * 108 * 4 else { throw CintaiAkuReaderError.corruptData("gambar slot tak terduga") }
        s.thumbnail = b2
        var g = SaveReader(b3)
        _ = try g.u32(); let nr = try g.u32(); guard nr < 1000 else { throw CintaiAkuReaderError.corruptData("registri simpanan tak wajar") }
        for _ in 0..<nr { let n = try g.cstr(); s.registry.append((n, try g.i32())) }
        for i in stride(from: 0, to: b4.count - 1039, by: 1040) {
            var e = SaveReader(b4.subdata(in: (b4.startIndex + i)..<(b4.startIndex + i + 1040)))
            let sp = try e.i32(), face = try e.i32(); _ = try e.i32(); let calls = try e.i32()
            s.backlog.append(.init(speaker: sp, face: face, calls: calls, text: try e.cstr()))
        }
        let n = try r.u32(); var vec: [Data] = []
        for _ in 0..<n { vec.append(try r.block()) }
        if let v = vec.first {
            func after(_ key: String) -> String {
                guard let k = key.data(using: cp932), let rg = v.range(of: k + Data([0])) else { return "" }
                var rd = SaveReader(v); rd.o = rg.upperBound - v.startIndex
                return (try? rd.cstr()) ?? ""
            }
            s.systemFile = after("システムファイル名"); s.script = after("スクリプトファイル名")
        }
        s.tail = d.subdata(in: (d.startIndex + r.o)..<d.endIndex)
        return s
    }
}
