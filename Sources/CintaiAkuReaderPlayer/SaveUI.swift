import Foundation
import CoreGraphics
import CintaiAkuReader

// Muat/Simpan (fase 10 langkah 2). Dasar dari exe (docs/script-format.md §26):
//  • `CSaveBar` (30×600, tepi kanan) memuat tombol 14 (gulir atas, y 0), 25 (gulir bawah, y 535), 26 (kunci, y 570) dan 10 objek `CSaveMenu` di y = 35 + 50·i
//    (`button.dat` 15…24) — tiap baris adalah gambar 770×50 (`SaveMenu.png`) berposisi x = x bar, sehingga hanya 30 px kiri-nya (kotak bernomor) tampak di bar [V].
//  • Saat disorot baris meluncur ke kiri dan menampilkan teksnya (kata "NO DATA", judul, tanggal `%d/%02d/%02d %02d:%02d:%02d`) [V dari `FUN_00460830`/`FUN_004611a0`];
//    jumlah luncur dan letak teks = DUGAAN. Gelembung info (`CSaveInfo`, bingkai HelpChip 9-irisan, thumbnail 133×100 di kiri, teks mulai x = 145 = `system.dat` kolom 41 [V]).
//  • Teks petunjuk bar: "LMB to save / RMB to load / Mouse wheel to lock" [V string]: klik kiri = simpan, klik kanan = muat, roda = kunci slot [K]; baris terkunci memakai
//    gerakan 43 ("マーキング時", merah muda) [K].
//  • Menu penuh (mode 0x40/0x100): bar tab di (0, 535) (`CTabBar`: x = −30 + geser → 0, y = 600 − 30 − 35 = 535 [V]), `CTitleBar` 280×35 di sudut kiri-atas,
//    baris di x = 0 (770 lebar; bar kanan 30 px melengkapi 800) [K dari angka].
public enum SaveMenuMode: Equatable { case save, load }

public enum SaveAction: Equatable {
    case save(Int), load(Int), delete(Int), move(from: Int, to: Int), rename(Int), toggleLock(Int), close
    case notice(String)
    /// Tombol "Default" layar Config (konfirmasi jenis 11 = jendela "Okay?").
    case resetConfig
    /// Bar sistem: kembali ke judul (konfirmasi jenis 9) dan keluar game (jenis 10).
    case returnToTitle, quitGame
    /// Bar kontrol: kembali ke pilihan sebelumnya (konfirmasi jenis 8) / skip ke pilihan berikutnya (jenis 7).
    case previousChoice, nextChoice
}

/// Jendela daftar slot (10 baris terlihat dari 100 slot biasa atau 10 slot otomatis).
public struct SaveListState: Equatable {
    public var first = 1                 // slot biasa pertama yang terlihat, 1…91
    public var autoView = false
    public var hover: Int?               // baris 0…9
    public var expand = [Double](repeating: 0, count: 10)
    public init() {}
    public func slot(row: Int) -> Int { autoView ? SaveStore.normalCount + 1 + row : first + row }
    public mutating func scroll(by d: Int) { if !autoView { first = min(max(1, first + d), SaveStore.normalCount - 9) } }
    public mutating func jump(tab: Int) {
        switch tab {
        case 0...3: autoView = false; first = min([1, 25, 50, 75][tab], SaveStore.normalCount - 9)
        default: autoView = true
        }
    }
    /// Satu langkah animasi luncur (8 frame penuh; `FUN_00482450`: (0x20 − kecepatan_jendela)·8/16 = 8 frame pada kecepatan 16 [V]).
    public mutating func step(frames: Int, speedFrames: Int = 8) {
        let s = 1.0 / Double(max(1, speedFrames)) * Double(frames)
        for i in 0..<10 {
            let target: Double = hover == i ? 1 : 0
            if expand[i] < target { expand[i] = min(target, expand[i] + s) } else if expand[i] > target { expand[i] = max(target, expand[i] - s) }
        }
    }
}

/// Bar kanan (kotak simpan cepat).
public struct SaveBarState: Equatable {
    public var list = SaveListState()
    public var locked = false
    public var slide = 0.0               // 0 = tersembunyi (x = 800), 1 = terbuka (x = 770)
    public var pointerInside = false
    public static let width = 30.0
    public init() {}
    public var x: Double { SceneRenderer.width.d - SaveBarState.width * slide }
    public var isVisible: Bool { slide > 0 }
    public mutating func step(frames: Int, open: Bool, speedFrames: Int = 8) {
        let s = Double(frames) / Double(max(1, speedFrames))
        slide = open ? min(1, slide + s) : max(0, slide - s)
        list.step(frames: frames, speedFrames: speedFrames)
        if slide == 0 { list.hover = nil }
    }
}

