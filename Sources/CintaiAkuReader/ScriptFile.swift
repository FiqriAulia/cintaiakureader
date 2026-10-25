import Foundation

/// Satu slot 8 byte di bagian kode script: dua kata 32-bit little-endian.
/// `tag` (kata atas) bertindak sebagai opcode pada wilayah instruksi; `value` (kata bawah) sebagai operand.
/// Arti tiap opcode lihat docs/script-format.md (sebagian besar masih dugaan).
public struct ScriptSlot: Equatable {
    public let value: UInt32
    public let tag: UInt32
}

/// Record 68 byte di tabel ekor: `id` + 8 kata 0xFFFFFFFF + 8 kata nol (pada script `act_*`).
public struct ScriptEntry: Equatable {
    public let id: Int32
    public let words: [Int32]   // 16 kata setelah id
    /// Bentuk yang ditemukan di seluruh script `act_*`: 8x -1 lalu 8x 0.
    public var isBlankTemplate: Bool {
        words.count == 16 && words[0..<8].allSatisfy { $0 == -1 } && words[8...].allSatisfy { $0 == 0 }
    }
}

/// Fungsi pengguna Majikoi S (id panggilan `0x8000 + indeks`): badan fungsi disimpan di ekor skrip, satu "skrip mini" per fungsi dengan string dan nama variabel lokal sendiri
/// (`mode @関数内ローカル変数`, …). Tata letak tiap blok [V byte-per-byte pada `h1_0617_0.bin`: 3 blok habis tepat di akhir berkas]:
/// `u32 indeks, u32 c1, c1 pasang, u32 c2, c2 pasang (opcode, operand), u32 jumlahString, string CP932, u32 jumlahNama, nama, u32 jumlahTabelKecil, string…, u32 jumlahEntri, entri × 68 byte`.
/// Pemanggilan: argumen berurutan mengisi variabel lokal 0…n−1; kembali lewat opcode 62 atau pc melewati akhir (`FUN_004e5920` case 7: `func & 0x8000`, `FUN_004e5710` membuat bingkai).
public struct ScriptFunction {
    public let index: Int
    public let code: [VMInstruction]
    public let strings: [String]
    public let names: [String]
}

/// Parser kontainer script `.bin` NeXAS (hasil `CintaiAkuReaderLibrary.read`).
///
/// Tata letak (terverifikasi pada 28 script di Script.pac, lihat docs/script-format.md):
///   [u64 slotCount][slotCount-1 slot lagi]          -> `slots`, total slotCount * 8 byte
///   [u32 0][u32 stringCount]                          -> 8 byte
///   stringCount string CP932, masing-masing diakhiri 0x00
///   [u32 nameCount] nameCount string diakhiri 0x00    -> `names`
///   [u32 entryCount] entryCount * 68 byte             -> `entries`
///   (akhir file, tanpa sisa byte)
public final class ScriptFile {
    /// Jumlah slot awal yang identik di semua script (tabel tetap milik engine).
    public static let commonPrefixSlots = 1370

    public let slotCount: Int
    public let slotData: Data
    public let stringOffsets: [Int]       // relatif awal string pool
    public let rawStrings: [Data]
    public let names: [String]
    public let entries: [ScriptEntry]
    public let stringPoolRange: Range<Int>
    /// Indeks slot opcode 27 (awal entri), urut di kode. Entri ke-i memakai `entries[i].id` sebagai id.
    public let entrySlots: [Int]

    /// Hasil membaca satu tata letak. `body` = bagian file yang berformat klasik (kode, string, nama, entri); pada tata letak dua-seksi (Majikoi S) `body` mulai di kode utama
    /// sesudah seksi awal (inisialisasi variabel global per script) dan `preludeSlots` = jumlah slot seksi awal itu.
    private struct Layout {
        var slotCount: Int, slotData: Data, offsets: [Int], strings: [Data], poolRange: Range<Int>, names: [String], entries: [ScriptEntry], entrySlots: [Int]
        var preludeSlots = 0, bodyStart = 0, trailer = Data()
    }

    public init(data: Data) throws {
        let l: Layout
        do { l = try ScriptFile.parseLayout(data, base: 0, twoSection: false) }
        catch {
            // Majikoi S (NeXAS 2012): u32 c1 + c1 pasang (opcode, operand) = seksi awal (inisialisasi variabel), lalu seksi kode utama berformat klasik (u32 c2 + c2 pasang), lalu string/nama/entri.
            // Tabel nama diikuti satu tabel nama kecil ("NAME") sebelum tabel entri [V pada a1_0607_0.bin; dugaan untuk lainnya].
            guard let c1 = data.count >= 4 ? Optional(Int(ScriptFile.word(data, 0))) : nil, c1 > 0, c1 * 8 + 12 <= data.count else { throw error }
            do { l = try ScriptFile.parseLayout(data, base: c1 * 8 + 4, twoSection: true, preludeSlots: c1) } catch { throw error }
        }
        slotCount = l.slotCount; slotData = l.slotData
        stringOffsets = l.offsets; rawStrings = l.strings; stringPoolRange = l.poolRange
        names = l.names; entries = l.entries; entrySlots = l.entrySlots
        preludeSlotCount = l.preludeSlots; trailer = l.trailer
    }

