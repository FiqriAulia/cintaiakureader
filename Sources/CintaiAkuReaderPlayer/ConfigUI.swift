import Foundation
import CoreGraphics
import CoreText
import CintaiAkuReader

// Layar Konfigurasi (fase 10 langkah 2; docs/script-format.md §27). Seluruh isinya dari data game:
//  • `ConfigMenu01…04.png` (770×690/970/427/607) memuat judul, label dan garis; kontrol digambar di atasnya dari `button.dat` baris 68…272 (x, y = pusat kontrol di koordinat gambar menu) dengan gerakan
//    `Interface.spm` (tombol 78×18 ON/OFF = kolom 4/5, kotak centang 221/222, penggeser 228 dengan panjang kolom 2, pita sorot kolom 5) [V];
//  • `CConfigMenu`: x awal −48 → 0, y = 35 − gulir (`FUN_0045a600`) [V]; tab di (0, 535) `CTabBar` (config: tombol 44…48) [V];
//  • nilai awal: `FUN_00407fd0` (kecepatan/volume 16, semua konfirmasi menyala, quicksave menyala, …) [V]; yang tak ada di sana = DUGAAN.
public struct ConfigControl: Equatable {
    public enum Kind: Equatable { case check, slider(length: Double, max: Int), radio, button, keyField, sampleToggle }
    public var id: Int
    public var tab: Int
    public var x: Double, y: Double                 // pusat pada gambar menu
    public var kind: Kind
    public var on: Int, off: Int, hover: Int        // id gerakan Interface.spm (button.dat kolom 4, 5, 6)
    public var help: String
    public var group: Int                           // radio: id terkecil dalam kelompok; lainnya = id
}

public enum ConfigLayout {
    public static let tabNames = ["System", "Message", "Sound", "Key Config"]
    public static let menuImages = ["ConfigMenu01.png", "ConfigMenu02.png", "ConfigMenu03.png", "ConfigMenu04.png"]
    public static let viewportTop = 35.0, viewportBottom = 535.0

    /// Tab pemilik baris `button.dat` (sistem 68…119, pesan 120…151 + 200…243, suara 152…160 + 244…272, tombol 161…199). Id ≥ 1000 = baris khusus Majikoi S (1000 + nomor baris S).
    public static func tab(of id: Int) -> Int? {
        switch id {
        case 68...119: return 0
        case 120...151, 200...243: return 1
        case 152...160, 244...272: return 2
        case 161...199: return 3
        case 1088...1308: return ConfigMapS.tab(ofS: id - 1000)
        case 1309...1384: return 2                         // S: tombol suara per karakter (kisi 7 × 11)
        default: return nil
        }
    }