public struct SaveMenuState: Equatable {
    public enum Op: Equatable { case none, move(source: Int?), delete, rename }
    public var mode: SaveMenuMode
    public var list = SaveListState()
    public var op: Op = .none
    public init(mode: SaveMenuMode) { self.mode = mode }
}

extension Int { var d: Double { Double(self) } }

enum SaveUI {
    static let rowW = 770.0, rowH = 50.0, firstRowY = 35.0, tabY = 535.0, boxW = 30.0, stripW = 30.0

    static func rowY(_ i: Int) -> Double { firstRowY + rowH * i.d }
    /// x kiri baris i pada bar: x bar, meluncur ke 0 saat disorot.
    static func barRowX(_ bar: SaveBarState, _ i: Int) -> Double { bar.x }

    // MARK: gambar

    static func drawNumber(_ n: Int, auto: Bool, x: Double, y: Double, in g: CGContext, assets: GameAssets) {
        let base = auto ? 54 : 44
        func digit(_ d: Int, _ cx: Double, _ cy: Double) { GameUI.draw(motion: base + d, at: CGPoint(x: cx, y: cy), in: g, assets: assets) }
        if auto {
            GameUI.draw(motion: 64, at: CGPoint(x: x + 15, y: y + 15), in: g, assets: assets)
            let k = n - SaveStore.normalCount
            if k >= 10 { digit(k / 10 % 10, x + 10, y + 33); digit(k % 10, x + 19, y + 33) } else { digit(k, x + 15, y + 33) }
            return
        }
        if n < 10 { digit(n, x + 15, y + 25) }
        else if n < 100 { digit(n / 10, x + 10, y + 25); digit(n % 10, x + 19, y + 25) }
        else { digit(1, x + 15, y + 19); digit(n / 10 % 10, x + 10, y + 33); digit(n % 10, x + 19, y + 33) }
    }

    /// Satu baris: gambar 770×50 (biasa/terkunci), nomor, dan (bila `showText`) teks isi.
    static func drawRow(slot: Int, at rowX: Double, y: Double, store: SaveStore, showText: Bool, highlight: Double, selected: Bool = false, in g: CGContext, assets: GameAssets) {
        let meta = store.meta(slot)
        let locked = meta?.locked ?? false
        let alpha: CGFloat = meta == nil && !assets.isMajikoiS ? 0.62 : 1        // S: baris kosong sama terang dengan baris terisi [V rekaman: baris "NO DATA" putih-biru penuh di atas latar hitam]
        GameUI.draw(motion: locked ? 43 : 42, at: CGPoint(x: rowX, y: y), in: g, assets: assets, alpha: alpha)
        if highlight > 0 {
            g.saveGState(); g.setBlendMode(.plusLighter); g.setFillColor(CGColor(gray: 1, alpha: 0.18 * highlight))
            g.fill(CGRect(x: rowX + boxW, y: GameUI.H - (y + rowH) + 4, width: rowW - boxW - 6, height: rowH - 8)); g.restoreGState()
        }
        if selected {
            g.setStrokeColor(CGColor(red: 1, green: 1, blue: 0.4, alpha: 1)); g.setLineWidth(2)
            g.stroke(CGRect(x: rowX + 1, y: GameUI.H - (y + rowH) + 1, width: rowW - 2, height: rowH - 2))
        }
        drawNumber(slot, auto: SaveStore.isAuto(slot), x: rowX, y: y, in: g, assets: assets)
        guard showText else { return }
        guard let m = meta else {
            // "    << NO DATA >>     " rata tengah di antara kotak nomor dan tepi kanan (`FUN_004611a0`: (800 − 2·30 − lebar)/2 + 30 [V rumus])
            if assets.isMajikoiS {      // S [V rekaman]: huruf lebih besar dan lebar (11 karakter selebar ≈ 160 px = sel setengah ≈ 14, tinggi kapital ≈ 15), jingga-merah tepi cokelat tua
                GameUI.text("≪ NO DATA ≫", x: rowX + boxW + (rowW - boxW) / 2, top: y + 11, size: 22, align: .center, in: g, assets: assets,
                            gradient: (CGColor(red: 1, green: 0.58, blue: 0.2, alpha: 1), CGColor(red: 0.74, green: 0.22, blue: 0.08, alpha: 1)), outline: CGColor(red: 0.2, green: 0.07, blue: 0.03, alpha: 1), tracking: 3.4)
                return
            }
            GameUI.text("≪ NO DATA ≫", x: rowX + boxW + (rowW - boxW) / 2, top: y + 16, size: 17, align: .center, in: g, assets: assets, gradient: GameUI.orange)       // klip asli: oranye bergradien, ±100 px
            return
        }
        let label = m.comment.isEmpty ? m.title : m.comment
        GameUI.text(label.isEmpty ? "-" : label, x: rowX + 52, top: y + 14, size: 22, in: g, assets: assets, maxWidth: 470)
        GameUI.text(SaveStore.dateText(m.date), x: rowX + rowW - 32, top: y + 15, size: 20, align: .right, in: g, assets: assets, gradient: GameUI.yellow)       // klip asli: kuning bergradien
    }

