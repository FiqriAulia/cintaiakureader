import Foundation

/// Sumber acak untuk fungsi `0xc`. Rentang `[0, n)` adalah dugaan-kuat (docs/script-format.md §11.10), BELUM terverifikasi.
public protocol RandomSource {
    /// Mengembalikan nilai dalam `0 ..< n` (n > 0).
    mutating func next(below n: Int) -> Int
}

/// Rumus gaya MSVC `rand()` (`seed*0x343fd + 0x269ec3`, `(seed >> 16) & 0x7fff`) yang terlihat di engine; `% n`.
public struct LCGRandom: RandomSource {
    public var seed: UInt32
    public init(seed: UInt32) { self.seed = seed }
    public mutating func next(below n: Int) -> Int {
        guard n > 0 else { return 0 }
        seed = seed &* 0x343fd &+ 0x269ec3
        return Int((seed >> 16) & 0x7fff) % n
    }
}

/// Tingkat dukungan sebuah fungsi script di player ini.
public enum FunctionSupport: String {
    case verified = "didukung (terverifikasi)"
    case approximated = "didukung (dugaan, ditandai)"
    case cut = "dipotong (efek visual dilewati)"
    case noop = "diketahui, tanpa efek di player"
    case unsupported = "BELUM didukung"
}

/// Daftar fungsi menurut docs/script-format.md §8, §9, §11. Tidak ada tebakan di luar daftar ini: sisanya `unsupported`.
public enum PlayerFunctions {
    public static func support(_ f: Int) -> FunctionSupport {
        if verified.contains(f) { return .verified }
        if approximated.contains(f) { return .approximated }
        if noop.contains(f) { return .noop }
        if cut.contains(f) { return .cut }
        return .unsupported
    }

    public static func name(_ f: Int) -> String {
        if let n = names[f] { return n }
        if let t = TransitionTable.table[f] {
            switch t.kind { case .enter: return "transitionIn"; case .exit(let w): return w ? "transitionOutWhite" : "transitionOutBlack" }
        }
        if (0x10b...0x11f).contains(f) || f == 0xf0 { return "waitTransition" }
        return "0x" + String(f, radix: 16)
    }

    /// Fungsi yang nilai kembalinya tidak diketahui (jangan ditebak): kosong sejak fase 6. `0xa9` dan `0xab` mengembalikan 0 (disassembly),
    /// hasil pilihan ditulis ke register A oleh objek menu (`CSelectMenuManager`/`CSelectButtonManager`, §13).
    public static let unknownReturn: Set<Int> = []

