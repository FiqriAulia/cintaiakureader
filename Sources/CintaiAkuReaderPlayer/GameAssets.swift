import Foundation
import CintaiAkuReader
import ImageIO
import CoreGraphics
import CoreText

/// Script yang sudah di-parse beserta program VM-nya (disalin sekali; interpreter baru memakai ulang `code`).
public struct LoadedScript {
    public let name: String
    public let file: ScriptFile
    public let code: [VMInstruction]
}

/// Slot script awal dari `system.dat` (kolom 65/66, 67/68, 69/70; docs/script-format.md §11.9).
public struct BootSlot: Equatable {
    public let name: String
    public let entry: Int32
}

/// Baris `button.dat` (310 baris; tipe `2222221`): posisi relatif bar induk, dua id gerakan `Interface.spm` (normal, dan keadaan lain) dan label bantuan.
/// Terverifikasi dari pembaca (`CControlBar` `0x481d50`, `CSystemBar` `0x484080` membuat `CButton` per id) dan data (§15.6).
public struct ButtonRow: Equatable {
    public let x: Int, y: Int, c2: Int, motion: Int, altMotion: Int, c5: Int, help: String
}

/// Semua aset lewat `CintaiAkuReaderLibrary` berkebijakan engine (entri pertama menang, tak peka huruf, urutan arsip engine) dan `AssetResolver`.
/// Tidak ada yang diekstrak ke disk; gambar didekode dari `Data` di memori.
public final class GameAssets {
    public let folder: URL
    public let library: CintaiAkuReaderLibrary
    public let resolver: AssetResolver
    /// Baris tunggal `system.dat` (498 kolom).
    public let systemRow: [DatTable.Cell]
    /// [boot, kembali ke judul, keluar (`act_r`)].
    public let bootSlots: [BootSlot]
    /// Baris `event.dat`: (script, id entri) = kolom 4 dan 5; indeks = argumen `0x16b`.
    public let eventRows: [(script: String, entry: Int32)]
    /// Majikoi S: kolom 1 (tanggal/judul) dan kolom 0 (jenis) tiap baris `event.dat`; dipakai peluncur adegan.
    public let eventTitles: [String], eventKinds: [Int]

    /// Baris `button.dat`; indeks = id tombol (bar kontrol = 3…13, bar sistem = 27…29).
    public private(set) var buttonRows: [ButtonRow] = []
    /// Majikoi S: baris `button.dat` mentah (nomor baris S asli, gerakan sudah dinormalkan); `buttonRows` menyusun ulang ke nomor Majikoi 1 sehingga baris panel pengaturan cepat (S 46…55) tidak ikut.
    public private(set) var sButtonRaw: [ButtonRow] = []
    /// Majikoi S: (lebar sel, tinggi huruf) tiap tingkat ukuran teks pesan dan jarak antarbaris (`system.dat` kolom 642…663 / 649); kosong untuk Majikoi 1.
    public private(set) var sTextRows: [(w: Int, h: Int)] = []
    public private(set) var sLineGap = 4
    private var scripts: [String: LoadedScript] = [:]
    var visualByFile: [String: Int] = [:]
    private var spms: [String: SpmDocument?] = [:]
    private var fontDescriptor: CTFontDescriptor?
    private var fonts: [CGFloat: CTFont] = [:]
    private let images = NSCache<NSString, CGImage>()
    private let nmvFiles = NSCache<NSString, NmvBox>()
    private let nmvQueue = DispatchQueue(label: "nmv.prefetch", qos: .userInitiated, attributes: .concurrent)
    private let nmvLock = NSLock()
    private var nmvInflight = Set<String>()
    private let ruleCache = NSCache<NSNumber, RuleBox>()