    /// Kartu thumbnail (`CSaveInfo`): HelpChip 9-irisan 145×109 berisi thumbnail 133×100 SAJA — tanpa teks (tangkapan klip asli: sorot lencana quicksave dan sorot baris Load Menu) [V klip; bingkai dari
    /// `Interface.spm` 86…94 (K)]. Slot kosong: `NoData.png`.
    static let cardW = 145.0, cardH = 109.0
    static func drawThumbCard(slot: Int, at r: CGRect, store: SaveStore, in g: CGContext, assets: GameAssets, alpha: CGFloat = 1) {
        g.saveGState(); g.setAlpha(alpha)
        GameUI.helpChip(r, in: g, assets: assets)
        let tr = CGRect(x: r.minX + 6, y: r.minY + 4.5, width: 133, height: 100)
        if let t = store.thumbnail(slot) ?? assets.image("NoData.png") { GameUI.draw(t, in: tr, ctx: g) }
        g.restoreGState()
    }
    /// Kartu bar kanan: tepi kanan = tepi kiri bar, berpusat vertikal pada lencana yang disorot (lencana 1 di y 35…85 → kartu 5,5…114,5; klip asli 8…117) [V klip, K aturan].
    static func barCardRect(row i: Int, barX: Double) -> CGRect {
        let cy = rowY(i) + rowH / 2
        return CGRect(x: barX - cardW, y: min(max(2, cy - cardH / 2), GameUI.H - cardH - 2), width: cardW, height: cardH)
    }
    /// Kartu Load/Save Menu: di BAWAH baris yang disorot, rata kanan di x = 770 (klip asli: 627…770 × 88…195 untuk baris 1); bila tak muat di atas bar tab, di atas baris [V klip, K aturan].
    static func menuCardRect(row i: Int) -> CGRect {
        var y = rowY(i) + rowH + 3
        if y + cardH > tabY { y = rowY(i) - cardH - 3 }
        return CGRect(x: 770 - cardW, y: max(2, y), width: cardW, height: cardH)
    }

    /// Bar kanan di atas gambar yang sudah ada (adegan).
    static func drawBar(_ s: SaveBarState, store: SaveStore, newest: Int?, in g: CGContext, assets: GameAssets) {
        guard s.isVisible else { return }
        let x = s.x
        GameUI.draw(motion: 33, at: CGPoint(x: x, y: 0), in: g, assets: assets)
        for i in 0..<10 {
            let slot = s.list.slot(row: i), rx = barRowX(s, i)
            drawRow(slot: slot, at: rx, y: rowY(i), store: store, showText: false, highlight: 0, in: g, assets: assets)           // lencana tidak memuai
            if s.list.expand[i] > 0 {                                                                                    // sorotan: lencana lebih terang (klip asli) + kartu di kirinya
                g.saveGState(); g.setAlpha(CGFloat(min(1, s.list.expand[i]))); g.setBlendMode(.plusLighter); g.setFillColor(CGColor(gray: 1, alpha: 0.4))
                g.fill(CGRect(x: rx + 3, y: GameUI.H - (rowY(i) + rowH) + 5, width: boxW - 6, height: rowH - 10)); g.restoreGState()
            }
            if slot == newest { GameUI.draw(motion: 66, at: CGPoint(x: x - 14, y: rowY(i) + 1), in: g, assets: assets) }          // ikon "New" quicksave (klip: sudut kiri-atas (756, 36))
        }
        for (id, y) in [(14, 0.0), (25, 535.0)] where id < assets.buttonRows.count {
            GameUI.draw(motion: assets.buttonRows[id].motion, at: CGPoint(x: x, y: y), in: g, assets: assets)
        }
        let lockRow = assets.buttonRows[26]
        GameUI.draw(motion: s.locked ? lockRow.motion : lockRow.altMotion, at: CGPoint(x: x, y: 570), in: g, assets: assets)
        if let i = s.list.hover, s.list.expand[i] > 0 {
            drawThumbCard(slot: s.list.slot(row: i), at: barCardRect(row: i, barX: x), store: store, in: g, assets: assets, alpha: CGFloat(min(1, s.list.expand[i] * 1.5)))
        }
    }