    public static func controls(_ assets: GameAssets) -> [ConfigControl] {
        var out: [ConfigControl] = []
        let rows = assets.buttonRows
        // urutan tampil = urutan baris S (Majikoi 1: id naik); S: id setara Majikoi 1 dan id khusus S digabung menurut nomor baris S
        var ids = Array(68...272).filter { $0 < rows.count }
        if assets.isMajikoiS { ids += Array(1088...1384).filter { $0 < rows.count }; ids.sort { sOrder($0) < sOrder($1) } }
        for id in ids {
            let r = rows[id]
            guard let tab = tab(of: id) else { continue }
            let kind: ConfigControl.Kind
            let key = assets.isMajikoiS ? 248 : 219, sample = assets.isMajikoiS ? 249 : 220
            let name = assets.uiMotionName(r.motion)
            if assets.isMajikoiS, (1309...1384).contains(id) {
                out.append(ConfigControl(id: id, tab: tab, x: Double(r.x), y: Double(r.y), kind: .check, on: r.motion, off: r.altMotion, hover: id + 76 < rows.count ? rows[id + 76].motion : -1, help: "", group: id)); continue
            }
            if r.motion == 228, r.c2 > 0 { kind = .slider(length: Double(r.c2), max: id == 133 ? 8 : id == 1220 ? 20 : (r.c2 < 200 ? 16 : 32)) }      // 1220 = S 220 kecepatan suara: maks 0x14 = 20 [V `FUN_0057e2f0`]      // 133 = kecepatan skip: 0…8 (`CSkipModeBar`, `DAT_00632984`, bawaan 8) [V exe]
            else if r.motion == 221 { kind = .check }
            else if (166...215).contains(r.motion) { kind = .radio }
            else if (216...218).contains(r.motion) { kind = .button }
            else if r.motion < 0, r.c5 == key { kind = .keyField }
            else if r.motion < 0, r.c5 == sample { kind = .sampleToggle }
            else if assets.isMajikoiS, r.motion >= 10000 {             // gerakan khusus S: klasifikasi menurut nama gerakan
                if name.contains("スライダー"), r.c2 > 0 { kind = .slider(length: Double(r.c2), max: r.c2 < 200 ? 16 : 32) }
                else if name.contains("チェックボタン") { kind = .check }
                else if name.contains("ON") { kind = .radio }
                else if name.contains("デフォルト") { kind = .button }
                else { continue }
            }
            else { continue }
            out.append(ConfigControl(id: id, tab: tab, x: Double(r.x), y: Double(r.y), kind: kind, on: r.motion, off: r.altMotion, hover: r.c5, help: r.help, group: id))
        }
        // kelompok radio: baris radio berurutan pada tab dan y yang sama
        var i = 0
        while i < out.count {
            guard out[i].kind == .radio else { i += 1; continue }
            var j = i + 1
            while j < out.count, out[j].kind == .radio, out[j].tab == out[i].tab, out[j].y == out[i].y { j += 1 }
            let key = out[i..<j].map(\.id).min() ?? out[i].id
            for k in i..<j { out[k].group = key }
            i = j
        }
        return out
    }

    static func sOrder(_ id: Int) -> Int {
        if id >= 1000 { return id - 1000 }
        return ConfigMapS.toG1.first(where: { $0.value == id })?.key ?? id
    }

    /// Awal tiap gambar menu pada gulungan kontinu (klip asli: Config = SATU gulungan ConfigMenu01…04 bertumpuk; tombol bawah melompat ke judul bagian) [V klip, K tanpa celah].
    public static func offsets(_ assets: GameAssets) -> [Double] {
        var out: [Double] = [], y = 0.0
        for n in menuImages { out.append(y); y += Double(assets.image(n)?.height ?? 0) }
        return out
    }
    public static func totalHeight(_ assets: GameAssets) -> Double { menuImages.reduce(0) { $0 + Double(assets.image($1)?.height ?? 0) } }
    public static func maxScroll(assets: GameAssets) -> Double { max(0, totalHeight(assets) - (viewportBottom - viewportTop)) }
    /// Tab (bagian) aktif untuk posisi gulir: bagian terakhir yang awalnya sudah mencapai tepi atas (± 60 px).
    public static func activeTab(scroll: Double, assets: GameAssets) -> Int {
        var t = 0
        for (i, o) in offsets(assets).enumerated() where o <= scroll + 60 { t = i }
        return t
    }
}

/// Nilai kontrol Config ↔ `PlayerSettings` (yang berefek) atau `options` (disimpan saja).
public enum ConfigStore {
    static let sliderPaths: [Int: WritableKeyPath<PlayerSettings, Int>] = [
        92: \.transitionSpeed, 93: \.spriteSpeed, 94: \.windowSpeed, 95: \.menuSpeed, 120: \.textSpeed, 130: \.autoSpeed, 133: \.skipSpeed, 150: \.windowOpacity,
        152: \.masterVolume, 153: \.bgmVolume, 154: \.seVolume, 155: \.voiceVolume, 156: \.systemVolume,
    ]
    /// Radio terikat: kelompok → (ambil indeks terpilih, setel indeks). Indeks 0 = pilihan pertama (kolom kiri).
    static let confirmGroups: [Int: Int] = [96: 0, 98: 1, 100: 2, 102: 3, 104: 4, 106: 5, 112: 6, 110: 7, 114: 8, 116: 9]
    static let checkPaths: [Int: WritableKeyPath<PlayerSettings, Bool>] = [127: \.instantReadText, 131: \.disableAutoAfterChoice, 134: \.disableSkipAfterChoice]
    /// Pilihan radio awal untuk kelompok yang belum terikat (id baris terpilih). Semuanya DUGAAN kecuali yang diturunkan dari kolom `system.dat` yang disebut di komentar.
    static let radioDefaults: [Int: Int] = [68: 70, 71: 71, 118: 118, 137: 139, 141: 141, 144: 145, 147: 148, 176: 176, 180: 182, 184: 184, 188: 190, 192: 194, 196: 197]