    /// `patches`: nama arsip patch (mis. `Voice2`); urutan antar-patch di engine belum diketahui, jadi diberikan pemanggil.
    public init(folder: URL, patches: [String]? = nil) throws {
        self.folder = folder
        // Majikoi 1 (JAST): `Voice2…4.pac`; Majikoi S (patch Inggris): `Update2…4.pac` — nomor lebih besar menimpa lebih dulu [dugaan urutan; patch S saat ini hanya Update2–4]
        let defaults = FileManager.default.fileExists(atPath: folder.appendingPathComponent("Update2.pac").path) ? ["Update4", "Update3", "Update2"] : ["Voice4", "Voice3", "Voice2"]
        library = try CintaiAkuReaderLibrary.openFolderEngineOrder(folder, patches: patches ?? defaults)
        resolver = AssetResolver(tables: try AssetTables(library: library), library: library)
        let sys = try DatTable(data: try library.read("system.dat")).rows[0]
        systemRow = sys
        // Majikoi S: `system.dat` memuat enam slot `System.bin` (kolom 57…68 → entri 0, 1, 2, 3, 4, 11): boot = entri 0, kembali ke judul = entri 11 (akhir tutorial), keluar = entri 1 (skit lalu `0x2(0)`)
        let sGame = library.locate("__global.bin") != nil
        if sGame {
            // Majikoi S: tabel ukuran huruf pesan di `system.dat` kolom 642…663 = (jarak 4, lebar sel, tinggi huruf) per tingkat — (18,24) (20,27) (22,30)=normal (25,36) (28,42) (32,48);
            // `@s000N` memilih baris ke-N [V: rekaman `@s0002` = sel 20 / jarak baris 31 = 27 + 4; `@s0001` = (18,24): baris terpanjang 64 huruf × 9 = 576 ≤ lebar kotak teks 600 (kolom 290)]
            let pairs = [(642, 643), (646, 647), (650, 651), (654, 655), (658, 659), (662, 663)]
            if sys.count > 663 { sTextRows = pairs.map { (Int(sys[$0.0].intValue ?? 0), Int(sys[$0.1].intValue ?? 0)) }; sLineGap = Int(sys[649].intValue ?? 4); SizeRun.sRows = sTextRows }
        }
        bootSlots = (sGame ? [(57, 58), (67, 68), (59, 60)] : [(65, 66), (67, 68), (69, 70)]).map { n, e in
            BootSlot(name: sys[n].stringValue ?? "", entry: sys[e].intValue ?? 0)
        }
        let ev = try DatTable(data: try library.read("event.dat"))
        eventRows = ev.rows.map { ($0[4].stringValue ?? "", $0[5].intValue ?? 0) }
        eventTitles = ev.rows.map { $0[1].stringValue ?? "" }
        eventKinds = ev.rows.map { Int($0[0].intValue ?? 0) }
        if let bd = try? DatTable(data: try library.read("button.dat")) {
            var rows = bd.rows.map { r in
                func iv(_ c: Int, _ d: Int) -> Int { Int(r[c].intValue ?? Int32(d)) }
                // Majikoi S: id gerakan `button.dat` S dinormalkan ke penomoran Majikoi 1 (`InterfaceMapS.motionBack`); yang tak punya padanan: nomor S + 10000
                func norm(_ m: Int) -> Int { !isMajikoiS || m < 0 ? m : (InterfaceMapS.motionBack[m] ?? m + 10000) }
                return ButtonRow(x: iv(0, 0), y: iv(1, 0), c2: iv(2, -1), motion: norm(iv(3, -1)), altMotion: norm(iv(4, -1)), c5: iv(5, -1), help: r[6].stringValue ?? "")
            }
            // Majikoi S: `button.dat` S menyisipkan baris baru (Majikoi 1: 25 = gulir bawah … 63 = mode ulang; S: +10 untuk 25…35, +20 untuk 36…63) → susun ulang ke penomoran Majikoi 1
            if isMajikoiS {
                func sIndex(_ i: Int) -> Int { i < 25 ? i : i < 36 ? i + 10 : i < 64 ? i + 20 : i }
                let src = rows
                sButtonRaw = src
                let blank = src[0]
                var out = [ButtonRow](repeating: blank, count: 1000 + src.count)
                for i in 0..<64 { let j = sIndex(i); out[i] = j < src.count ? src[j] : blank }
                // Config (S 88…308): setara Majikoi 1 → nomor Majikoi 1 (68…272); sisanya (S saja) → 1000 + nomor S
                for j in 64..<src.count { out[ConfigMapS.toG1[j] ?? (1000 + j)] = src[j] }
                // Baris ke-12 bagian Display, "Play end-game skits" Yes/No (opsi `exitSkit`, id 118/119 di player): ada di rekaman Windows S (tambalan Inggris) tetapi TIDAK ada di `button.dat` S;
                // dibuat dari baris Yes/No terakhir (S 109/110) satu langkah (20 px) di bawahnya [V rekaman: label + tombol di y 320; teks bantuan D]
                if src.count > 110 {
                    let yes = out[1109], no = out[1110]
                    out[118] = ButtonRow(x: yes.x, y: yes.y + 20, c2: yes.c2, motion: yes.motion, altMotion: yes.altMotion, c5: yes.c5, help: "Play the end-game skit when quitting the game")
                    out[119] = ButtonRow(x: no.x, y: no.y + 20, c2: no.c2, motion: no.motion, altMotion: no.altMotion, c5: no.c5, help: "Do not play the end-game skit")
                }
                rows = out
            }
            buttonRows = rows
        }
        images.countLimit = 160
        // Font game (system.dat kolom 13 = nama font; berkas ada di folder game): dimuat dari memori, tidak didaftarkan global.
        let fontName = sys[13].stringValue ?? "MotoyaLMaruM"
        if let d = try? Data(contentsOf: folder.appendingPathComponent(fontName + ".ttf")),
           let descs = CTFontManagerCreateFontDescriptorsFromData(d as CFData) as? [CTFontDescriptor] {
            fontDescriptor = descs.first
        }
    }