    static func barWidgets(_ s: SaveBarState) -> [UIWidget] {
        guard s.isVisible else { return [] }
        var w = [UIWidget(id: .scrollUp, rect: CGRect(x: s.x, y: 0, width: 30, height: 35), help: "Scroll up"),
                 UIWidget(id: .scrollDown, rect: CGRect(x: s.x, y: 535, width: 30, height: 35), help: "Scroll down"),
                 UIWidget(id: .barLock, rect: CGRect(x: s.x, y: 570, width: 30, height: 30), help: "Toggle save bar")]
        for i in 0..<10 { w.append(UIWidget(id: .slotRow(i), rect: CGRect(x: s.x, y: rowY(i), width: 30, height: 50))) }
        if let i = s.list.hover, s.list.expand[i] > 0.5 { w.append(UIWidget(id: .slotRow(i), rect: barCardRect(row: i, barX: s.x))) }       // kartu ikut menjadi area klik baris itu
        return w
    }

    /// Daerah gerak penunjuk yang menjaga bar tetap terbuka: strip 30 px (+ baris yang sedang meluncur).
    static func barHotRect(_ s: SaveBarState) -> CGRect {
        var r = CGRect(x: 770, y: 0, width: 30, height: 600)
        if let i = s.list.hover, s.list.expand[i] > 0 { r = r.union(barCardRect(row: i, barX: s.x)) }
        return r
    }

    // MARK: menu penuh

    static func renderMenu(_ s: SaveMenuState, store: SaveStore, newest: Int?, scene: CGImage?, assets: GameAssets) -> CGImage? {
        guard let g = GameUI.makeContext() else { return nil }
        drawMenu(s, store: store, newest: newest, scene: scene, assets: assets, in: g)
        return g.makeImage()
    }

    static func drawMenu(_ s: SaveMenuState, store: SaveStore, newest: Int?, scene: CGImage?, assets: GameAssets, in g: CGContext) {
        GameUI.dimBackground(scene, assets: assets, in: g)
        GameUI.draw(motion: s.mode == .save ? 72 : 73, at: .zero, in: g, assets: assets)
        for i in 0..<10 {
            let slot = s.list.slot(row: i)
            var selected = false
            if case .move(let src?) = s.op, src == slot { selected = true }
            drawRow(slot: slot, at: 0, y: rowY(i), store: store, showText: true, highlight: s.list.hover == i ? 1 : 0, selected: selected, in: g, assets: assets)
            if slot == newest { GameUI.draw(motion: 65, at: CGPoint(x: 20, y: rowY(i) + 2), in: g, assets: assets) }       // ikon "New" (klip: sudut kiri-atas (20, 37))
        }
        // bar kanan (gulir + kunci) dan bar tab
        GameUI.draw(motion: 33, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[14].motion, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[25].motion, at: CGPoint(x: 770, y: 535), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[26].altMotion, at: CGPoint(x: 770, y: 570), in: g, assets: assets)       // kotak kecil kanan-bawah (klip asli; fungsi [?])
        if !s.list.autoView { GameUI.scrollThumb(pos: Double(s.list.first - 1) / Double(SaveStore.normalCount - 10), size: 10.0 / Double(SaveStore.normalCount), in: g, assets: assets) }
        GameUI.draw(motion: 37, at: CGPoint(x: 0, y: tabY), in: g, assets: assets)
        for (n, id) in (36...40).enumerated() {
            let r = assets.buttonRows[id]
            GameUI.draw(motion: r.motion, at: CGPoint(x: r.x.d, y: tabY + r.y.d), in: g, assets: assets, alpha: tabActive(s.list, n) ? 1 : 0.78)
        }
        for (n, id) in (41...43).enumerated() {
            let r = assets.buttonRows[id]
            let on: Bool
            switch (n, s.op) { case (0, .move): on = true; case (1, .delete): on = true; case (2, .rename): on = true; default: on = false }
            GameUI.draw(motion: on ? r.motion : r.altMotion, at: CGPoint(x: r.x.d, y: tabY + r.y.d), in: g, assets: assets)
        }
        if let i = s.list.hover { drawThumbCard(slot: s.list.slot(row: i), at: menuCardRect(row: i), store: store, in: g, assets: assets) }
        if case .move(let src) = s.op {
            GameUI.text(src == nil ? "Choose source data slot" : "Choose destination slot", x: 400, top: 6, size: 20, align: .center, in: g, assets: assets)
        }
    }

