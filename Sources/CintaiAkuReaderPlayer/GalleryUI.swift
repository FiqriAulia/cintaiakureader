import Foundation
import CoreGraphics
import CintaiAkuReader

// Galeri / mode ekstra (fase 10 langkah 2; docs/script-format.md §28). Dasar dari exe:
//  • fungsi `0x5` (gambar/CG), `0x6` (musik), `0x7` (adegan/ulang), `0x8` (peristiwa): `a0` = 5 bendera tombol bar mode (`DAT_0057ee4c…5c`), objek `CExtraMode` dengan
//    mode `0x1000/0x2000/0x4000/0x8000` (`FUN_00488870`) [V]; bar mode `CExtraModeBar` (tombol `button.dat` 60…63: View images / soundtrack / Replay scenes / Replay key events) [V];
//  • data: `cgmode.dat` (90 baris = daftar indeks `visual.dat` per CG), `musicmode.dat` (57), `replaymode.dat` (20) + `scene.dat` (indeks `visual.dat` penanda tiap adegan), `eventmode.dat` (156) + `event.dat` [V];
//    mode karakter: `CharaMode*.dat` tidak ada di edisi ini → tidak diimplementasi;
//  • buka-kunci (DUGAAN-KUAT dari penulis tabel flag di exe): CG ← tabel `0x162` (latar dilihat, `0x4500d0`), musik ← `0x164` (BGM didengar), peristiwa ← `0x168` (V: ekor tiap segmen `act_r`),
//    adegan ← penanda `scene.dat` ada di tabel `0x162` [D];
//  • ukuran: thumbnail 144×108 dengan bingkai 148×112 (`Interface.spm` 231/232), tombol musik/peristiwa 360×35 (235/236), bar suara/slideshow/mode (`button.dat` 49…63) [V];
//    letak kotak dan nomor halaman = DUGAAN.
public enum GalleryMode: Int, Equatable, CaseIterable {
    case cg = 5, music = 6, replay = 7, event = 8
    public var titleMotion: Int { [75, 76, 77, 78][rawValue - 5] }
    public var barIndex: Int { rawValue - 5 }                          // 0…3 → button.dat 60…63
}

/// Isi tabel galeri (dibaca sekali).
public struct GalleryData {
    public let cg: [[Int]]              // tiap CG: indeks visual.dat
    public let music: [Int]             // indeks bgm.dat
    public let replay: [Int]            // indeks visual.dat penanda adegan (scene.dat kolom 0); urutan = indeks entri `ReplayMode.bin`
    public let event: [Int]             // baris event.dat (= entri `EventMode.bin`)

    public init(assets: GameAssets) {
        func table(_ n: String) -> [[Int32]] {
            guard let d = assets.data(n), let t = try? DatTable(data: d) else { return [] }
            return t.rows.map { $0.compactMap(\.intValue) }
        }
        cg = table("CGMode.dat").map { $0.filter { $0 >= 0 }.map(Int.init) }.filter { !$0.isEmpty }
        music = table("MusicMode.dat").compactMap { $0.first.map(Int.init) }
        let scenes = table("Scene.dat").map { $0.first.map(Int.init) ?? -1 }
        replay = table("ReplayMode.dat").compactMap { $0.first.map(Int.init) }.map { $0 >= 0 && $0 < scenes.count ? scenes[$0] : -1 }
        event = table("EventMode.dat").compactMap { $0.first.map(Int.init) }
    }

    public func count(_ m: GalleryMode) -> Int {
        switch m { case .cg: return cg.count; case .music: return music.count; case .replay: return replay.count; case .event: return event.count }
    }
}

public typealias FlagTables = [Int: [Int32: Int32]]