    static let verified: Set<Int> = Set([0x13, 0x14, 0x26, 0x27, 0x28, 0x29, 0x17c, 0x17b, 0x177, 0x1a, 0x159, 0xae, 0x120, 0x122, 0x123, 0x126, 0x4e, 0x180, 0x182, 0x174, 0x175,
                                     0x16a, 0x16b, 0x16c, 0x16d, 0x16e, 0x16f, 0x15e, 0x15f, 0x33, 0x34, 0xa, 0xc,
                                     0xa9, 0xab, 0x6c, 0x2e, 0x1e, 0x86, 0x87, 0x8e,
                                     0x160, 0x162, 0x164, 0x166, 0x168,
                                     0x1, 0xf, 0xf0, 0x7e, 0x6e, 0x13c, 0x192] + Array(0x6e...0x7f) + Array(0x13c...0x14a).filter { $0 != 0x140 } + Array(0x10b...0x11f))
    /// Dugaan (ditandai di log): pembuka/penutup jendela pesan, pilihan, teks tanpa pembicara, gambar berkas, getter flag.
    /// Efek berwaktu fase 8: keadaan akhir dan waktu terverifikasi dari kode; bentuk visual (jenis wipe, gelombang getar) dugaan.
    static let approximated: Set<Int> = Set(TransitionTable.list + [0xff, 0x105, 0x101, 0xf6, 0xf8, 0xfc, 0x102, 0x134, 0x5c, 0x130, 0x56, 0x57, 0x64, 0x4f, 0x131, 0x127, 0x84, 0xb2, 0xb7, 0xb0, 0xb5, 0x13a, 0x12b, 0x12e, 0x140, 0x53, 0x55, 0x58, 0x6f, 0x82, 0x176, 0xf1, 0xf2, 0xf3, 0xf4, 0xf5]).union([0x136, 0x138, 0xfb, 0x1a4, 0x1a5, 0x1a6, 0x18e, 0x2c, 0xe, 0x54, 0x5b, 0xaf, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x157, 0x158, 0x15a, 0xa8, 0x44, 0x45, 0x17e, 0x121, 0x161, 0x163, 0x165, 0x167, 0x169])
    /// Efek visual yang sengaja dilewati (cut): transisi dan gerak/efek sprite.
    static let cut: Set<Int> = {
        var c: Set<Int> = [0xc0, 0xd6, 0xe0, 0xe1, 0xe2, 0xe3, 0xe4, 0xe5, 0xeb, 0xf0,
                           0x127, 0x13a, 0x13c, 0xf, 0x64, 0x6e, 0xba, 0xbb, 0xbc, 0xbd, 0xbe, 0xbf, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8]
        // Keluarga efek (fase 7, docs/script-format.md §14.2): struktur handler sama, wujud efek tidak ditiru.
        c.formUnion(0xb0...0xb3)            // zoom/geser latar
        c.formUnion(0xc0...0x11f)           // transisi adegan (g_ScriptWaitState = 0x80 bila diminta menunggu)
        c.formUnion(0x4f...0x68)            // aksi layer gambar (gerak/skala/alfa) dengan bendera tunggu
        c.formUnion(0x6f...0x7f)            // tunggu/pesan aksi layer gambar
        c.formUnion(0x128...0x14a)          // aksi sprite dan tunggu aksi sprite
        return c
    }()
    /// Tanpa efek di player: objek yang dioperasikan tidak pernah dibuat (mis. layer 100, objek animasi, layer teks) atau hanya bendera tanpa pembaca di player.
    static let noop: Set<Int> = [0x2d, 0x25, 0x0,
                                 0x6d, 0x91, 0x23, 0x2a, 0x2b, 0x21, 0x22,
                                 0x81, 0x184, 0x11, 0x12, 0x65, 0x139, 0x13b]       // 0x11/0x12: metode 3/4 objek `CControlBar` (`DAT_00640920`; menunjuk bar kontrol, dibuat di `CNeXAS_Init` bersama kunci bar `DAT_00632978`): dipanggil di sekitar film akhir (UI mati, film penuh layar) — tanpa efek terlihat di player [K]

    static let names: [Int: String] = [
        0x159: "message", 0x15a: "textOnly", 0x157: "messageWindowBegin", 0x158: "messageWindowEnd", 0xa8: "addChoice",
        0xae: "setBackground", 0x120: "showSprite", 0x121: "showSpriteXY", 0x122: "hideSprite", 0x123: "swapSpriteLayers",
        0x126: "removeSpriteNow", 0x127: "moveSprite", 0x13a: "spriteEffect", 0x13c: "waitSpriteAction", 0x4e: "clearImageLayer",
        0x44: "showImageFile", 0x180: "playBGM", 0x182: "stopBGM", 0x174: "playSE", 0x175: "playSE(channel)", 0x176: "playSE(channel, long)",
        0x16a: "gotoScript", 0x16b: "gotoEventRow", 0x16c: "gotoEntry", 0x16d: "callEffect", 0x16e: "callEntry", 0x16f: "return",
        0x15e: "setSysReg", 0x15f: "getSysReg", 0xa: "exit", 0xc: "rand", 0x33: "isReplayMode", 0x34: "isEventMode",
        0x160: "setFlag160", 0x161: "getFlag160", 0x162: "setFlag162", 0x163: "getFlag162", 0x164: "setFlag164", 0x165: "getFlag164",
        0x166: "setFlag166", 0x167: "getFlag166", 0x168: "setFlag168(eventSeen)", 0x169: "getFlag168",
        0xa9: "runChoiceMenu", 0xab: "runLayerMenu", 0x6c: "setLayerClickable", 0x6e: "waitImageAction", 0x64: "imageLayerFade", 0x45: "showAnimationFile", 0x2c: "autoSave", 0x54: "imageLayerZoom", 0x5b: "imageLayerShake", 0x2d: "markSavePoint?", 0x2e: "getLocalTime", 0x1e: "playSystemVoice", 0x0: "switchConfigPack", 0x17e: "playBGM(variant)", 0xaf: "resetSceneHidden", 0x192: "waitSound?", 0x11: "controlBar(11)?", 0x12: "controlBar(12)?", 0xe3: "fadeOut?",
        0xf: "wait", 0x14: "uiOff", 0x13: "uiOn",
        0x17b: "stopSE", 0x25: "endSilentReplay", 0x1: "resetScene", 0x18e: "stopBGMChannelA", 0x84: "setLayerFrame", 0x6d: "setLayerFlags",
        0x177: "stopSEChannel", 0x91: "clearTextLayer", 0x23: "clearAppModeFlag", 0x26: "clearFlag6311b9", 0x27: "setFlag6311b9",
        0x131: "spriteEffect", 0x4f: "imageLayerMove", 0x7e: "imageLayerWait", 0xb0: "bgZoom", 0xb2: "bgBrightness",  0xe: "playMovie(.mpg)", 0x81: "setLayerScale", 0x82: "setLayerPivot", 0x17c: "waitSE", 0x184: "setBGMVolume",
    ]
}