    static func tabActive(_ l: SaveListState, _ n: Int) -> Bool {
        if n == 4 { return l.autoView }
        return !l.autoView && l.first == [1, 25, 50, 75][n]
    }

    static func menuWidgets(_ s: SaveMenuState, assets: GameAssets) -> [UIWidget] {
        var w: [UIWidget] = [UIWidget(id: .scrollUp, rect: CGRect(x: 770, y: 0, width: 30, height: 35), help: "Scroll up"),
                             UIWidget(id: .scrollDown, rect: CGRect(x: 770, y: 535, width: 30, height: 35), help: "Scroll down")]
        for i in 0..<10 { w.append(UIWidget(id: .slotRow(i), rect: CGRect(x: 0, y: rowY(i), width: rowW, height: rowH))) }
        for (n, id) in (36...40).enumerated() {
            let r = assets.buttonRows[id]
            if let b = GameUI.bounds(motion: r.motion, at: CGPoint(x: r.x.d, y: tabY + r.y.d), assets: assets) { w.append(UIWidget(id: .tab(n), rect: b, help: r.help)) }
        }
        for (n, id) in (41...43).enumerated() {
            let r = assets.buttonRows[id]
            if let b = GameUI.bounds(motion: r.motion, at: CGPoint(x: r.x.d, y: tabY + r.y.d), assets: assets) { w.append(UIWidget(id: .mode(n), rect: b, help: r.help)) }
        }
        return w
    }
}

// MARK: peristiwa

extension SaveMenuState {
    public mutating func pointerMoved(_ p: CGPoint, widgets: [UIWidget]) {
        if case .slotRow(let i)? = GameUI.hit(widgets, at: p)?.id { list.hover = i } else { list.hover = nil }
    }

    /// Klik di menu penuh. Mengembalikan aksi yang harus dijalankan model (simpan/muat/hapus/… dan penutupan).
    public mutating func pointerDown(_ p: CGPoint, button: PointerButton, widgets: [UIWidget], store: SaveStore) -> SaveAction? {
        let hit = GameUI.hit(widgets, at: p)
        if button == .right { return .close }
        switch hit?.id {
        case .scrollUp?: list.scroll(by: -10); return nil
        case .scrollDown?: list.scroll(by: 10); return nil
        case .tab(let n)?: list.jump(tab: n); op = .none; return nil
        case .mode(let n)?:
            let target: Op = [Op.move(source: nil), .delete, .rename][n]
            op = op == target ? .none : target
            return nil
        case .slotRow(let i)?:
            let slot = list.slot(row: i)
            if button == .middle { return store.isOccupied(slot) ? .toggleLock(slot) : nil }
            switch op {
            case .none:
                switch mode {
                case .save: return .save(slot)
                case .load: return store.isOccupied(slot) ? .load(slot) : .notice("Slot \(slot) kosong")
                }
            case .delete: return store.isOccupied(slot) ? .delete(slot) : nil
            case .rename: return store.isOccupied(slot) ? .rename(slot) : nil
            case .move(let src):
                guard let s = src else { if store.isOccupied(slot) { op = .move(source: slot) }; return nil }
                op = .move(source: nil)
                return s == slot ? nil : .move(from: s, to: slot)
            }
        default: return nil
        }
    }

    public mutating func scroll(_ dy: Double) { list.scroll(by: dy > 0 ? 1 : (dy < 0 ? -1 : 0)) }
}

extension SaveBarState {
    public mutating func pointerMoved(_ p: CGPoint, widgets: [UIWidget]) {
        if case .slotRow(let i)? = GameUI.hit(widgets, at: p)?.id { list.hover = i } else { list.hover = nil }
    }

    public mutating func pointerDown(_ p: CGPoint, button: PointerButton, widgets: [UIWidget], store: SaveStore) -> SaveAction? {
        switch GameUI.hit(widgets, at: p)?.id {
        case .scrollUp?: list.scroll(by: -10); return nil
        case .scrollDown?: list.scroll(by: 10); return nil
        case .barLock?: locked.toggle(); return nil
        case .slotRow(let i)?:
            let slot = list.slot(row: i)
            switch button {
            case .left: return .save(slot)
            case .right: return store.isOccupied(slot) ? .load(slot) : .notice("Slot \(slot) kosong")
            case .middle: return store.isOccupied(slot) ? .toggleLock(slot) : nil
            }
        default: return nil
        }
    }

    public mutating func scroll(_ dy: Double) { list.scroll(by: dy > 0 ? 1 : (dy < 0 ? -1 : 0)) }
}