/// Aturan buka-kunci (lihat komentar berkas).
public enum GalleryUnlock {
    static func seen(_ f: FlagTables, _ table: Int, _ i: Int) -> Bool { (f[table]?[Int32(i)] ?? 0) != 0 }
    /// Indeks `visual.dat` yang sudah dilihat pada CG ini (urutan tabel).
    public static func cgVariants(_ row: [Int], _ f: FlagTables) -> [Int] { row.filter { seen(f, 0x162, $0) } }
    public static func music(_ bgm: Int, _ f: FlagTables) -> Bool { seen(f, 0x164, bgm) }
    public static func replay(_ visual: Int, _ f: FlagTables) -> Bool { visual >= 0 && seen(f, 0x162, visual) }
    public static func event(_ row: Int, _ f: FlagTables) -> Bool { seen(f, 0x168, row) }
    public static func unlocked(_ m: GalleryMode, _ i: Int, _ d: GalleryData, _ f: FlagTables) -> Bool {
        switch m {
        case .cg: return !cgVariants(d.cg[i], f).isEmpty
        case .music: return music(d.music[i], f)
        case .replay: return replay(d.replay[i], f)
        case .event: return event(d.event[i], f)
        }
    }
    public static func unlockedCount(_ m: GalleryMode, _ d: GalleryData, _ f: FlagTables) -> Int { (0..<d.count(m)).filter { unlocked(m, $0, d, f) }.count }
}

public struct GalleryState: Equatable {
    public var mode: GalleryMode
    public var enabled = [Bool](repeating: true, count: 5)        // bendera `a0` (bit 0…4 = gambar, musik, adegan, peristiwa, karakter)
    public var page: [Int: Int] = [:]                              // halaman per mode
    public var hover: Int?                                         // indeks butir
    public var viewer: Viewer?                                     // CG layar penuh
    public var playing: Int?                                       // indeks bgm yang diputar (mode musik)
    /// Majikoi S: tata letak S (latar `visual_mode.png`, bar mode kanan-atas, bar suara kanan-bawah di semua mode, kisi mulai (10, 58)) [V klip asli; mode musik/peristiwa D].
    public var sStyle = false
    public var hideButtons = false                                 // bar suara: "Hide buttons and thumbnails"
    public var barLocked = false                                   // bar slideshow dikunci
    public var pointer: CGPoint?
    /// Antrean putar (indeks butir pada mode ini, urutan = nomor balon − 1); diisi model dari mesin tiap gambar ulang.
    public var queue: [Int] = []
    /// Kecepatan slideshow CG (`DAT_00632988`, 0…32, bawaan 0 = tanpa auto; selang `(35 − nilai) × 10` frame) [V `FUN_00489b90` kasus 4 + deskriptor penggeser]; cermin dari `PlayerSettings`.
    public var slideshowSpeed = 0
    public var slideshowClock = 0
    var dragSlideshow = false

    public struct Viewer: Equatable { public var row: Int; public var pos: Int; public var variants: [Int] }
    public init(mode: GalleryMode, flags: Int32 = -1) {
        self.mode = mode
        for b in 0..<5 { enabled[b] = (flags >> Int32(b)) & 1 != 0 }
    }

    public var currentPage: Int { get { page[mode.rawValue] ?? 0 } set { page[mode.rawValue] = newValue } }
}

enum GalleryUI {
    // tata letak (DUGAAN): area butir y 35…535 (di antara judul dan bar bawah), seperti menu Muat/Config
    static let viewTop = 35.0, viewBottom = 535.0
    static let barY = 535.0
    static func perPage(_ m: GalleryMode) -> Int { (m == .cg || m == .replay) ? 20 : 28 }
    static func pages(_ m: GalleryMode, _ d: GalleryData) -> Int { max(1, (d.count(m) + perPage(m) - 1) / perPage(m)) }