    /// Font game bila ada, selain itu Helvetica Neue.
    public func font(size: CGFloat) -> CTFont {
        if let f = fonts[size] { return f }
        let f = fontDescriptor.map { CTFontCreateWithFontDescriptor($0, size, nil) } ?? CTFontCreateWithName((isMajikoiS ? "Osaka-Mono" : "Helvetica Neue") as CFString, size, nil)       // S: "ＭＳ ゴシック" (lebar tetap) tak ada di macOS → Osaka-Mono (iPadOS: otomatis diganti font sistem)
        fonts[size] = f
        return f
    }
    public var hasGameFont: Bool { fontDescriptor != nil }
    /// Majikoi S (2012): skrip dua-seksi, `__global.bin` ada di `Script.pac`.
    public var isMajikoiS: Bool { library.locate("__global.bin") != nil }

    /// Daftar font teks pesan untuk panah font di Config (`button.dat` 135/136 "Change the text font"): indeks 0 = font game; sisanya keluarga font terpasang yang mendukung bahasa Jepang
    /// (exe menyusun daftar dari font terpasang Windows; isi daftar jelas berbeda di macOS) [D].
    public lazy var fontChoices: [String] = {
        let perfT = PerfLog.now()
        defer { PerfLog.log(String(format: "fontChoices dihitung %.0f ms", PerfLog.ms(since: perfT))) }
        var names = [fontDisplayName.isEmpty ? "Default" : fontDisplayName]
        let fams = (CTFontManagerCopyAvailableFontFamilyNames() as? [String]) ?? []
        for f in fams.sorted() where !f.hasPrefix(".") && f != fontDisplayName {
            let font = CTFontCreateWithName(f as CFString, 12, nil)
            if let langs = CTFontCopySupportedLanguages(font) as? [String], langs.contains("ja") { names.append(f) }
        }
        return names
    }()

    private var choiceFonts: [String: CTFont] = [:]
    /// Font pesan menurut pilihan Config (0 / di luar rentang = font game).
    public func messageFont(size logical: CGFloat, choice: Int) -> CTFont {
        let size = logical
        guard choice > 0, choice < fontChoices.count else { return font(size: size) }
        let key = "\(choice)@\(size)"
        if let f = choiceFonts[key] { return f }
        let f = CTFontCreateWithName(fontChoices[choice] as CFString, size, nil)
        choiceFonts[key] = f
        return f
    }

