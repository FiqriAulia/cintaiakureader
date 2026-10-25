import Foundation

/// Pengaturan pemain (layar Konfigurasi; format sendiri, disimpan `config.json`). Nilai awal dan rentang meniru `FUN_00407fd0` (isi bawaan konfigurasi exe): kecepatan 0x10 = 16 dari 0…32 [V].
public struct PlayerSettings: Codable, Equatable {
    /// Nilai awal Config menurut game. Majikoi S: SEMUA kontrol Config diisi dari `system.dat` lewat `ConfigMapS.applyExeDefaults` (pemetaan deskriptor `FUN_0057e2f0` ↔ id `button.dat`); contoh: `system.dat` kolom 165 = 24 → kecepatan animasi jendela bawaan 24 (jendela terbuka `32 − 24` = 8 frame, bukan 16) [V exe `FUN_0057ccc0` menyalin kolom 161…166 ke variabel kecepatan;
    /// `FUN_0053f400` (jendela pesan) memakai kolom 165]; lainnya sama dengan bawaan Majikoi 1 (16).
    static func defaults(for assets: GameAssets) -> PlayerSettings {
        var s = PlayerSettings()
        if assets.isMajikoiS {
            ConfigMapS.applyExeDefaults(&s, assets: assets)
            s.options["sdef1"] = 1; s.options["sdef2"] = 1      // penanda migrasi sekali (PlayerModel.loadSettings)
        }
        return s
    }

    /// `DAT_0063297c` (kecepatan teks), `DAT_00632980` (kecepatan auto), `DAT_00632ac0` (kecepatan sprite). 0…32, bawaan 16. Rumus di `TextTiming` dan `PlayerEngine.spriteFrames`.
    public var textSpeed = 16, autoSpeed = 16, spriteSpeed = 16, transitionSpeed = 16
    /// Kecepatan animasi jendela (`DAT_00632ac4`) dan menu (`DAT_00632ac8`; bar/menu meluncur dalam (0x20 − nilai)·8/16 frame [V]), kecepatan skip (`button.dat` 133; arti tepatnya [?]),
    /// dan keburaman jendela pesan (`button.dat` 150 = `DAT_0063298c`, bawaan 0x20 = 32 = buram penuh; alfa jendela × nilai / 32 di `FUN_00468a40` [V exe]). Berkas lama menyimpan 16 (nilai awal keliru); kunci disimpan kini `windowOpacity2` supaya tidak terbawa.
    public var windowSpeed = 16, menuSpeed = 16, windowOpacity = 32
    /// Kecepatan skip (`DAT_00632984`, bawaan 8, rentang 0…8 [V `FUN_00407fd0` + deskriptor penggeser]): langkah per frame = nilai + 1 (`FUN_00427240`).
    public var skipSpeed = 8
    /// Kecepatan slideshow CG 0…32 (`DAT_00632988`, bawaan 0 = mati) [V exe].
    public var slideshowSpeed = 0
    /// Volume utama/BGM/SE/suara/sistem 0…32, bawaan 16 (`0x632960`…`0x632970`; nilai akhir 0x10 di `FUN_00407fd0`). Rumus ke keluaran audio: `AudioMix` (§24).
    public var masterVolume = 16, bgmVolume = 16, seVolume = 16, voiceVolume = 16, systemVolume = 16
    public var showToolbar = true
    /// Bar simpan di tepi kanan (`DAT_006328d8` ← `system.dat` kolom 15 = 1) [V]; opsi Config 74/75.
    public var quicksaveEnabled = true
    /// 10 jendela konfirmasi, semua menyala bawaan (`FUN_00407fd0`: 0x632918…0x63293c = 1 [V]). Urutan opsi Config 96…117 menurut baris layar: simpan, muat, quicksave, quickload, pindah, hapus,
    /// lompat ke pilihan berikut, kembali ke pilihan sebelum, kembali ke judul, keluar.
    public var confirm = [Bool](repeating: true, count: 10)
    /// Skip melewati juga teks yang belum dibaca (opsi 121 "Skip all text" vs 122 "Only skip already read text"); bawaan "hanya yang sudah dibaca" [D].
    public var skipUnread = false
    /// Bantuan tombol (78/79), pesan informasi kiri-bawah (80/81), nama BGM (82/83; bawaan mati = `system.dat` kolom 18 = 0 [K]), garis di bawah teks (125/126).
    public var tooltips = true, infoMessages = true, bgmNames = false, messageLines = true
    /// Pilihan kotak centang pesan (button.dat 127 "Instantly display already read text", 131 "Disable auto mode after choices", 134 "Disable skip after choices"); bawaan mati [D].
    public var instantReadText = false, disableAutoAfterChoice = false, disableSkipAfterChoice = false
    /// Opsi lain Config yang belum punya efek di player (layar penuh, kursor, font, warna, tombol, dll.): nilai disimpan menurut id `button.dat` (kunci teks).
    public var options: [String: Int] = [:]
    public init() {}

    public static let range = 0...32

