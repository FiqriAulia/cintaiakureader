import Foundation

/// Id baris `button.dat` Config Majikoi S → id baris Majikoi 1 yang setara secara fungsi (sehingga `ConfigStore`, `InputMap`, `PlayerSettings` dan opsi `options["68"]` dll. tetap berlaku).
/// Dibuat dengan membandingkan urutan baris, teks bantuan, dan label di `ConfigMenu01…04.png` (docs/script-format.md "Majikoi S: Config"); kelompok yang tak ada di Majikoi 1 diberi id `1000 + id S`.
enum ConfigMapS {
    static let toG1: [Int: Int] = {
        var m: [Int: Int] = [:]
        func add(_ s: Int, _ g: Int) { m[s] = g }
        // jendela konfirmasi: tombol ya/tidak/centang (S 85…87 → 65…67)
        [85: 65, 86: 66, 87: 67].forEach { add($0.key, $0.value) }
        // Sistem
        [88: 68, 89: 69, 90: 70, 118: 71, 119: 72, 122: 73, 93: 74, 94: 75, 99: 78, 100: 79, 101: 80, 102: 81, 107: 82, 108: 83].forEach { add($0.key, $0.value) }
        [133: 92, 134: 93, 135: 94, 136: 95].forEach { add($0.key, $0.value) }
        // konfirmasi: S 137/139/141/143/145/147 → 96…106, 151/153 → 110/112, 157/159 → 114/116 (pasangan "ya", "tidak")
        for (s, g) in [(137, 96), (139, 98), (141, 100), (143, 102), (145, 104), (147, 106), (151, 110), (153, 112), (157, 114), (159, 116)] { add(s, g); add(s + 1, g + 1) }
        // Pesan
        [167: 120, 168: 121, 169: 122, 172: 125, 173: 126, 175: 127, 176: 128, 178: 129, 179: 130, 180: 131, 181: 132, 183: 133, 184: 134, 189: 135, 190: 136].forEach { add($0.key, $0.value) }
        [191: 137, 194: 138, 193: 139, 192: 140, 195: 141, 196: 142, 197: 143, 198: 144, 199: 145, 200: 146, 201: 147, 202: 148, 203: 149, 204: 150, 209: 151].forEach { add($0.key, $0.value) }
        // Suara
        [211: 152, 212: 153, 213: 154, 214: 155, 216: 156, 218: 158, 219: 159, 221: 160].forEach { add($0.key, $0.value) }
        // Tombol: A–C keyboard 222–224 → 161–163, A–C gamepad 226–228 → 165–167, pintasan 230–236 → 169–175, fungsi klik 237–260 → 176–199
        for k in 0..<3 { add(222 + k, 161 + k); add(226 + k, 165 + k) }
        for k in 0..<7 { add(230 + k, 169 + k) }
        for k in 0..<24 { add(237 + k, 176 + k) }
        // warna teks: 11 kelompok pertama (R, G, B, kembalikan) → 200…243
        for k in 0..<44 { add(261 + k, 200 + k) }
        return m
    }()

    /// Tab Config pemilik baris S (0 sistem, 1 pesan, 2 suara, 3 tombol); nil = bukan kontrol Config.
    static func tab(ofS id: Int) -> Int? {
        switch id {
        case 88...166: return 0
        case 167...210, 261...308: return 1
        case 211...221: return 2
        case 222...260: return 3
        default: return nil
        }
    }

    // MARK: nilai awal dari exe

    /// Id `button.dat` S → id aplikasi (id Majikoi 1 yang setara, atau `1000 + id S`).
    static func appID(_ s: Int) -> Int { toG1[s] ?? 1000 + s }