    static func key(_ id: Int) -> String { String(id) }

    /// Nilai awal penggeser warna: `FontColor.dat` (kelompok × RGB 0…16).
    static func defaultColor(id: Int, assets: GameAssets) -> Int {
        let g = id >= 1305 ? 11 : (id - 200) / 4, comp = id >= 1305 ? id - 1305 : (id - 200) % 4
        guard comp < 3, let d = assets.data("FontColor.dat"), let t = try? DatTable(data: d), g < t.rows.count else { return 16 }
        return Int(t.rows[g][1 + comp].intValue ?? 16)
    }

    static func slider(_ s: PlayerSettings, _ id: Int, assets: GameAssets) -> Int {
        if let p = sliderPaths[id] { return s[keyPath: p] }
        return s.options[key(id)] ?? defaultColor(id: id, assets: assets)
    }
    static func setSlider(_ s: inout PlayerSettings, _ id: Int, _ v: Int, max: Int) {
        let v = min(max, Swift.max(0, v))
        if let p = sliderPaths[id] { s[keyPath: p] = v } else { s.options[key(id)] = v }
    }

    /// Kotak centang yang bawaannya menyala (`DAT_0063294c` = 1 di `FUN_00407fd0`: opsi 151 jendela sederhana).
    static let checkDefaults: [Int: Int] = [151: 1]

    static func check(_ s: PlayerSettings, _ id: Int) -> Bool {
        if let p = checkPaths[id] { return s[keyPath: p] }
        if let d = checkDefaults[id] { return (s.options[key(id)] ?? d) != 0 }
        if id >= PlayerSettings.voiceFirstID, id < PlayerSettings.voiceFirstID + PlayerSettings.voiceSlotCount.count { return (s.options[key(id)] ?? 1) != 0 }
        if (1309...1384).contains(id) { return (s.options[key(id)] ?? 1) != 0 }       // S: suara tiap karakter menyala secara bawaan
        return (s.options[key(id)] ?? 0) != 0
    }
    static func setCheck(_ s: inout PlayerSettings, _ id: Int, _ on: Bool) {
        if let p = checkPaths[id] { s[keyPath: p] = on } else { s.options[key(id)] = on ? 1 : 0 }
    }

    /// Indeks terpilih (0 = pilihan pertama) untuk kelompok `group` yang anggotanya `ids` (urut id).
    static func radioIndex(_ s: PlayerSettings, group: Int, ids: [Int]) -> Int {
        switch group {
        case 74: return s.quicksaveEnabled ? 0 : 1
        case 78: return s.tooltips ? 0 : 1
        case 80: return s.infoMessages ? 0 : 1
        case 82: return s.bgmNames ? 0 : 1
        case 121: return s.skipUnread ? 0 : 1
        case 125: return s.messageLines ? 0 : 1
        default: break
        }
        if let i = confirmGroups[group] { return s.confirm[i] ? 0 : 1 }
        let sel = s.options[key(group)] ?? radioDefaults[group] ?? ids.first ?? group
        return ids.firstIndex(of: sel) ?? 0
    }
    static func selectRadio(_ s: inout PlayerSettings, group: Int, ids: [Int], index: Int) {
        switch group {
        case 74: s.quicksaveEnabled = index == 0
        case 78: s.tooltips = index == 0
        case 80: s.infoMessages = index == 0
        case 82: s.bgmNames = index == 0
        case 121: s.skipUnread = index == 0
        case 125: s.messageLines = index == 0
        default:
            if let i = confirmGroups[group] { s.confirm[i] = index == 0 } else if index < ids.count { s.options[key(group)] = ids[index] }
        }
    }