    /// Muat dan cache script menurut nama (tak peka huruf). nil bila tidak ada di arsip atau tidak valid.
    public func script(named name: String) -> LoadedScript? {
        // `LoadScriptEntry` (0x43c080) memanggil `FUN_00521b00(nama, "bin")` = ganti ekstensi nama skrip dengan `.bin` (3 byte di 0x5531c8 = "bin"): `gotoScript("ACT_S_スタッフルーム.src", 0)`
        // (menu AFTER STORY → ruang staf, `system.bin`) berjalan di game asli. Nama persis diutamakan; bila tak ada, coba `<nama tanpa ekstensi>.bin` [V kode exe].
        guard let loc = library.locate(name) ?? Self.binName(name).flatMap({ library.locate($0) }) else { return nil }
        let key = loc.entry.name.lowercased()
        if let s = scripts[key] { return s }
        guard let data = try? library.read(loc.entry.name), let f = try? ScriptFile(data: data) else { return nil }
        let s = LoadedScript(name: loc.entry.name, file: f, code: f.instructions())
        scripts[key] = s
        return s
    }

    static func binName(_ name: String) -> String? {
        guard let dot = name.lastIndex(of: ".") else { return name + ".bin" }
        let stem = String(name[name.startIndex..<dot])
        let bin = stem + ".bin"
        return bin.caseInsensitiveCompare(name) == .orderedSame ? nil : bin
    }

    /// `.spm` penuh (geometri bagian/sel), di-cache; nil bila tidak ada atau tidak valid.
    public func spmDocument(_ name: String) -> SpmDocument? {
        let key = name.lowercased()
        if let c = spms[key] { return c }
        let doc = data(name).flatMap { try? SpmDocument(data: $0) }
        spms[key] = .some(doc)
        return doc
    }

    /// Kolom bilangan `system.dat` (baris tunggal), 0 bila bukan bilangan.
    public func sysInt(_ col: Int) -> Int { col < systemRow.count ? Int(systemRow[col].intValue ?? 0) : 0 }

    /// Bagian `.spm` yang ditunjuk bingkai pertama gerakan `motion` (`FUN_0041afb0`: id gerakan → bagian). nil bila tak ada.
    /// Nomor gerakan `Interface.spm` (penomoran Majikoi 1 di seluruh kode UI) → nomor berkas ini; −1 bila S tak punya padanannya.
    public func uiMotion(_ m: Int) -> Int {
        guard isMajikoiS else { return m }
        if m >= 10000 { return m - 10000 }
        return InterfaceMapS.motion[m] ?? -1
    }
    /// Nomor bagian `Interface.spm` (Majikoi 1) → bagian berkas ini; −1 bila tak ada padanan.
    public func uiPart(_ p: Int) -> Int { isMajikoiS ? (InterfaceMapS.part[p] ?? -1) : p }
    /// Kolom `system.dat` posisi UI (penomoran Majikoi 1; S: kolom bergeser, mis. 187 → 378 = x bar kontrol 195).
    /// Bar UI di tepi layar (`Interface.spm` + tombol `button.dat`), dipasang pada x tetap. Majikoi S: tiap bar membaca x dari `system.dat` — kontrol 378 (195), sistem 381 (505), auto 383 (430), skip 385 (430),
    /// mode tambahan 388 (368), suara 390 (480), slideshow 392 (380) [V exe: konstruktor `FUN_005688d0`, `00566db0`, `00568ca0`, `00568160`?, `00568560`, `005670e0`, `00567410` mengisi `+0x1b8` dari kolom itu].
    /// Majikoi 1: kontrol kolom 187, sistem kolom 190; lainnya tetap di kode [K].
    public enum BarKind { case control, system, auto, skip, extraMode, sound, slideshow }
    public func barX(_ k: BarKind) -> Double {
        if isMajikoiS {
            let col: [BarKind: Int] = [.control: 378, .system: 381, .auto: 383, .skip: 385, .extraMode: 388, .sound: 390, .slideshow: 392]
            return Double(sysInt(col[k]!))
        }
        switch k {
        case .control: return Double(sysInt(187))
        case .system: return Double(sysInt(190))
        case .auto, .skip: return 430
        case .extraMode, .slideshow: return 0
        case .sound: return 330
        }
    }
    public func uiSysInt(_ g1Col: Int) -> Int { sysInt(isMajikoiS ? [187: 378][g1Col] ?? g1Col : g1Col) }
    /// Nama (Jepang) gerakan `Interface.spm` untuk id penomoran Majikoi 1 / khusus S (+10000); "" bila tak ada.
    public func uiMotionName(_ m: Int) -> String {
        guard m >= 0, let doc = spmDocument("Interface.spm") else { return "" }
        let n = uiMotion(m)
        return n >= 0 && n < doc.motions.count ? doc.motions[n].nameString : ""
    }
    /// Seperti `partIndex(of:in:)` untuk gerakan `Interface.spm` bernomor Majikoi 1.
    public func uiPartIndex(of motion: Int, in doc: SpmDocument) -> Int? { partIndex(of: uiMotion(motion), in: doc) }