    /// Jumlah slot seksi awal (0 pada tata letak klasik Majikoi 1).
    public let preludeSlotCount: Int
    /// Byte sesudah tabel entri yang belum dipahami (kosong pada Majikoi 1).
    public let trailer: Data
    /// Fungsi pengguna dari `trailer` (kosong bila tidak ada atau formatnya tidak cocok).
    public private(set) lazy var userFunctions: [ScriptFunction] = ScriptFile.parseUserFunctions(trailer)

    private static func word(_ d: Data, _ o: Int) -> UInt32 {
        let i = d.startIndex + o
        return UInt32(d[i]) | UInt32(d[i + 1]) << 8 | UInt32(d[i + 2]) << 16 | UInt32(d[i + 3]) << 24
    }

    private static func parseLayout(_ whole: Data, base: Int, twoSection: Bool, preludeSlots: Int = 0) throws -> Layout {
        let data = whole.subdata(in: (whole.startIndex + base)..<whole.endIndex)
        var r = Reader(data)
        let count = Int(try r.u32())
        let tag0 = try r.u32()      // opcode instruksi pertama: 0 (LOAD) pada Majikoi 1; bebas pada seksi kode S (mis. 27 = ENTRY)
        guard (twoSection || tag0 == 0), count > 0, count * 8 + 8 <= data.count else {
            throw CintaiAkuReaderError.corruptData("header script tidak valid")
        }
        let slotData = data.subdata(in: 0..<count * 8)
        r.pos = count * 8
        let lastOperand = try r.u32()      // operand instruksi terakhir: 0 pada Majikoi 1, bebas pada S (mis. 0xe9c4)
        guard twoSection || lastOperand == 0 else { throw CintaiAkuReaderError.corruptData("kata pertama sesudah kode bukan 0") }
        let nstr = Int(try r.u32())
        guard nstr <= data.count else { throw CintaiAkuReaderError.corruptData("jumlah string tidak masuk akal") }

        let poolStart = r.pos
        var offs: [Int] = [], strs: [Data] = []
        offs.reserveCapacity(nstr); strs.reserveCapacity(nstr)
        for _ in 0..<nstr {
            offs.append(r.pos - poolStart)
            strs.append(try r.cstring())
        }
        let poolRange = (poolStart + base)..<(r.pos + base)

        let nnames = Int(try r.u32())
        guard nnames <= data.count else { throw CintaiAkuReaderError.corruptData("jumlah nama tidak masuk akal") }
        var nm: [String] = []
        if twoSection && nnames > 2048 {
            // Majikoi S, skrip yang ditimpa patch Inggris (`Update3.pac`, 89 skrip): kolom jumlah nama berisi nilai lain (mis. 0x2029; sebenarnya 297 = 0x129), tetapi daftar nama sendiri utuh;
            // baca nama selama string berbentuk pengenal (`SC`, `SC[1]`, `WEEK[255]`…); tabel berikutnya diawali kata kecil (bukan huruf) sehingga berhenti sendiri [D, cocok pada 89/89].
            while true {
                let save = r.pos
                guard let str = try? r.cstring(), !str.isEmpty, str.first.map({ ($0 >= 0x41 && $0 <= 0x5a) || ($0 >= 0x61 && $0 <= 0x7a) || $0 == 0x5f }) == true,
                      str.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5a) || ($0 >= 0x61 && $0 <= 0x7a) || $0 == 0x5f || $0 == 0x5b || $0 == 0x5d }) else { r.pos = save; break }
                nm.append(ScriptFile.decode(str))
            }
        } else {
            for _ in 0..<nnames { nm.append(ScriptFile.decode(try r.cstring())) }
        }

        if twoSection {
            // tabel nama kedua kecil (satu "NAME") bila sisa file bukan persis `u32 + n × 68`
            let save = r.pos
            let direct = Int(try r.u32())
            if !(direct <= (data.count - r.pos) / 68 && data.count - r.pos == direct * 68) {
                r.pos = save
                let n2 = Int(try r.u32())
                guard n2 <= data.count else { throw CintaiAkuReaderError.corruptData("tabel nama kedua tidak masuk akal") }
                for _ in 0..<n2 { _ = try r.cstring() }
            } else { r.pos = save }
        }

        let nent = Int(try r.u32())
        guard nent <= (data.count - r.pos) / 68 else { throw CintaiAkuReaderError.corruptData("tabel entri melebihi file") }
        var ents: [ScriptEntry] = []
        for _ in 0..<nent {
            let id = Int32(bitPattern: try r.u32())
            var w: [Int32] = []
            for _ in 0..<16 { w.append(Int32(bitPattern: try r.u32())) }
            ents.append(ScriptEntry(id: id, words: w))
        }
        let slots = (0..<count).filter { i in
            let o = i * 8 + 4
            return data[data.startIndex + o] == 27 && data[data.startIndex + o + 1] == 0
                && data[data.startIndex + o + 2] == 0 && data[data.startIndex + o + 3] == 0
        }
        // Majikoi 1: tidak boleh ada sisa. Majikoi S: sebagian skrip masih punya blok sesudah tabel entri (±155 KB; di ujungnya nama variabel fungsi seperti "sx @関数変数");
        // blok itu disimpan mentah di `trailer` (arti belum diketahui [?]).
        guard twoSection || r.pos == data.count else {
            throw CintaiAkuReaderError.corruptData("\(data.count - r.pos) byte tersisa di akhir file")
        }
        let trailer = data.subdata(in: (data.startIndex + r.pos)..<data.endIndex)
        var l = Layout(slotCount: count, slotData: slotData, offsets: offs, strings: strs, poolRange: poolRange, names: nm, entries: ents, entrySlots: slots)
        l.preludeSlots = preludeSlots; l.bodyStart = base; l.trailer = trailer
        return l
    }

    public func slot(_ i: Int) -> ScriptSlot {
        let o = slotData.startIndex + i * 8
        func u32(_ k: Int) -> UInt32 {
            UInt32(slotData[k]) | UInt32(slotData[k + 1]) << 8 | UInt32(slotData[k + 2]) << 16 | UInt32(slotData[k + 3]) << 24
        }
        return ScriptSlot(value: u32(o), tag: u32(o + 4))
    }

    /// Id entri (dari tabel entri, bukan operand opcode 27) tempat slot `i` berada; nil sebelum entri pertama.
    /// Operand opcode 27 sama dengan id ini pada script act_*, eventmode, replay*, tetapi tidak pada charselect/effect/system.
    public func entryId(atSlot i: Int) -> Int32? {
        var lo = 0, hi = entrySlots.count
        while lo < hi { let mid = (lo + hi) / 2; if entrySlots[mid] <= i { lo = mid + 1 } else { hi = mid } }
        return lo > 0 && lo - 1 < entries.count ? entries[lo - 1].id : nil
    }

    public func string(_ i: Int) -> String { ScriptFile.decode(rawStrings[i]) }

    static func parseUserFunctions(_ d: Data) -> [ScriptFunction] {
        var out: [ScriptFunction] = []
        var r = Reader(d)
        func pairs(_ n: Int) throws -> [VMInstruction] {
            guard n >= 0, n <= (d.count - r.pos) / 8 else { throw CintaiAkuReaderError.corruptData("blok fungsi melebihi berkas") }
            return try (0..<n).map { _ in VMInstruction(opcode: try r.u32(), operand: try r.u32()) }
        }
        while r.pos + 12 <= d.count {
            do {
                let index = Int(try r.u32())
                _ = try pairs(Int(try r.u32()))
                let code = try pairs(Int(try r.u32()))
                let strings = try (0..<Int(try r.u32())).map { _ in ScriptFile.decode(try r.cstring()) }
                let names = try (0..<Int(try r.u32())).map { _ in ScriptFile.decode(try r.cstring()) }
                _ = try (0..<Int(try r.u32())).map { _ in try r.cstring() }
                let entries = Int(try r.u32())
                guard entries >= 0, entries <= (d.count - r.pos) / 68 else { throw CintaiAkuReaderError.corruptData("entri fungsi") }
                r.pos += entries * 68
                out.append(ScriptFunction(index: index, code: code, strings: strings, names: names))
            } catch { break }
        }
        return out
    }

    static func decode(_ d: Data) -> String {
        if let s = String(data: d, encoding: .utf8), d.allSatisfy({ $0 < 0x80 }) { return s }
        let enc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.dosJapanese.rawValue)))
        return String(data: d, encoding: enc) ?? String(decoding: d, as: UTF8.self)
    }

    private struct Reader {
        let d: Data; var pos = 0
        init(_ d: Data) { self.d = d }
        mutating func u32() throws -> UInt32 {
            guard pos + 4 <= d.count else { throw CintaiAkuReaderError.corruptData("file script terpotong") }
            let i = d.startIndex + pos; pos += 4
            return UInt32(d[i]) | UInt32(d[i + 1]) << 8 | UInt32(d[i + 2]) << 16 | UInt32(d[i + 3]) << 24
        }
        mutating func cstring() throws -> Data {
            let start = d.startIndex + pos
            guard let z = d[start...].firstIndex(of: 0) else { throw CintaiAkuReaderError.corruptData("string tanpa terminator") }
            pos = z - d.startIndex + 1
            return d.subdata(in: start..<z)
        }
    }
}