    /// Kembalikan semua pengaturan Config ke nilai awal (bar kontrol tetap).
    static func reset(_ s: inout PlayerSettings) {
        let keep = s.showToolbar
        s = PlayerSettings(); s.showToolbar = keep
    }
}

/// Keadaan layar Config.
public struct ConfigScreenState: Equatable {
    public var tab = 0
    public var scroll = 0.0
    public var hover: Int?               // id kontrol
    public var drag: Int?                // id penggeser yang sedang diseret
    public var capturingKey: Int?        // id kolom tombol yang menunggu penekanan tombol baru
    public var pointer: CGPoint?
    public init(tab: Int = 0) { self.tab = tab }
}

public enum ConfigAction: Equatable { case close, requestReset }

enum ConfigUI {
    static let keyNames: [Int: String] = [161: "Z", 162: "X", 163: "C", 165: "Button 1", 166: "Button 2", 167: "Button 3", 169: "F1", 170: "F2", 171: "F3", 172: "F4", 173: "F5", 174: "F6", 175: "F7", 1225: "V", 1229: "Button 4"]
    static func screenY(_ y: Double, scroll: Double) -> Double { ConfigLayout.viewportTop - scroll + y }

    static func radioIDs(_ c: ConfigControl, in controls: [ConfigControl]) -> [Int] { controls.filter { $0.kind == .radio && $0.group == c.group && $0.tab == c.tab }.map(\.id) }

    // MARK: gambar

    static func draw(_ s: ConfigScreenState, settings: PlayerSettings, controls: [ConfigControl], scene: CGImage?, assets: GameAssets, in g: CGContext) {
        GameUI.dimBackground(scene, assets: assets, in: g)
        let top = ConfigLayout.viewportTop, bottom = ConfigLayout.viewportBottom
        g.saveGState()
        g.clip(to: CGRect(x: 0, y: GameUI.H - bottom, width: 800, height: bottom - top))
        let offs = ConfigLayout.offsets(assets)
        for (n, name) in ConfigLayout.menuImages.enumerated() {
            guard let img = assets.image(name) else { continue }
            let y0 = top - s.scroll + offs[n]
            if y0 > bottom || y0 + Double(img.height) < top { continue }
            GameUI.draw(img, in: CGRect(x: 0, y: y0, width: Double(img.width), height: Double(img.height)), ctx: g)
        }
        for c in controls { drawControl(c, hovered: s.hover == c.id, capturing: s.capturingKey == c.id, settings: settings, controls: controls, scroll: s.scroll - offs[c.tab], assets: assets, in: g) }
        g.restoreGState()
        // judul, bar kanan (gulir), bar tab
        GameUI.draw(motion: 74, at: .zero, in: g, assets: assets)
        GameUI.draw(motion: 33, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[1].motion, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[2].motion, at: CGPoint(x: 770, y: 535), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[26].altMotion, at: CGPoint(x: 770, y: 570), in: g, assets: assets)
        let maxS = ConfigLayout.maxScroll(assets: assets)
        if maxS > 0 { GameUI.scrollThumb(pos: s.scroll / maxS, size: (ConfigLayout.viewportBottom - ConfigLayout.viewportTop) / ConfigLayout.totalHeight(assets), in: g, assets: assets) }
        GameUI.draw(motion: 38, at: CGPoint(x: 0, y: SaveUI.tabY), in: g, assets: assets)
        for (n, id) in (44...47).enumerated() {
            let r = assets.buttonRows[id]
            GameUI.draw(motion: r.motion, at: CGPoint(x: r.x.d, y: SaveUI.tabY + r.y.d), in: g, assets: assets, alpha: n == s.tab ? 1 : 0.78)
        }
        let d = assets.buttonRows[48]
        GameUI.draw(motion: d.motion, at: CGPoint(x: d.x.d, y: SaveUI.tabY + d.y.d), in: g, assets: assets)
        // bantuan tombol
        if settings.tooltips, let h = s.hover, let c = controls.first(where: { $0.id == h }), !c.help.isEmpty, let p = s.pointer { drawHelp(c.help, near: p, in: g, assets: assets) }
    }

