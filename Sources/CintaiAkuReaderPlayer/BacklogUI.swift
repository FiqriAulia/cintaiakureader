import Foundation
import CoreGraphics
import CintaiAkuReader

// Backlog sebagai layar kanvas (klip asli, docs/sistem-ui-asli.md §5): blok pesan setinggi isi memakai `Backlog.png` 3-irisan (`Interface.spm` 19…21; kursor 22…24; ikon suara 25),
// nama pembicara di baris sendiri, ikon segitiga untuk pesan bersuara (klik = putar ulang), bilah gulir kanan; pesan terbaru di bawah.
public struct BacklogScreenState: Equatable {
    public var scroll = 0.0
    public var hover: Int?
    public init() {}
}

public enum BacklogAction: Equatable { case close, playVoice(String) }

enum BacklogUI {
    static let lineH = 38.0, nameH = 30.0, padTop = 7.0, padBottom = 9.0, bodyX = 155.0, nameX = 145.0, wrapW = 575.0
    static let viewH = 600.0, panelW = 770.0

    struct Block: Equatable { var y: Double, h: Double, name: String, lines: [String], voice: String? }

    static func layout(_ entries: [BacklogEntry], assets: GameAssets) -> [Block] {
        var out: [Block] = [], y = 0.0
        for e in entries {
            var lines: [String] = []
            for raw in e.text.replacingOccurrences(of: "\r", with: "").split(separator: "\n", omittingEmptySubsequences: false) {
                let t = raw.trimmingCharacters(in: .whitespaces)
                if t.isEmpty { continue }
                lines += GameUI.wrap(t, size: 26, width: wrapW, assets: assets)
            }
            if lines.isEmpty { lines = [""] }
            let h = max(30, padTop + (e.name.isEmpty ? 0 : nameH) + Double(lines.count) * lineH + padBottom)
            out.append(Block(y: y, h: h, name: e.name, lines: lines, voice: e.voice))
            y += h
        }
        return out
    }

    static func contentHeight(_ blocks: [Block]) -> Double { (blocks.last.map { $0.y + $0.h } ?? 0) }
    static func maxScroll(_ blocks: [Block]) -> Double { max(0, contentHeight(blocks) - viewH) }

    /// Kotak blok pada layar (sumbu y ke bawah).
    static func rect(_ b: Block, scroll: Double) -> CGRect { CGRect(x: 0, y: b.y - scroll, width: panelW, height: b.h) }

    static func hit(_ blocks: [Block], scroll: Double, at p: CGPoint) -> Int? {
        guard p.x < panelW else { return nil }
        return blocks.firstIndex { rect($0, scroll: scroll).contains(p) }
    }

    static func widgets(assets: GameAssets) -> [UIWidget] {
        [UIWidget(id: .scrollUp, rect: CGRect(x: 770, y: 0, width: 30, height: 35), help: "Scroll up"),
         UIWidget(id: .scrollDown, rect: CGRect(x: 770, y: 535, width: 30, height: 35), help: "Scroll down")]
    }

