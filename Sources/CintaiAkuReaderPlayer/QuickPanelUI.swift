import Foundation
import CoreGraphics

/// Panel pengaturan cepat Majikoi S (`CQuickConfigPanel`, `FUN_00568160`): `QuickConfig.png` 220 × 280 di tepi kiri-bawah (x = −220 → 0 saat muncul, y = 600 − 280 = 320), berisi
/// mode layar (3 tombol), mode skip (2), empat penggeser (kecepatan pesan, transparansi jendela, kecepatan suara, volume utama) dan kotak "Disable Quick Options Bar".
/// Letak tiap kontrol = baris `button.dat` S 46…55 relatif ke pojok kiri-atas panel (pusat gambar; sumbu y ke bawah) [V data + rekaman 97–110 dtk: tombol di y 358/398, penggeser 438…558].
/// Muncul bila pointer ada di persegi panel (rekaman: panel menggeser masuk ±3 bingkai pada 15 fps begitu pointer masuk, keluar begitu pointer pergi) [D: sensor = persegi akhir panel,
/// sama seperti bar lain: `FUN_00568160` mengisi `+0x113…0x116` = (0, 600 − tinggi, lebar, 600)].
enum QuickPanelUI {
    static let size = CGSize(width: 220, height: 280)
    static let originY = 600.0 - 280.0
    /// Gerakan `Interface.spm` S 275 "クイック設定パネル" (dinormalkan ke penomoran aplikasi: S tanpa padanan Majikoi 1 → 10000 + nomor).
    static let panelMotion = 10275

    enum Item: Hashable { case screen(Int), skip(Int), slider(Int), disable }

    /// Penggeser panel: (baris S, id Config aplikasi, nilai maksimum) — sama dengan penggeser Config yang setara (S 167 kecepatan pesan, 204 transparansi jendela, 220 kecepatan suara [maks 0x14 = 20, `FUN_0057e2f0`], 211 volume utama).
    static let sliders: [(row: Int, id: Int, max: Int)] = [(51, 120, 32), (52, 150, 32), (53, 1220, 20), (54, 152, 32)]
    /// Tombol layar: S 46…48 = Config S 88…90 (id aplikasi 68…70); mode skip: S 49/50 = Config S 168/169 (id aplikasi 121/122).
    static let screenGroup = [68, 69, 70], skipGroup = [121, 122]
    /// Opsi "Enable/Disable quick config functionality" (Config S 95/96 → id aplikasi 1095/1096): panel hanya ada bila 1095 terpilih (bawaan, `system.dat` kolom 140 = 1).
    static func enabled(_ s: PlayerSettings) -> Bool { (s.options["1095"] ?? 1095) != 1096 }
    static func disable(_ s: inout PlayerSettings) { s.options["1095"] = 1096 }

    static func rect(slide: Double) -> CGRect { CGRect(x: -size.width * (1 - slide), y: originY, width: size.width, height: size.height) }
    /// Sensor tempat pointer membuka panel (persegi akhir).
    static let sensor = CGRect(x: 0, y: originY, width: size.width, height: size.height)

    static func origin(slide: Double) -> CGPoint { CGPoint(x: -size.width * (1 - slide), y: originY) }

    /// Kotak klik tiap kontrol pada kanvas (sumbu y ke bawah).
    static func widgets(slide: Double, assets: GameAssets) -> [(item: Item, rect: CGRect)] {
        let raw = assets.sButtonRaw, o = origin(slide: slide)
        guard raw.count > 55 else { return [] }
        var out: [(Item, CGRect)] = []
        for (i, id) in (46...50).enumerated() {
            let r = raw[id], p = CGPoint(x: o.x + r.x.d, y: o.y + r.y.d)
            if let b = GameUI.bounds(motion: r.motion, at: p, assets: assets) { out.append((i < 3 ? .screen(i) : .skip(i - 3), b)) }
        }
        for s in sliders {
            let r = raw[s.row]
            out.append((.slider(s.row), CGRect(x: o.x + r.x.d - 14, y: o.y + r.y.d - 12, width: Double(r.c2) + 28, height: 24)))
        }
        let c = raw[55]
        if let b = GameUI.bounds(motion: c.motion, at: CGPoint(x: o.x + c.x.d, y: o.y + c.y.d), assets: assets) { out.append((.disable, b.insetBy(dx: -4, dy: -4))) }
        return out
    }

    static func hit(_ p: CGPoint, slide: Double, assets: GameAssets) -> Item? { widgets(slide: slide, assets: assets).last { $0.rect.contains(p) }?.item }

    static func value(row: Int, at x: Double, slide: Double, assets: GameAssets) -> (id: Int, value: Int, max: Int)? {
        guard let s = sliders.first(where: { $0.row == row }), assets.sButtonRaw.count > row else { return nil }
        let r = assets.sButtonRaw[row], left = origin(slide: slide).x + r.x.d
        let f = min(1, max(0, (x - left) / Double(max(1, r.c2))))
        return (s.id, Int((f * Double(s.max)).rounded()), s.max)
    }

    static func help(_ item: Item, assets: GameAssets) -> String {
        let raw = assets.sButtonRaw
        guard raw.count > 55 else { return "" }
        switch item {
        case .screen(let i): return raw[46 + i].help
        case .skip(let i): return raw[49 + i].help
        case .slider(let row): return raw[row].help
        case .disable: return "Turn off the quick config panel (can be turned on again in Config)"
        }
    }

    static func draw(slide: Double, settings: PlayerSettings, hover: Item?, in g: CGContext, assets: GameAssets) {
        let raw = assets.sButtonRaw
        guard slide > 0, raw.count > 55 else { return }
        let o = origin(slide: slide)
        GameUI.draw(motion: panelMotion, at: o, in: g, assets: assets)
        let screenSel = ConfigStore.radioIndex(settings, group: screenGroup[0], ids: screenGroup)
        let skipSel = ConfigStore.radioIndex(settings, group: skipGroup[0], ids: skipGroup)
        for (i, id) in (46...50).enumerated() {
            let r = raw[id], p = CGPoint(x: o.x + r.x.d, y: o.y + r.y.d)
            let on = i < 3 ? i == screenSel : i - 3 == skipSel
            GameUI.draw(motion: on ? r.motion : r.altMotion, at: p, in: g, assets: assets)
        }
        for s in sliders {
            let r = raw[s.row]
            let v = ConfigStore.slider(settings, s.id, assets: assets)
            GameUI.draw(motion: r.motion, at: CGPoint(x: o.x + r.x.d + Double(r.c2) * Double(v) / Double(s.max), y: o.y + r.y.d), in: g, assets: assets)
        }
        let c = raw[55], cp = CGPoint(x: o.x + c.x.d, y: o.y + c.y.d)
        if hover == .disable, c.c5 >= 0 { GameUI.draw(motion: c.c5, at: cp, in: g, assets: assets, alpha: 0.5) }
        GameUI.draw(motion: c.altMotion, at: cp, in: g, assets: assets)           // panel hanya terlihat saat aktif → kotak "Disable" selalu kosong
    }
}