    static func drawControl(_ c: ConfigControl, hovered: Bool, capturing: Bool = false, settings: PlayerSettings, controls: [ConfigControl], scroll: Double, assets: GameAssets, in g: CGContext) {
        let p = CGPoint(x: c.x, y: screenY(c.y, scroll: scroll))
        guard p.y > ConfigLayout.viewportTop - 40, p.y < ConfigLayout.viewportBottom + 40 else { return }
        switch c.kind {
        case .check:
            if hovered, c.hover >= 0 { GameUI.draw(motion: c.hover, at: p, in: g, assets: assets) }
            GameUI.draw(motion: ConfigStore.check(settings, c.id) ? c.on : c.off, at: p, in: g, assets: assets)
        case .radio:
            let ids = radioIDs(c, in: controls)
            let sel = ConfigStore.radioIndex(settings, group: c.group, ids: ids)
            GameUI.draw(motion: ids.firstIndex(of: c.id) == sel ? c.on : c.off, at: p, in: g, assets: assets)
        case .slider(let len, let mx):
            let v = ConfigStore.slider(settings, c.id, assets: assets)
            GameUI.draw(motion: c.on, at: CGPoint(x: c.x + len * Double(v) / Double(mx), y: p.y), in: g, assets: assets)
        case .button:
            GameUI.draw(motion: c.on, at: p, in: g, assets: assets, alpha: hovered ? 1 : 0.9)
            if c.id == 135 || c.id == 136 { if c.id == 135 { GameUI.text(assets.fontChoices[min(max(0, settings.options["135"] ?? 0), assets.fontChoices.count - 1)], x: 470, top: p.y - 11, size: 18, align: .center, in: g, assets: assets) } }
        case .keyField:
            if hovered, c.hover >= 0 { GameUI.draw(motion: c.hover, at: p, in: g, assets: assets, alpha: 0.35) }
            GameUI.text(capturing ? "Press a key…" : (InputMap.isRebindable(c.id) ? InputMap.name(code: InputMap.keyCode(settings, id: c.id)) : (assets.isMajikoiS ? (keyNames[c.id] ?? "").replacingOccurrences(of: "Button ", with: "BUTTON") : (keyNames[c.id] ?? ""))), x: c.x, top: p.y - 11, size: 18, align: .center, in: g, assets: assets)
        case .sampleToggle:
            if hovered, c.hover >= 0 { GameUI.draw(motion: c.hover, at: p, in: g, assets: assets, alpha: 0.4) }
            if (settings.options["129"] ?? 0) != 0, !assets.sampleMessages.isEmpty { GameUI.text(assets.sampleMessages[(settings.options["129n"] ?? 0) % assets.sampleMessages.count], x: 385, top: p.y - 12, size: 22, align: .center, in: g, assets: assets) }
        }
        // nama kelompok warna di pil kiri (tiap empat baris: R, G, B, kembalikan)
        if c.tab == 1, (c.id >= 200 && c.id <= 243 && (c.id - 200) % 4 == 0) || c.id == 1305 {
            // nama kelompok digambar dengan warna teks kelompok itu (gradien isi + tepi gelap, ikut berubah saat penggeser R/G/B digeser) [V klip asli: Yamato biru pucat, Kazuko salmon, Yukie hijau, Shouichi oranye …]
            let grp = c.id == 1305 ? 11 : (c.id - 200) / 4
            let tint = nameTint(group: grp, settings: settings, assets: assets)
            GameUI.text(assets.fontColorName(grp), x: 92, top: p.y - 11, size: 16, align: .center, in: g, assets: assets, gradient: tint?.0, outline: tint?.1)
        }
    }

    /// Warna isi (atas, bawah) dan tepi nama kelompok warna di Config = warna teks kelompok itu menurut penggeser saat ini; nil (putih/"Other") = gaya krem bawaan.
    static func nameTint(group: Int, settings: PlayerSettings, assets: GameAssets) -> ((CGColor, CGColor), CGColor)? {
        var o = SceneRenderer.Options()
        o.fontColors[group] = (0..<3).map { ConfigStore.slider(settings, group >= 11 ? 1305 + $0 : 200 + 4 * group + $0, assets: assets) }
        return SceneRenderer.messageTint(group: group, options: o, assets: assets)
    }