    /// Kotak butir ke-k pada halaman (indeks lokal 0…perPage−1).
    static func modeBarOrigin(_ s: Bool, _ a: GameAssets) -> CGPoint { s ? CGPoint(x: a.barX(.extraMode), y: 0) : CGPoint(x: 0, y: barY) }
    static func soundBarOrigin(_ s: Bool, _ a: GameAssets) -> CGPoint { s ? CGPoint(x: a.barX(.sound), y: 570) : CGPoint(x: a.barX(.sound), y: barY) }
    static func cell(_ m: GalleryMode, local k: Int, sStyle: Bool = false) -> CGRect {
        if sStyle, m == .cg || m == .replay {                           // S: kisi 5 × 4, sudut kiri-atas (10, 58), jarak 152,4 × 116
            let c = k % 5, r = k / 5
            return CGRect(x: 10 + 152.4 * Double(c), y: 58 + 116 * Double(r), width: 148, height: 112)
        }
        if m == .cg || m == .replay {                                  // 5 kolom × 4 baris, bingkai 148×112
            let c = k % 5, r = k / 5
            return CGRect(x: 77 + 154 * Double(c) - 74, y: viewTop + 62.5 + 125 * Double(r) - 56, width: 148, height: 112)
        }
        let c = k / 14, r = k % 14                                      // 2 kolom × 14 baris, tombol 360×35
        return CGRect(x: 17 + 375 * Double(c), y: viewTop + 4 + 35.3 * Double(r), width: 360, height: 35)
    }

    static func thumbnail(visual i: Int, assets: GameAssets) -> CGImage? {
        guard let e = assets.resolver.background(i)?.entry else { return nil }
        return assets.image("t_" + e.file.lowercased())
    }

    static func bgmTitle(_ i: Int, assets: GameAssets) -> String { i >= 0 && i < assets.resolver.tables.bgm.count ? assets.resolver.tables.bgm[i].title : "" }
    static func eventTitle(_ row: Int, assets: GameAssets) -> String {
        guard let d = assets.data("Event.dat"), let t = try? DatTable(data: d), row >= 0, row < t.rows.count else { return "" }
        return t.rows[row][1].stringValue ?? ""
    }

    // MARK: gambar