/// Perubahan ukuran font di dalam teks pesan (`@sAABB`): sejak `offset` (satuan UTF-16 pada `text`) tinggi font = `size` (BB).
/// Satu perubahan ukuran font `@sAABB`: `size` = BB (tinggi font), `cell` = AA (lebar sel; `CreateFontA` lebar = AA/2 [V: baris bertag `@s1826` di korpus (2.855 baris) hanya muat dalam batas ±572 px bila lebar huruf = 18/22 dari bawaan]).
/// `cell` nil = tak diketahui (simpanan lama / AA = 0): lebar mengikuti tinggi seperti dulu.
public struct SizeRun: Equatable, Codable {
    public var offset: Int; public var size: Int; public var cell: Int? = nil
    public init(offset: Int, size: Int, cell: Int? = nil) { self.offset = offset; self.size = size; self.cell = cell }

    /// Lebar sel (AA) yang dipakai tiap tinggi font (BB) di seluruh skrip [V korpus: 3.599 tag `@s`; untuk tiap BB satu AA mendominasi 99–100%]. Dipakai memulihkan run dari simpanan lama
    /// (dibuat sebelum `cell` disimpan) supaya baris bertag tidak terlalu lebar dan melewati tepi layar.
    static let corpusCell: [Int: Int] = [10: 10, 14: 14, 15: 15, 17: 17, 22: 22, 23: 20, 24: 16, 25: 25, 26: 18, 27: 18, 28: 22, 30: 30, 33: 30, 38: 30, 40: 40, 44: 36, 55: 44]
    public static func inferredCell(forHeight bb: Int) -> Int? { corpusCell[bb] }
    /// Salinan dengan `cell` terisi dari tabel korpus bila belum ada dan tingginya dikenal.
    /// Majikoi S: tabel ukuran teks pesan (lebar sel, tinggi huruf) dari `system.dat` kolom 642…663; diisi `GameAssets` S, bawaan = nilai berkas.
    nonisolated(unsafe) static var sRows: [(w: Int, h: Int)] = [(18, 24), (20, 27), (22, 30), (25, 36), (28, 42), (32, 48)]
    /// `@s000N` (AA = 0) memilih baris ke-N tabel di atas (N = 3 = ukuran normal).
    static func shrinkSize(level n: Int) -> Int { sRows[min(max(n, 1), sRows.count) - 1].h }
    static func shrinkCell(level n: Int) -> Int { sRows[min(max(n, 1), sRows.count) - 1].w }

    public func withInferredCell() -> SizeRun { cell != nil ? self : SizeRun(offset: offset, size: size, cell: Self.inferredCell(forHeight: size)) }
}