    static func drawHelp(_ text: String, near p: CGPoint, in g: CGContext, assets: GameAssets) {
        let lines = GameUI.wrap(text, size: 15, width: 330, assets: assets)
        let w = (lines.map { GameUI.measure($0, size: 15, assets: assets) }.max() ?? 0) + 30, h = Double(lines.count) * 19 + 24
        var x = p.x + 14, y = p.y + 22
        if x + w > 796 { x = 796 - w }
        if y + h > 596 { y = p.y - h - 6 }
        GameUI.helpChip(CGRect(x: x, y: y, width: w, height: h), in: g, assets: assets)
        for (i, l) in lines.enumerated() { GameUI.text(l, x: x + 14, top: y + 10 + Double(i) * 19, size: 15, in: g, assets: assets, gradient: GameUI.helpText) }
    }

    // MARK: widget

    static func chromeWidgets(assets: GameAssets) -> [UIWidget] {
        var w: [UIWidget] = [UIWidget(id: .scrollUp, rect: CGRect(x: 770, y: 0, width: 30, height: 35), help: "Scroll up"),
                             UIWidget(id: .scrollDown, rect: CGRect(x: 770, y: 535, width: 30, height: 35), help: "Scroll down")]
        for (n, id) in (44...47).enumerated() {
            let r = assets.buttonRows[id]
            if let b = GameUI.bounds(motion: r.motion, at: CGPoint(x: r.x.d, y: SaveUI.tabY + r.y.d), assets: assets) { w.append(UIWidget(id: .configTab(n), rect: b, help: r.help)) }
        }
        let d = assets.buttonRows[48]
        if let b = GameUI.bounds(motion: d.motion, at: CGPoint(x: d.x.d, y: SaveUI.tabY + d.y.d), assets: assets) { w.append(UIWidget(id: .configDefault, rect: b, help: d.help)) }
        return w
    }

    /// Kotak klik kontrol pada layar (terpotong ke area gulir).
    static func controlWidgets(_ s: ConfigScreenState, controls: [ConfigControl], assets: GameAssets) -> [UIWidget] {
        let view = CGRect(x: 0, y: ConfigLayout.viewportTop, width: 770, height: ConfigLayout.viewportBottom - ConfigLayout.viewportTop)
        var out: [UIWidget] = []
        let offs = ConfigLayout.offsets(assets)
        for c in controls {
            let p = CGPoint(x: c.x, y: screenY(c.y, scroll: s.scroll - offs[c.tab]))
            var rect: CGRect?
            switch c.kind {
            case .slider(let len, _): rect = CGRect(x: c.x - 9, y: p.y - 9, width: len + 18, height: 18)
            case .check:
                // seluruh baris (pita sorot kolom 5) bila ada, selain itu kotak centang
                rect = c.hover >= 0 ? GameUI.bounds(motion: c.hover, at: p, assets: assets) : GameUI.bounds(motion: c.on, at: p, assets: assets)
            case .keyField: rect = GameUI.bounds(motion: c.hover, at: p, assets: assets)
            case .sampleToggle: rect = GameUI.bounds(motion: c.hover, at: p, assets: assets) ?? CGRect(x: 30, y: p.y - 17, width: 710, height: 35)
            default: rect = GameUI.bounds(motion: c.on, at: p, assets: assets)
            }
            guard let r = rect?.intersection(view), !r.isNull, r.width > 0, r.height > 0 else { continue }
            let id: UIWidgetID = { if case .slider = c.kind { return .slider(c.id) } else { return .option(c.id) } }()
            out.append(UIWidget(id: id, rect: r, help: c.help))
        }
        return out
    }

    static func widgets(_ s: ConfigScreenState, controls: [ConfigControl], assets: GameAssets) -> [UIWidget] {
        controlWidgets(s, controls: controls, assets: assets) + chromeWidgets(assets: assets)     // chrome terakhir → diprioritaskan oleh `hit`
    }
}

extension ConfigScreenState {
    public mutating func clampScroll(assets: GameAssets) {
        scroll = min(max(0, scroll), ConfigLayout.maxScroll(assets: assets))
        tab = ConfigLayout.activeTab(scroll: scroll, assets: assets)
    }