    static func draw(_ s: GalleryState, data: GalleryData, flags: FlagTables, assets: GameAssets, scene: CGImage?, in g: CGContext, viewer: CGImage?) {
        if let v = s.viewer, let img = viewer {
            g.setFillColor(CGColor(gray: 0, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: GameUI.W, height: GameUI.H))
            g.draw(img, in: CGRect(x: 0, y: 0, width: GameUI.W, height: GameUI.H))
            drawSlideshowBar(s, v, assets: assets, in: g)
            return
        }
        if s.sStyle, let bg = assets.image("visual_mode.png") { GameUI.draw(bg, in: CGRect(x: 0, y: 0, width: GameUI.W, height: GameUI.H), ctx: g) }       // S: `visual_mode.png` sudah gelap + bergaris (tanpa lapisan redup tambahan) [V klip]
        else { GameUI.dimBackground(scene, assets: assets, in: g) }
        GameUI.draw(motion: s.mode.titleMotion, at: .zero, in: g, assets: assets)
        let m = s.mode, per = perPage(m), first = s.currentPage * per
        let hidden = m == .music && s.hideButtons                         // bar suara tombol 49 "Hide buttons and thumbnails": hanya bar suara yang tersisa
        for k in 0..<per where !hidden {
            let i = first + k
            guard i < data.count(m) else { break }
            let r = cell(m, local: k, sStyle: s.sStyle), open = GalleryUnlock.unlocked(m, i, data, flags), hov = s.hover == i
            switch m {
            case .cg, .replay:
                let visual = m == .cg ? (GalleryUnlock.cgVariants(data.cg[i], flags).first ?? data.cg[i][0]) : data.replay[i]
                if open, let t = thumbnail(visual: visual, assets: assets) { GameUI.draw(t, in: CGRect(x: r.minX + 2, y: r.minY + 2, width: 144, height: 108), ctx: g) }
                else if let img = assets.image("CGThumbnail.png") { GameUI.draw(img, in: CGRect(x: r.minX + 2, y: r.minY + 2, width: 144, height: 108), ctx: g) }
                if let fr = assets.image(m == .cg ? "CGThumbnailFrame.png" : "ReplayThumbnailFrame.png") { GameUI.draw(fr, in: r, ctx: g) }
                if hov { g.setStrokeColor(CGColor(red: 1, green: 1, blue: 0.5, alpha: 1)); g.setLineWidth(3); g.stroke(CGRect(x: r.minX, y: GameUI.H - r.maxY, width: r.width, height: r.height)) }
                if !s.sStyle { GameUI.text(String(i + 1), x: r.maxX - 8, top: r.maxY - 22, size: 14, align: .right, in: g, assets: assets) }
            case .music, .event:
                let plate = m == .music || !assets.has("EventThumbnail.png") ? "BGMThumbnail.png" : "EventThumbnail.png"          // S: tak ada EventThumbnail.png → pelat musik [D]
                g.saveGState(); g.setAlpha(open ? (hov ? 1 : 0.92) : 0.55)
                if let img = assets.image(plate) { GameUI.draw(img, in: r, ctx: g) }
                g.restoreGState()
                if open, m == .music, GameUI.drawNamePart(file: "BGMName.spm", index: data.music[i], at: CGPoint(x: r.minX + 20, y: r.minY + 8), in: g, assets: assets) != nil {
                    // judul lagu = gambar `BGMName.png` (bagian ke-i) [V: 57 bagian = 57 baris musicmode.dat]
                } else {
                    let title = open ? (m == .music ? bgmTitle(data.music[i], assets: assets) : eventTitle(data.event[i], assets: assets)) : "? ? ?"
                    GameUI.text(title, x: r.minX + 18, top: r.minY + 6, size: 20, in: g, assets: assets, maxWidth: 320)
                }
                if m == .music, s.playing == data.music[i] { GameUI.text("♪", x: r.maxX - 22, top: r.minY + 5, size: 20, align: .center, in: g, assets: assets) }
            }
        }
        for (n, i) in s.queue.enumerated() where i >= first && i < first + per {
            let r = cell(m, local: i - first, sStyle: s.sStyle)
            drawBalloon(n + 1, at: (m == .cg || m == .replay) ? CGPoint(x: r.minX + 24, y: r.minY + 22) : CGPoint(x: r.maxX - 30, y: r.midY), assets: assets, in: g)
        }
        // bar kanan (halaman), bar mode dan (musik) bar suara
        let mo = modeBarOrigin(s.sStyle, assets), so = soundBarOrigin(s.sStyle, assets)
        if !hidden {
        GameUI.draw(motion: 33, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[1].motion, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[2].motion, at: CGPoint(x: 770, y: 535), in: g, assets: assets)
        GameUI.text("\(s.currentPage + 1)/\(pages(m, data))", x: 785, top: 574, size: 12, align: .center, in: g, assets: assets)
        if s.sStyle, pages(m, data) > 1 { GameUI.scrollThumb(pos: Double(s.currentPage) / Double(pages(m, data) - 1), size: 1.0 / Double(pages(m, data)), in: g, assets: assets) }       // gagang bilah gulir [V klip: bilah panjang di kanan]
        GameUI.draw(motion: 41, at: mo, in: g, assets: assets)
        for b in 0..<4 {
            let r = assets.buttonRows[60 + b]
            GameUI.draw(motion: b == m.barIndex ? r.motion : r.altMotion, at: CGPoint(x: mo.x + r.x.d, y: mo.y + r.y.d), in: g, assets: assets, alpha: s.enabled[b] ? 1 : 0.4)
        }
        }
        if m == .music || s.sStyle {
            GameUI.draw(motion: 39, at: so, in: g, assets: assets)
            for id in 49...54 { let r = assets.buttonRows[id]; GameUI.draw(motion: r.motion, at: CGPoint(x: so.x + r.x.d, y: so.y + r.y.d), in: g, assets: assets) }
        }
        if !hidden, !s.sStyle { GameUI.text("\(GalleryUnlock.unlockedCount(m, data, flags))/\(data.count(m))", x: 760, top: 10, size: 14, align: .right, in: g, assets: assets) }
    }