    public func partIndex(of motion: Int, in doc: SpmDocument) -> Int? {
        guard motion >= 0, motion < doc.motions.count, let v = doc.motions[motion].frames.first?.values.first else { return nil }
        let i = Int(v)
        return i >= 0 && i < doc.parts.count ? i : nil
    }

    /// Peta aturan transisi `Rule%02d.fil` (indeks 0-based → nomor berkas indeks + 1, `FUN_00496c10`: `sprintf("Rule%02d.fil", (a & 0xffff) + 1)`): 8 byte kepala
    /// (lebar, tinggi u32 LE = 800, 600) + 800×600 byte 8-bit, baris atas dulu [V]. nil bila tak ada/rusak.
    public func ruleMap(_ index: Int) -> [UInt8]? {
        let key = NSNumber(value: index)
        if let c = ruleCache.object(forKey: key) { return c.pixels as [UInt8] }
        guard let d = data(String(format: "Rule%02d.fil", index + 1)), d.count == 8 + 800 * 600,
              d[d.startIndex] == 0x20, d[d.startIndex + 1] == 0x03, d[d.startIndex + 4] == 0x58, d[d.startIndex + 5] == 0x02 else { return nil }
        let px = [UInt8](d.dropFirst(8))
        ruleCache.setObject(RuleBox(px), forKey: key)
        return px
    }

    /// Nama font game (`system.dat` kolom 13) dan pesan contoh Config (kolom 27) [V].
    /// Nama font game di pemilih "Font Type": Majikoi 1 = kolom 13 (`MotoyaLMaruM`); Majikoi S = kolom 199 ("ＭＳ ゴシック", ditampilkan "MS ゴシック" [V rekaman Config]).
    public var fontDisplayName: String {
        if isMajikoiS, systemRow.count > 199, let n = systemRow[199].stringValue, !n.isEmpty { return n.precomposedStringWithCompatibilityMapping }
        return systemRow.count > 13 ? (systemRow[13].stringValue ?? "") : ""
    }
    public var sampleMessage: String { sampleMessages.first ?? "" }
    /// Pesan contoh di Config (kotak "Displaying and clearing sample messages"): Majikoi 1 = kolom 27; Majikoi S = kolom 443 dan 444 (ditampilkan bergantian) [V rekaman: "This is a sample message." lalu "Thank us, the almighty lords…"].
    public var sampleMessages: [String] {
        let cols = isMajikoiS ? [443, 444] : [27]
        return cols.compactMap { $0 < systemRow.count ? systemRow[$0].stringValue : nil }.filter { !$0.isEmpty }
    }
    /// Nilai awal warna teks kelompok k (`FontColor.dat` kolom 1…3, 0…16); nil bila tak ada.
    public func fontColorRGB(_ k: Int) -> [Int]? {
        guard let d = data("FontColor.dat"), let t = try? DatTable(data: d), k >= 0, k < t.rows.count, t.rows[k].count >= 4 else { return nil }
        // Majikoi S: 5 kolom (nama, teks, R, G, B) — kolom 1 berisi teks, RGB di kolom 2…4 (dulu terbaca bergeser: merah jadi 16 dan biru terbuang, teks tampak merah muda) [V rekaman Windows: teks abu-putih netral]
        let first = t.rows[k].count >= 5 && t.rows[k][1].intValue == nil ? 2 : 1
        return (first..<(first + 3)).map { Int(t.rows[k][$0].intValue ?? 16) }
    }