    enum CodingKeys: String, CodingKey {
        case textSpeed, autoSpeed, spriteSpeed, transitionSpeed, windowSpeed, menuSpeed, skipSpeed, slideshowSpeed
        case windowOpacity = "windowOpacity2"
        case masterVolume, bgmVolume, seVolume, voiceVolume, systemVolume, showToolbar, quicksaveEnabled, confirm
        case skipUnread, tooltips, infoMessages, bgmNames, messageLines, instantReadText, disableAutoAfterChoice, disableSkipAfterChoice, options
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func v(_ k: CodingKeys, _ def: Int = 16) -> Int { min(32, max(0, (try? c.decodeIfPresent(Int.self, forKey: k)) ?? def)) }
        func b(_ k: CodingKeys, _ def: Bool) -> Bool { (try? c.decodeIfPresent(Bool.self, forKey: k)) ?? def }
        textSpeed = v(.textSpeed); autoSpeed = v(.autoSpeed); spriteSpeed = v(.spriteSpeed); transitionSpeed = v(.transitionSpeed)
        windowSpeed = v(.windowSpeed); menuSpeed = v(.menuSpeed); skipSpeed = min(8, v(.skipSpeed, 8)); slideshowSpeed = v(.slideshowSpeed, 0); windowOpacity = v(.windowOpacity, 32)
        masterVolume = v(.masterVolume); bgmVolume = v(.bgmVolume); seVolume = v(.seVolume); voiceVolume = v(.voiceVolume); systemVolume = v(.systemVolume)
        showToolbar = b(.showToolbar, true); quicksaveEnabled = b(.quicksaveEnabled, true)
        var cf = (try? c.decodeIfPresent([Bool].self, forKey: .confirm)) ?? []
        while cf.count < 10 { cf.append(true) }
        confirm = Array(cf.prefix(10))
        skipUnread = b(.skipUnread, false); tooltips = b(.tooltips, true); infoMessages = b(.infoMessages, true); bgmNames = b(.bgmNames, false); messageLines = b(.messageLines, true)
        instantReadText = b(.instantReadText, false); disableAutoAfterChoice = b(.disableAutoAfterChoice, false); disableSkipAfterChoice = b(.disableSkipAfterChoice, false)
        options = (try? c.decodeIfPresent([String: Int].self, forKey: .options)) ?? [:]
    }
}

extension PlayerEngine {
    /// Terapkan pengaturan ke mesin (kecepatan; volume diteruskan ke keluaran audio oleh model).
    public func apply(_ s: PlayerSettings) {
        textSpeed = s.textSpeed; autoSpeed = s.autoSpeed; spriteSpeed = s.spriteSpeed; transitionSpeed = s.transitionSpeed
        masterVolume = s.masterVolume; bgmVolume = s.bgmVolume; seVolume = s.seVolume; voiceVolume = s.voiceVolume; systemVolume = s.systemVolume
        skipUnread = s.skipUnread; instantReadText = s.instantReadText
        windowOpenFrames = max(1, 32 - s.windowSpeed); autoWaitsForVoice = !s.autoSkipsVoice; skipSpeed = s.skipSpeed; exitSkit = s.exitSkitEnabled; voiceSurvivesMessages = (s.options["160"] ?? 0) != 0; reduceBGMDuringVoice = (s.options["158"] ?? 0) != 0; reduceSEDuringVoice = (s.options["159"] ?? 0) != 0; skipReadAutomatically = (s.options["128"] ?? 0) != 0; if !skipReadAutomatically { readSkipActive = false }
        voiceMutedSlots = Set(PlayerSettings.voiceSlotCount.filter { s.options["\(PlayerSettings.voiceFirstID + $0)"] == 0 })
    }
}

extension PlayerSettings {
    /// Opsi Config 132 "Don't wait for voices": AUTO tidak menunggu suara selesai (bawaan mati) [V label dari `button.dat`; efek = K].
    /// Gaya teks pesan dari radio 137 (gradasi), 141 (tebal), 144 (tepi), 147 (bayangan); bawaan 139/141/145/148 = 2/0/1/1 [V `FUN_00407fd0`].
    public var glyphStyle: SceneRenderer.GlyphStyle {
        func idx(_ g: Int) -> Int { (options[String(g)] ?? ConfigStore.radioDefaults[g] ?? g) - g }
        return SceneRenderer.GlyphStyle(gradation: idx(137), bold: idx(141), border: idx(144), shadow: idx(147))
    }
    /// Indeks font pesan (opsi Config 135/136 = panah; 0 = font game).
    public var fontChoice: Int { max(0, options["135"] ?? 0) }
    /// Opsi 151 (`DAT_0063294c`, bawaan 1): `0x157` dengan a0 ≠ 0 memakai jendela "sederhana"; mati = semua jendela tampil normal.
    public var simpleWindowEnabled: Bool { (options["151"] ?? 1) != 0 }
    /// Opsi 118 (skit keluar, bawaan) / 119 (tanpa skit).
    public var exitSkitEnabled: Bool { (options["118"] ?? 118) != 119 }
    public var autoSkipsVoice: Bool { (options["132"] ?? 0) != 0 }
    /// Pengalih suara per karakter: `button.dat` 244…272 (29 tombol) = slot suara `Char.dat` kolom 2 (0…28) [V dari urutan nama].
    public static let voiceFirstID = 244
    public static let voiceSlotCount = 0..<29
}