    /// Balon bernomor antrean (`EventPlayList.png` via `Interface.spm` bagian 255 = balon 54×39, 256…265 = angka 0…9 berpusat di jangkarnya; spasi antar angka +2 seperti `FUN_00493260`).
    /// Letak balon pada butir = DUGAAN (sudut kiri-atas thumbnail / sisi kanan tombol).
    static func drawBalloon(_ number: Int, at p: CGPoint, assets: GameAssets, in g: CGContext) {
        guard let doc = assets.spmDocument("Interface.spm"), doc.parts.count > 265 else { return }
        if assets.uiPart(255) >= 0 { SceneRenderer.drawUiPart(doc, part: assets.uiPart(255), at: p, in: g, assets: assets) }
        let digits = String(max(0, number)).compactMap { $0.wholeNumberValue }
        let widths = digits.map { d -> Double in let q = assets.uiPart(256 + d); return Double(q >= 0 ? doc.parts[q].cells.first?.dest.width ?? 12 : 12) }
        let total = widths.reduce(0, +) + Double(max(0, digits.count - 1)) * 2
        var x = p.x - total / 2
        for (k, d) in digits.enumerated() {
            SceneRenderer.drawUiPart(doc, part: max(0, assets.uiPart(256 + d)), at: CGPoint(x: x + widths[k] / 2, y: p.y - 3), in: g, assets: assets)
            x += widths[k] + 2
        }
    }

    static func drawSlideshowBar(_ s: GalleryState, _ v: GalleryState.Viewer, assets: GameAssets, in g: CGContext) {
        let show = s.barLocked || (s.pointer.map { $0.y >= 540 } ?? false)
        guard show else { return }
        let bx = assets.barX(.slideshow), by = 570.0
        GameUI.draw(motion: 40, at: CGPoint(x: bx, y: by), in: g, assets: assets)
        let lock = assets.buttonRows[55]
        GameUI.draw(motion: s.barLocked ? lock.motion : lock.altMotion, at: CGPoint(x: bx + lock.x.d, y: by + lock.y.d), in: g, assets: assets)
        for id in 56...58 { let r = assets.buttonRows[id]; GameUI.draw(motion: r.motion, at: CGPoint(x: bx + r.x.d, y: by + r.y.d), in: g, assets: assets) }
        let sl = assets.buttonRows[59]
        GameUI.draw(motion: sl.motion, at: CGPoint(x: bx + sl.x.d + Double(sl.c2) * Double(min(32, max(0, s.slideshowSpeed))) / 32, y: by + sl.y.d), in: g, assets: assets)
    }

    static func slideshowValue(at px: Double, assets: GameAssets) -> Int {
        let sl = assets.buttonRows[59]
        return Int((min(1, max(0, (px - assets.barX(.slideshow) - sl.x.d) / Double(sl.c2))) * 32).rounded())
    }

    // MARK: widget