/// Penyaring teks pesan: `@v<token>` (suara), `@n` (baris baru), `@sAABB` (tinggi font BB — `@s1826` = bawaan 26 [V: klip asli `@s4455BEGIN!!!`, `@s3038Let's…` tampil besar]; AA = lebar sel, diabaikan),
/// `@k` (lanjut tanpa klik; teks `0x15a` berikutnya DISAMBUNG ke jendela yang sama [V klip]), `@i`/`@w` + angka; `@h`/`@H` + nama sprite dibuang dan dihitung.
public struct ParsedMessage: Equatable {
    public var text: String
    public var voice: String?
    public var ignoredTags: [Character: Int]
    public var sizeRuns: [SizeRun] = []
    public var keep = false
    /// `@a`: pesan maju sendiri dengan jeda AUTO tanpa klik (`FUN_00469ca0` case 'a': `g_ScriptWaitState = 0x10`; `FUN_0043a090` memakai rumus jeda AUTO yang sama) [V kode exe].
    public var autoAdvance = false
    /// `@e`: maju sendiri begitu teks tampil penuh dan suara selesai, tanpa jeda AUTO (`FUN_00469ca0` case 'e': `g_ScriptWaitState = 0x20`; `FUN_0043a090`: suara ada → tunggu objek suara habis,
    /// tanpa suara → tunggu teks selesai) [V kode exe; 13 pemakaian di korpus].
    public var endAdvance = false
    /// `@wNNNN`: jeda mesin ketik sebelum huruf di `offset` (satuan UTF-16 `text`) sebesar `NNNN·24/5` satuan penundaan huruf (1/8 frame) (`FUN_00469ca0` case 'w') [V kode exe].
    public var pauses: [TextPause] = []
    /// `@iNN` (dua angka): warna teks sejak posisi itu = warna karakter nomor NN (`FUN_00469ca0` case 'i': `+0x180 = v[NN]`, `v` = vektor warna per karakter `0x64b4e0` yang dipakai juga untuk warna pesan
    /// (`*(0x64b4ec + idKarakter·4)`)); 315 pemakaian di korpus, semuanya `@i20` (karakter 20 = kelompok warna 9 "Minor Characters") untuk kalimat pikiran dalam tanda kurung [V kode exe].
    public var inkRuns: [InkRun] = []
    /// `@h<nama>` / `@H<nama>`: ganti wajah jendela pesan ke `Face.pac` `F_<nama>.png` (mis. `S25_TETSU_0_00A_05_00_N` → `F_S25_TETSU_0_00A_05_00_N.png`) [V: berkas ada untuk nama di tag].
    public var faceToken: String?
    /// Tag `@H` (huruf besar): hanya wajah jendela pesan yang diganti; `@h` (kecil) juga mengganti pose sprite deret kostum yang sama [V kode `FUN_00469ca0` case 'H'/'h'].
    public var faceOnly = false
}

/// Teks pesan game Inggris ditulis dalam byte ANSI (`CreateFontA` charset 0), bukan Shift-JIS: byte `0xA1…0xBF` dan `0xC0…0xDF` memilih glyph Latin-1 yang oleh `MotoyaLMaruM.ttf` dipakai ulang
/// sebagai simbol (`0xB2` = ♪, `0xA9` = ☆, `0xAA` = ○, `0xAB` = △, `0xAC` = □ …) [V: glyph font + 166× `ｲ` dan 90× `ｩ` selalu berupa satu huruf besar `@s…`]. Pembaca arsip mendekode semuanya sebagai Shift-JIS, sehingga byte itu jadi
/// katakana setengah-lebar U+FF61…U+FF9F (ｲ, ｩ …); fungsi ini mengembalikan ke karakter Latin-1 dengan byte yang sama supaya font menggambar simbol aslinya. Karakter lain tidak berubah.
public func ansiGlyph(_ c: Character) -> Character {
    guard c.unicodeScalars.count == 1, let u = c.unicodeScalars.first, (0xFF61...0xFF9F).contains(u.value),
          let m = UnicodeScalar(0xA1 + (u.value - 0xFF61)) else { return c }
    return Character(m)
}

/// `ansiGlyph` untuk seluruh string (simpanan lama berisi teks yang diurai sebelum perbaikan ini).
public func ansiGlyphs(in s: String) -> String { String(s.map(ansiGlyph)) }

/// Perubahan warna teks dari `@iNN`: sejak huruf ke-`offset` (UTF-16, pada teks tanpa tag) memakai warna karakter `characterId`.
public struct InkRun: Equatable, Codable {
    public var offset: Int, characterId: Int
    public init(offset: Int, characterId: Int) { self.offset = offset; self.characterId = characterId }
}

/// `InkRun` yang sudah diselesaikan engine: sejak `offset` teks memakai kelompok warna `group` (`char.dat` kolom pertama; −1 = gaya bawaan).
public struct ColorRun: Equatable, Codable {
    public var offset: Int, group: Int
    public init(offset: Int, group: Int) { self.offset = offset; self.group = group }
}