    static func draw(_ s: BacklogScreenState, entries: [BacklogEntry], scene: CGImage?, assets: GameAssets, in g: CGContext) {
        GameUI.dimBackground(scene, assets: assets, in: g)
        let blocks = layout(entries, assets: assets)
        g.saveGState()
        g.clip(to: CGRect(x: 0, y: 0, width: panelW, height: viewH))
        for (i, b) in blocks.enumerated() {
            let r = rect(b, scroll: s.scroll)
            guard r.maxY > 0, r.minY < viewH else { continue }
            let cur = s.hover == i
            drawBlockBackground(r, cursor: false, in: g, assets: assets)
            if cur { drawBlockBackground(r, cursor: true, in: g, assets: assets) }          // kursor = lapisan sorot di atas blok biasa
            var top = r.minY + padTop
            if !b.name.isEmpty { GameUI.text(b.name, x: nameX, top: top, size: 24, in: g, assets: assets); top += nameH }
            let green: (CGColor, CGColor)? = cur ? (CGColor(red: 0.62, green: 1, blue: 0.5, alpha: 1), CGColor(red: 0.3, green: 0.85, blue: 0.25, alpha: 1)) : nil
            for (k, l) in b.lines.enumerated() { GameUI.text(l, x: bodyX, top: top + Double(k) * lineH, size: 26, in: g, assets: assets, gradient: green) }
            if b.voice != nil { GameUI.draw(motion: 25, at: CGPoint(x: 16, y: top + 7), in: g, assets: assets) }
        }
        g.restoreGState()
        GameUI.draw(motion: 33, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[1].motion, at: CGPoint(x: 770, y: 0), in: g, assets: assets)
        GameUI.draw(motion: assets.buttonRows[2].motion, at: CGPoint(x: 770, y: 535), in: g, assets: assets)
        let mx = maxScroll(blocks)
        if mx > 0 { GameUI.scrollThumb(pos: s.scroll / mx, size: viewH / contentHeight(blocks), in: g, assets: assets) }
        GameUI.draw(motion: assets.buttonRows[26].altMotion, at: CGPoint(x: 770, y: 570), in: g, assets: assets)
    }

    /// 3-irisan: atas 15, bawah 15, tengah diregangkan (motion 19/20/21 normal; 22/23/24 saat kursor di atasnya).
    static func drawBlockBackground(_ r: CGRect, cursor: Bool, in g: CGContext, assets: GameAssets) {
        let base = cursor ? 22 : 19
        guard let t = GameUI.slice(motion: base, assets: assets), let m = GameUI.slice(motion: base + 1, assets: assets), let b = GameUI.slice(motion: base + 2, assets: assets) else {
            g.setFillColor(CGColor(red: 0.2, green: 0.55, blue: 0.5, alpha: 0.8)); g.fill(CGRect(x: r.minX, y: GameUI.H - r.maxY, width: r.width, height: r.height)); return
        }
        g.saveGState(); g.interpolationQuality = .none
        let th = Double(t.height), bh = Double(b.height)
        if r.height > th + bh { GameUI.draw(m, in: CGRect(x: r.minX, y: r.minY + th, width: r.width, height: r.height - th - bh), ctx: g) }
        GameUI.draw(t, in: CGRect(x: r.minX, y: r.minY, width: r.width, height: th), ctx: g)
        GameUI.draw(b, in: CGRect(x: r.minX, y: r.maxY - bh, width: r.width, height: bh), ctx: g)
        g.restoreGState()
    }
}

extension BacklogScreenState {
    /// Mulai di bawah (pesan terbaru).
    public static func opened(entries: [BacklogEntry], assets: GameAssets) -> BacklogScreenState {
        var s = BacklogScreenState(); s.scroll = BacklogUI.maxScroll(BacklogUI.layout(entries, assets: assets)); return s
    }

    public mutating func scroll(by dy: Double, entries: [BacklogEntry], assets: GameAssets) {
        scroll = min(max(0, scroll + dy), BacklogUI.maxScroll(BacklogUI.layout(entries, assets: assets)))
    }

    public mutating func pointerMoved(_ p: CGPoint, entries: [BacklogEntry], assets: GameAssets) {
        hover = BacklogUI.hit(BacklogUI.layout(entries, assets: assets), scroll: scroll, at: p)
    }

    public mutating func pointerDown(_ p: CGPoint, button: PointerButton, entries: [BacklogEntry], assets: GameAssets) -> BacklogAction? {
        if button == .right { return .close }
        guard button == .left else { return nil }
        switch GameUI.hit(BacklogUI.widgets(assets: assets), at: p)?.id {
        case .scrollUp?: scroll(by: -160, entries: entries, assets: assets); return nil
        case .scrollDown?: scroll(by: 160, entries: entries, assets: assets); return nil
        default: break
        }
        let blocks = BacklogUI.layout(entries, assets: assets)
        if let i = BacklogUI.hit(blocks, scroll: scroll, at: p), let v = entries[i].voice { return .playVoice(v) }
        return nil
    }
}