    static func widgets(_ s: GalleryState, data: GalleryData, assets: GameAssets) -> [UIWidget] {
        if s.viewer != nil {
            var w: [UIWidget] = []
            let bx = assets.barX(.slideshow)
            for id in 56...58 {
                let r = assets.buttonRows[id]
                if let b = GameUI.bounds(motion: r.motion, at: CGPoint(x: bx + r.x.d, y: 570 + r.y.d), assets: assets) { w.append(UIWidget(id: .bar(id), rect: b, help: r.help)) }
            }
            let lr = assets.buttonRows[55]
            if let b = GameUI.bounds(motion: lr.motion, at: CGPoint(x: bx + lr.x.d, y: 570 + lr.y.d), assets: assets) { w.append(UIWidget(id: .bar(55), rect: b, help: lr.help)) }
            let sl = assets.buttonRows[59]
            w.append(UIWidget(id: .slider(59), rect: CGRect(x: bx + sl.x.d - 9, y: 570 + sl.y.d - 9, width: Double(sl.c2) + 18, height: 18), help: sl.help))
            return w
        }
        var w: [UIWidget] = [UIWidget(id: .scrollUp, rect: CGRect(x: 770, y: 0, width: 30, height: 35), help: "Scroll up"),
                             UIWidget(id: .scrollDown, rect: CGRect(x: 770, y: 535, width: 30, height: 35), help: "Scroll down")]
        let m = s.mode, per = perPage(m), first = s.currentPage * per
        let mo = modeBarOrigin(s.sStyle, assets), so = soundBarOrigin(s.sStyle, assets)
        if m == .music && s.hideButtons {                                  // tombol dan thumbnail disembunyikan: hanya bar suara yang bisa diklik
            var only: [UIWidget] = []
            for id in 49...54 {
                let r = assets.buttonRows[id]
                if let b = GameUI.bounds(motion: r.motion, at: CGPoint(x: so.x + r.x.d, y: so.y + r.y.d), assets: assets) { only.append(UIWidget(id: .bar(id), rect: b, help: r.help)) }
            }
            return only
        }
        for k in 0..<per where first + k < data.count(m) { w.append(UIWidget(id: .item(first + k), rect: cell(m, local: k, sStyle: s.sStyle))) }
        for b in 0..<4 {
            let r = assets.buttonRows[60 + b]
            if s.enabled[b], let bb = GameUI.bounds(motion: r.motion, at: CGPoint(x: mo.x + r.x.d, y: mo.y + r.y.d), assets: assets) { w.append(UIWidget(id: .modeTab(b), rect: bb, help: r.help)) }
        }
        if m == .music || s.sStyle {
            for id in 49...54 {
                let r = assets.buttonRows[id]
                if let b = GameUI.bounds(motion: r.motion, at: CGPoint(x: so.x + r.x.d, y: so.y + r.y.d), assets: assets) { w.append(UIWidget(id: .bar(id), rect: b, help: r.help)) }
            }
        }
        return w
    }
}

public enum GalleryAction: Equatable {
    case close                              // keluar galeri (ESC / klik kanan / "Return to the Title Screen")
    case playBGM(Int), stopBGM
    case playReplay(Int), playEvent(Int)
    case showCG(Int)                        // baris cgmode.dat yang dibuka (viewer sudah diisi)
    case notice(String)
    case toggleQueue(Int)                   // klik tengah: butir (indeks tampilan) masuk/keluar antrean
    case clearQueue                         // klik kanan saat antrean terisi
}

extension GalleryState {
    public mutating func pointerMoved(_ p: CGPoint, data: GalleryData, assets: GameAssets) {
        pointer = p
        if dragSlideshow { slideshowSpeed = GalleryUI.slideshowValue(at: p.x, assets: assets); return }
        if case .item(let i)? = GameUI.hit(GalleryUI.widgets(self, data: data, assets: assets), at: p)?.id { hover = i } else { hover = nil }
    }