    /// Nama kelompok warna teks ke-k (`FontColor.dat` kolom 0).
    public func fontColorName(_ k: Int) -> String {
        guard let d = data("FontColor.dat"), let t = try? DatTable(data: d), k >= 0, k < t.rows.count else { return "" }
        return t.rows[k][0].stringValue ?? ""
    }

    /// Nama aset yang dirujuk tetapi tidak ada di arsip (diisi `has`; dipakai audit korpus). Terkunci sederhana.
    private let missLock = NSLock()
    private var missLog: [String: Int] = [:]
    public var missedAssets: [String: Int] { missLock.lock(); defer { missLock.unlock() }; return missLog }
    public func resetMissedAssets() { missLock.lock(); missLog = [:]; missLock.unlock() }

    public func has(_ name: String) -> Bool {
        if library.locate(name) != nil || alternateImage(name) != nil { return true }
        missLock.lock(); missLog[name, default: 0] += 1; missLock.unlock()
        return false
    }

    public func data(_ name: String) -> Data? {
        if let d = try? library.read(name) { return d }
        return alternateImage(name).flatMap { try? library.read($0) }
    }

    /// Skrip merujuk `CI000001.png` yang tidak ada di arsip mana pun (hanya `ci000001.bmp` = dua hermit crab di `System.pac`; dipanggil sekali, di `act_e` entri 150 pada baris
    /// pembicara "Matsukaze", tepat sesudah `CI000012.bmp` = gambar Matsukaze). Pemain menetapkan: gambar itu harus Matsukaze (dia yang berbicara) → `CI000012.bmp` [permintaan pemain,
    /// 11 Okt; sebelumnya `.png` → `.bmp` saudaranya (hermit crab) sebagai dugaan]. Berkas `.png` asli kemungkinan ada di arsip patch `Update*.pac` yang tidak ada di folder ini [D].
    static let imageOverrides: [String: String] = ["ci000001.png": "CI000012.bmp"]

    /// Bila `.png`/`.bmp` yang diminta tak ada, pakai saudaranya [D] (audit korpus), kecuali ada penimpa eksplisit di atas.
    func alternateImage(_ name: String) -> String? {
        if let o = Self.imageOverrides[name.lowercased()], library.locate(o) != nil { return o }
        let ns = name as NSString, ext = ns.pathExtension.lowercased()
        guard ext == "png" || ext == "bmp" else { return nil }
        let alt = ns.deletingPathExtension + (ext == "png" ? ".bmp" : ".png")
        return library.locate(alt) != nil ? alt : nil
    }

    /// Nama SE yang dirujuk skrip tetapi tidak ada persis di arsip, mis. `SE78.ogg` (arsip: `SE078.ogg`) dan `SE0208.ogg` (arsip: `SE208.ogg`) — audit korpus: ±600 pemutaran senyap.
    /// Dicoba angka yang sama dengan nol di depan dinormalkan (3 digit, lalu tanpa nol); nama aslinya diutamakan. Apakah exe asli juga senyap di sini tidak diketahui [D].
    public func resolveSE(_ name: String) -> String {
        if library.locate(name) != nil { return name }
        let ns = name as NSString, base = ns.deletingPathExtension, ext = ns.pathExtension
        guard base.count > 2, base.lowercased().hasPrefix("se"), let n = Int(base.dropFirst(2)) else { return name }
        for cand in [String(format: "SE%03d", n), "SE\(n)"] where cand.caseInsensitiveCompare(base) != .orderedSame {
            let f = cand + "." + ext
            if library.locate(f) != nil { return f }
        }
        return name
    }

    /// Gambar PNG/BMP didekode dengan ImageIO dari memori. BMP 32-bit memakai `BMPDecoder` (alfa berkas diabaikan seperti pemuat exe, §17.2).
    public func image(_ name: String) -> CGImage? {
        let key = name.lowercased() as NSString
        if let c = images.object(forKey: key) { return c }
        let perfT = PerfLog.now()
        defer { if PerfLog.enabled { let t = PerfLog.ms(since: perfT); if t > 5 { PerfLog.log(String(format: "image MISS %@ %.1f ms", name, t)) } } }
        guard let d = data(name) else { return nil }
        var decoded: CGImage?
        if let inf = BMPDecoder.info(d), inf.bitsPerPixel == 32 { decoded = BMPDecoder.image(d, keyBlack: false) }
        if decoded == nil, let src = CGImageSourceCreateWithData(d as CFData, nil) { decoded = CGImageSourceCreateImageAtIndex(src, 0, nil) }
        guard let img = decoded else { return nil }
        images.setObject(img, forKey: key)
        return img
    }