    public mutating func pointerMoved(_ p: CGPoint, settings: inout PlayerSettings, controls: [ConfigControl], assets: GameAssets) {
        pointer = p
        if let d = drag, let c = controls.first(where: { $0.id == d }) { applySlider(c, at: p, settings: &settings, assets: assets); hover = d; return }
        switch GameUI.hit(ConfigUI.widgets(self, controls: controls, assets: assets), at: p)?.id {
        case .option(let id)?, .slider(let id)?: hover = id
        default: hover = nil
        }
    }

    mutating func applySlider(_ c: ConfigControl, at p: CGPoint, settings: inout PlayerSettings, assets: GameAssets) {
        guard case .slider(let len, let mx) = c.kind else { return }
        let f = min(1, max(0, (p.x - c.x) / len))
        ConfigStore.setSlider(&settings, c.id, Int((f * Double(mx)).rounded()), max: mx)
    }

    public mutating func pointerDown(_ p: CGPoint, button: PointerButton, settings: inout PlayerSettings, controls: [ConfigControl], assets: GameAssets) -> ConfigAction? {
        if button == .right { return .close }
        guard button == .left else { return nil }
        switch GameUI.hit(ConfigUI.widgets(self, controls: controls, assets: assets), at: p)?.id {
        case .scrollUp?: scroll -= 100; clampScroll(assets: assets)
        case .scrollDown?: scroll += 100; clampScroll(assets: assets)
        case .configTab(let n)?: scroll = ConfigLayout.offsets(assets)[n]; clampScroll(assets: assets); tab = n; hover = nil       // lompat ke judul bagian (tab aktif = yang dipilih)
        case .configDefault?: return .requestReset
        case .slider(let id)?:
            if let c = controls.first(where: { $0.id == id }) { drag = id; applySlider(c, at: p, settings: &settings, assets: assets) }
        case .option(let id)?:
            guard let c = controls.first(where: { $0.id == id }) else { break }
            switch c.kind {
            case .check: ConfigStore.setCheck(&settings, id, !ConfigStore.check(settings, id))
            case .radio:
                let ids = ConfigUI.radioIDs(c, in: controls)
                if let i = ids.firstIndex(of: id) { ConfigStore.selectRadio(&settings, group: c.group, ids: ids, index: i) }
            case .keyField where InputMap.isRebindable(id): capturingKey = id
            case .sampleToggle: settings.options["129"] = (settings.options["129"] ?? 0) == 0 ? 1 : 0; if settings.options["129"] == 1 { settings.options["129n"] = (settings.options["129n"] ?? -1) + 1 }       // S: tiap ditampilkan ganti ke pesan contoh berikut
            case .button where c.id == 135 || c.id == 136:
                // panah font: 135 = sebelumnya, 136 = berikutnya (melingkar pada `GameAssets.fontChoices`)
                let n = max(1, assets.fontChoices.count), cur = min(max(0, settings.options["135"] ?? 0), n - 1)
                settings.options["135"] = (cur + (c.id == 136 ? 1 : n - 1)) % n
            case .button where c.id == 1130:
                // "Return the menu background to default": tiga penggeser RGB di kirinya → nilai awal `system.dat` kolom 158…160 [D: hanya RGB, bukan alfa]
                for k in 0..<3 { settings.options[ConfigStore.key(1127 + k)] = assets.sysInt(158 + k) }
            case .button where c.id == 1308:
                for k in 0..<3 { settings.options.removeValue(forKey: ConfigStore.key(1305 + k)) }
            case .button where c.id >= 203 && c.id <= 243 && (c.id - 203) % 4 == 0:
                // "Return … text to its default color": tiga penggeser di kiri baris ini → nilai FontColor.dat
                for k in 0..<3 { settings.options.removeValue(forKey: ConfigStore.key(c.id - 3 + k)) }
            default: break                 // font sebelum/berikut, tombol tetapan: belum berfungsi
            }
        default: break
        }
        return nil
    }

    public mutating func pointerUp() { drag = nil }
    public mutating func scroll(_ dy: Double, assets: GameAssets) { scroll += dy > 0 ? 40 : -40; clampScroll(assets: assets) }
}