/// Jeda mesin ketik dari `@wNNNN`: sebelum huruf ke-`offset` (UTF-16, pada teks tanpa tag) tambahkan `units` satuan penundaan (1/8 frame).
public struct TextPause: Equatable, Codable {
    public var offset: Int, units: Int
    public init(offset: Int, units: Int) { self.offset = offset; self.units = units }
}

public func parseMessageText(_ raw: String) -> ParsedMessage {
    var out = "", voice: String? = nil, keep = false, autoAdvance = false, endAdvance = false, faceToken: String? = nil, faceOnly = false
    var pauses: [TextPause] = [], inks: [InkRun] = []
    var ignored: [Character: Int] = [:], runs: [SizeRun] = []
    let chars = Array(raw)
    var i = 0
    func isTokenChar(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber || c == "_") }
    func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
    while i < chars.count {
        let c = chars[i]
        guard c == "@", i + 1 < chars.count else { out.append(ansiGlyph(c)); i += 1; continue }
        let t = chars[i + 1]
        i += 2
        switch t {
        case "v":
            var tok = ""
            while i < chars.count, isTokenChar(chars[i]) { tok.append(chars[i]); i += 1 }
            if voice == nil { voice = tok }
            while i < chars.count, chars[i] == " " { i += 1 }   // spasi pemisah sesudah token suara
        case "n": out.append("\n")
        case "s":
            // tepat 4 angka AABB; teks sesudahnya boleh diawali angka (`@s30331!` = `@s3033` + "1!")
            var d = ""
            while d.count < 4, i < chars.count, isDigit(chars[i]) { d.append(chars[i]); i += 1 }
            ignored[t, default: 0] += 1
            if d.count == 4, let bb = Int(d.suffix(2)), bb > 0 {
                let aa = Int(d.prefix(2)) ?? 0
                // `@s000N` (AA = 0, N = 1…9) hanya ada di skrip Majikoi S berbahasa Inggris (tambalan): pesan panjang diperkecil N tingkat — BUKAN tinggi font N px.
                // Video asli: N = 2 → lebar sel 20 (bukan 22), jarak baris 31 (bukan 34) [V video Windows]; N = 1 dan 3 diinterpolasi [D]
                if aa == 0, bb < 10 { runs.append(SizeRun(offset: out.utf16.count, size: SizeRun.shrinkSize(level: bb), cell: SizeRun.shrinkCell(level: bb))) }
                else { runs.append(SizeRun(offset: out.utf16.count, size: bb, cell: aa > 0 ? aa : nil)) }
            }
        case "k": keep = true; ignored[t, default: 0] += 1
        case "a": autoAdvance = true; ignored[t, default: 0] += 1
        case "e": endAdvance = true; ignored[t, default: 0] += 1
        case "w":
            // 4 angka; jeda = N·0x18/5 satuan penundaan (`FUN_00469ca0`: `+0x1e4 += N*0x18/5`)
            ignored[t, default: 0] += 1
            var d = ""
            while d.count < 4, i < chars.count, isDigit(chars[i]) { d.append(chars[i]); i += 1 }
            if d.count == 4, let n = Int(d), n > 0 { pauses.append(TextPause(offset: out.utf16.count, units: n * 24 / 5)) }
        case "i":
            // tepat dua karakter angka (exe membaca dua byte: `(c1 − '0')·10 + (c2 − '0')`)
            ignored[t, default: 0] += 1
            var d = ""
            while d.count < 2, i < chars.count, isDigit(chars[i]) { d.append(chars[i]); i += 1 }
            if d.count == 2, let n = Int(d) { inks.append(InkRun(offset: out.utf16.count, characterId: n)) }
        case "h", "H":
            ignored[t, default: 0] += 1
            var tok = ""
            while i < chars.count, isTokenChar(chars[i]) { tok.append(chars[i]); i += 1 }
            if !tok.isEmpty { faceToken = tok; faceOnly = t == "H" }
        default:
            if t.isLetter && t.isASCII { ignored[t, default: 0] += 1 } else { out.append("@"); out.append(t) }
        }
    }
    return ParsedMessage(text: out, voice: voice, ignoredTags: ignored, sizeRuns: runs, keep: keep, autoAdvance: autoAdvance, endAdvance: endAdvance, pauses: pauses, inkRuns: inks, faceToken: faceToken, faceOnly: faceOnly)
}