    /// Gambar overlay (`0xae`): piksel hitam murni transparan seperti permukaan exe (§17.2). BMP non-24-bit/PNG: sama dengan `image`.
    public func overlayImage(_ name: String) -> CGImage? {
        let key = ("ov:" + name.lowercased()) as NSString
        if let c = images.object(forKey: key) { return c }
        guard let d = data(name), BMPDecoder.info(d) != nil, let img = BMPDecoder.image(d, keyBlack: true) else { return image(name) }
        images.setObject(img, forKey: key)
        return img
    }
}

extension GameAssets {
    /// Indeks pertama `visual.dat` untuk nama berkas gambar (tak peka huruf, `.png` opsional) — Majikoi S membuat latar/CG dengan NAMA, galeri mencatat indeksnya.
    public func visualIndex(forFile name: String) -> Int? {
        if visualByFile.isEmpty {
            for (i, v) in resolver.tables.visual.enumerated() where !v.file.isEmpty { let k = v.file.lowercased(); if visualByFile[k] == nil { visualByFile[k] = i } }
        }
        let k = name.lowercased()
        return visualByFile[k] ?? visualByFile[k + ".png"] ?? visualByFile[k.replacingOccurrences(of: ".png", with: "")]
    }
    /// Film overlay `.nmv` (Majikoi S) dari arsip; `nil` bila tak ada / rusak. Disimpan di cache (berkas utuh, maks ±9 MB).
    public func nmv(_ name: String) -> NmvFile? {
        let key = name.lowercased() as NSString
        if let b = nmvFiles.object(forKey: key) { return b.file }
        guard let d = data(name), let f = try? NmvFile(d) else { return nil }
        nmvFiles.setObject(NmvBox(f), forKey: key)
        return f
    }

    /// Frame `.nmv` pada `ms` ms sejak objek dibuat; animasi BERULANG (garis fokus 100 ms hidup ≥ 250 ms di skrip [D]).
    /// Periode = waktu frame terakhir + selang frame terakhir; satu-satunya frame → statis.
    public func nmvImage(_ name: String, elapsedMS ms: Int) -> CGImage? {
        guard let f = nmv(name), f.frameCount > 0 else { return nil }
        var idx = 0
        if f.frameCount > 1 {
            let last = f.frameTimes[f.frameCount - 1], step = max(1, last - f.frameTimes[f.frameCount - 2])
            idx = f.frameIndex(atMS: max(0, ms) % (last + step))
        }
        let base = "nmv:\(name.lowercased()):"
        // frame berikutnya didekode di latar belakang supaya pemutaran tidak tersendat (dekode JPEG 800×600 ≈ 10–30 ms per frame)
        if f.frameCount > 1 {
            for d in 1...6 {
                let j = (idx + d) % f.frameCount, k = base + String(j)
                if images.object(forKey: k as NSString) != nil { continue }
                nmvLock.lock(); let fresh = nmvInflight.insert(k).inserted; nmvLock.unlock()
                if fresh { nmvQueue.async { [weak self] in
                    if let img = try? f.image(frame: j) { self?.images.setObject(img, forKey: k as NSString) }
                    self?.nmvLock.lock(); self?.nmvInflight.remove(k); self?.nmvLock.unlock()
                } }
            }
        }
        if let c = images.object(forKey: (base + String(idx)) as NSString) { return c }
        guard let img = try? f.image(frame: idx) else { return nil }
        images.setObject(img, forKey: (base + String(idx)) as NSString)
        return img
    }
}

final class VisualIndexBox { var map: [String: Int]; init(_ m: [String: Int]) { map = m } }
final class NmvBox { let file: NmvFile; init(_ f: NmvFile) { file = f } }

/// Pembungkus peta aturan untuk `NSCache`.
final class RuleBox { let pixels: [UInt8]; init(_ p: [UInt8]) { pixels = p } }