    /// Kontrol radio: `first` = id S tombol pertama, `values[i]` = nilai variabel exe bila tombol ke-i terpilih, `col` = kolom `system.dat` nilai awalnya.
    /// Asal [V exe]: `FUN_0057e2f0` membuat deskriptor kontrol Config berurutan menurut id `button.dat` (satu deskriptor per tombol: variabel `0x82a0d0 + 4n` + nilai tombol; tombol
    /// tanpa variabel — reset 130, contoh pesan 178, nama font/panah 188–190 — tidak punya deskriptor); `FUN_0057ccc0` mengisi variabel itu dari `system.dat` (kolom 137…198 → `0x82a0d0…0x82a1c4`
    /// lurus; kolom 199 = nama font (string 0x1c) lalu kolom 200…219 → `0x82a1e8…0x82a234`; kolom 236…241 → `0x82a25c…0x82a270`).
    static let exeRadios: [(first: Int, values: [Int], col: Int)] = {
        var r: [(Int, [Int], Int)] = [(88, [0, 1, 2], 137)]
        for k in 0..<10 { r.append((91 + 2 * k, [1, 0], 138 + k)) }                      // 91…110: pasangan ya/tidak (kolom 138…147)
        r += [(118, [0, 1, 2, 3, 4], 155), (123, [1, 2, 4], 156)]                         // kursor A/B/C/D/sistem; kecepatan roda
        for k in 0..<15 { r.append((137 + 2 * k, [1, 0], 167 + k)) }                      // 137…166: konfirmasi + simpan otomatis (kolom 167…181)
        r += [(168, [0, 1], 183), (170, [1, 0], 184), (172, [1, 0], 185), (186, [1, 0], 198)]
        r += [(191, [0, 3, 2, 1], 200), (195, [0, 1, 2], 201), (198, [0, 1, 2], 202), (201, [0, 1, 2], 203), (205, [1, 0], 205), (207, [1, 0], 206)]
        for k in 0..<6 { r.append((237 + 4 * k, [1, 2, 4, 8], 236 + k)) }                // fungsi klik/tombol: bit 1 tutup, 2 auto, 4 skip baca, 8 skip semua
        return r
    }()

    /// Penggeser dan kotak centang: (id S, kolom `system.dat`). Sumber sama seperti `exeRadios`.
    static let exeScalars: [(id: Int, col: Int)] = {
        var r: [(Int, Int)] = []
        for k in 0..<7 { r.append((111 + k, 148 + k)) }                                    // centang 111…117
        r.append((126, 157))
        for k in 0..<3 { r.append((127 + k, 158 + k)) }                                    // warna latar menu R/G/B
        for k in 0..<6 { r.append((131 + k, 161 + k)) }                                    // transparansi menu, interlace, 4 kecepatan animasi
        r.append((167, 182))
        for k in 0..<4 { r.append((174 + k, 186 + k)) }
        r.append((179, 191))
        for k in 0..<3 { r.append((180 + k, 192 + k)) }
        r += [(183, 195), (184, 196), (185, 197), (204, 204), (209, 207), (210, 208)]
        for k in 0..<7 { r.append((211 + k, 209 + k)) }                                    // volume: utama, musik, SFX, suara, suara berulang, sistem, suara sistem
        r += [(218, 216), (219, 217), (220, 218), (221, 219)]
        return r
    }()

    /// Terapkan semua nilai awal Config S dari `system.dat` ke `s`.
    static func applyExeDefaults(_ s: inout PlayerSettings, assets: GameAssets) {
        for (first, values, col) in exeRadios {
            let want = assets.sysInt(col)
            guard let idx = values.firstIndex(of: want) else { continue }
            let ids = (0..<values.count).map { appID(first + $0) }
            ConfigStore.selectRadio(&s, group: ids.min() ?? ids[0], ids: ids, index: idx)
        }
        for (id, col) in exeScalars {
            let app = appID(id), v = assets.sysInt(col)
            if let p = ConfigStore.sliderPaths[app] { s[keyPath: p] = min(32, max(0, v)) }
            else if let p = ConfigStore.checkPaths[app] { s[keyPath: p] = v != 0 }
            else { s.options[String(app)] = v }
        }
    }
}