    /// Klik. `flags` dipakai untuk membuka-kunci; mengembalikan aksi untuk model/mesin.
    public mutating func pointerDown(_ p: CGPoint, button: PointerButton, data: GalleryData, flags: FlagTables, assets: GameAssets) -> GalleryAction? {
        if viewer != nil {
            if button == .right { viewer = nil; return nil }
            switch GameUI.hit(GalleryUI.widgets(self, data: data, assets: assets), at: p)?.id {
            case .slider(59)?: if button == .left { dragSlideshow = true; slideshowSpeed = GalleryUI.slideshowValue(at: p.x, assets: assets); slideshowClock = 0 }
            case .bar(55)?: barLocked.toggle()
            case .bar(56)?: viewer = nil
            case .bar(57)?: step(-1, data: data, flags: flags)
            case .bar(58)?: step(1, data: data, flags: flags)
            default: if button == .left { step(1, data: data, flags: flags) }
            }
            return nil
        }
        if button == .right { return queue.isEmpty ? .close : .clearQueue }
        if button == .middle {
            if case .item(let i)? = GameUI.hit(GalleryUI.widgets(self, data: data, assets: assets), at: p)?.id, GalleryUnlock.unlocked(mode, i, data, flags), mode != .cg { return .toggleQueue(i) }
            return nil
        }
        guard button == .left else { return nil }
        switch GameUI.hit(GalleryUI.widgets(self, data: data, assets: assets), at: p)?.id {
        case .scrollUp?: currentPage = max(0, currentPage - 1)
        case .scrollDown?: currentPage = min(GalleryUI.pages(mode, data) - 1, currentPage + 1)
        case .modeTab(let b)?:
            let m = GalleryMode(rawValue: 5 + b)!
            if m != mode { mode = m; hover = nil }
        case .bar(let id)?:
            switch id {
            case 49: hideButtons.toggle()
            case 50, 52:
                let n = data.music.count, cur = playing.flatMap { data.music.firstIndex(of: $0) } ?? (id == 50 ? 0 : -1)
                var k = cur
                for _ in 0..<n { k = (k + (id == 52 ? 1 : n - 1)) % n; if GalleryUnlock.music(data.music[k], flags) { playing = data.music[k]; return .playBGM(data.music[k]) } }
            case 51: if let p = playing { return .playBGM(p) }
            case 53: playing = nil; return .stopBGM
            case 54: return .close
            default: break
            }
        case .item(let i)?:
            guard GalleryUnlock.unlocked(mode, i, data, flags) else { return .notice("Locked") }
            switch mode {
            case .cg:
                let v = GalleryUnlock.cgVariants(data.cg[i], flags); viewer = Viewer(row: i, pos: 0, variants: v); return .showCG(i)
            case .music: playing = data.music[i]; return .playBGM(data.music[i])
            case .replay: return .playReplay(i)
            case .event: return .playEvent(data.event[i])
            }
        default: break
        }
        return nil
    }

    /// Maju/mundur dalam CG: varian dulu, lalu CG berikutnya yang terbuka (berputar).
    mutating func step(_ d: Int, data: GalleryData, flags: FlagTables) {
        guard var v = viewer else { return }
        let np = v.pos + d
        if np >= 0, np < v.variants.count { v.pos = np; viewer = v; return }
        let n = data.cg.count
        var r = v.row
        for _ in 0..<n {
            r = (r + (d > 0 ? 1 : n - 1)) % n
            let vs = GalleryUnlock.cgVariants(data.cg[r], flags)
            if !vs.isEmpty { viewer = Viewer(row: r, pos: d > 0 ? 0 : vs.count - 1, variants: vs); return }
        }
    }

    public mutating func pointerUp() { dragSlideshow = false }

    /// Satu langkah jam (frame) pada viewer CG: bila kecepatan > 0, maju otomatis tiap `(35 − kecepatan) × 10` frame.
    public mutating func slideshowTick(frames n: Int, data: GalleryData, flags: FlagTables) -> Bool {
        guard viewer != nil, slideshowSpeed > 0, !dragSlideshow else { slideshowClock = 0; return false }
        slideshowClock += n
        guard slideshowClock > (35 - slideshowSpeed) * 10 else { return false }
        slideshowClock = 0; step(1, data: data, flags: flags); return true
    }

    public mutating func scroll(_ dy: Double, data: GalleryData) {
        guard viewer == nil else { return }
        currentPage = min(max(0, currentPage + (dy > 0 ? 1 : -1)), GalleryUI.pages(mode, data) - 1)
    }
}
