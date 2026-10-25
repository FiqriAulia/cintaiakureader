import Foundation
import CoreGraphics

/// Peluncur adegan Majikoi S: daftar 187 peristiwa dari `event.dat` (kolom 1 = tanggal, kolom 4/5 = skrip/entri), 12 baris per halaman, tombol ◀ ▶ dan ketuk baris untuk memulai adegan.
/// Menggantikan menu judul S (yang memakai `System.bin` S dan puluhan fungsi objek yang belum dipetakan) sampai menu asli ditiru.
public struct SceneLauncherState: Equatable {
    public var page = 0
    public var hover: SceneLauncherUI.Target?
    public init(page: Int = 0) { self.page = page }
}

public enum SceneLauncherUI {
    public enum Target: Hashable { case row(Int), prev, next }
    public static let perPage = 12
    static let listTop = 78.0, rowH = 36.0, left = 60.0, width = 680.0

    public static func pageCount(_ assets: GameAssets) -> Int { max(1, (assets.eventRows.count + perPage - 1) / perPage) }

    /// Indeks baris `event.dat` pada posisi `slot` (0..<perPage) di halaman `page`; nil di luar daftar.
    public static func index(page: Int, slot: Int, assets: GameAssets) -> Int? {
        let i = page * perPage + slot
        return i >= 0 && i < assets.eventRows.count ? i : nil
    }

    public static func rowRect(_ slot: Int) -> CGRect { CGRect(x: left, y: listTop + Double(slot) * rowH, width: width, height: rowH - 4) }
    public static let prevRect = CGRect(x: 60, y: 540, width: 110, height: 36), nextRect = CGRect(x: 630, y: 540, width: 110, height: 36)

    public static func hit(_ p: CGPoint, state: SceneLauncherState, assets: GameAssets) -> Target? {
        if prevRect.contains(p), state.page > 0 { return .prev }
        if nextRect.contains(p), state.page < pageCount(assets) - 1 { return .next }
        for slot in 0..<perPage where rowRect(slot).contains(p) { if let i = index(page: state.page, slot: slot, assets: assets) { return .row(i) } }
        return nil
    }

    static func title(_ i: Int, assets: GameAssets) -> String {
        let t = assets.eventTitles.indices.contains(i) ? assets.eventTitles[i] : ""
        let script = assets.eventRows[i].script.replacingOccurrences(of: ".bin", with: "", options: [.caseInsensitive, .anchored, .backwards])
        return (t.isEmpty ? "" : t + "   ") + script
    }

    static func draw(_ s: SceneLauncherState, assets: GameAssets, in g: CGContext) {
        let top = CGColor(red: 0.07, green: 0.1, blue: 0.2, alpha: 1), bottom = CGColor(red: 0.02, green: 0.03, blue: 0.08, alpha: 1)
        if let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top, bottom] as CFArray, locations: [0, 1]) {
            g.drawLinearGradient(grad, start: CGPoint(x: 0, y: GameUI.H), end: .zero, options: [])
        }
        GameUI.text("MAJIKOI S — SCENES", x: GameUI.W / 2, top: 22, size: 34, align: .center, in: g, assets: assets, gradient: GameUI.cream, outline: CGColor(gray: 0, alpha: 1))
        let total = assets.eventRows.count
        GameUI.text("\(s.page * perPage + 1)–\(min(total, (s.page + 1) * perPage)) / \(total)", x: GameUI.W / 2, top: 553, size: 20, align: .center, in: g, assets: assets, gradient: GameUI.cream)
        for slot in 0..<perPage {
            guard let i = index(page: s.page, slot: slot, assets: assets) else { continue }
            let r = rowRect(slot), hot = s.hover == .row(i)
            g.setFillColor(CGColor(red: hot ? 0.3 : 0.14, green: hot ? 0.45 : 0.2, blue: hot ? 0.7 : 0.34, alpha: hot ? 0.95 : 0.7))
            g.fill(CGRect(x: r.minX, y: GameUI.H - r.maxY, width: r.width, height: r.height))
            g.setStrokeColor(CGColor(red: 0.5, green: 0.7, blue: 0.95, alpha: 0.6)); g.setLineWidth(1)
            g.stroke(CGRect(x: r.minX + 0.5, y: GameUI.H - r.maxY + 0.5, width: r.width - 1, height: r.height - 1))
            GameUI.text(title(i, assets: assets), x: r.minX + 14, top: r.minY + 5, size: 22, in: g, assets: assets, gradient: hot ? GameUI.yellow : GameUI.cream, maxWidth: r.width - 28)
        }
        for (t, rect, label, enabled) in [(Target.prev, prevRect, "◀ PREV", s.page > 0), (Target.next, nextRect, "NEXT ▶", s.page < pageCount(assets) - 1)] where enabled {
            let hot = s.hover == t
            g.setFillColor(CGColor(red: hot ? 0.3 : 0.16, green: hot ? 0.45 : 0.24, blue: hot ? 0.7 : 0.4, alpha: 0.9))
            g.fill(CGRect(x: rect.minX, y: GameUI.H - rect.maxY, width: rect.width, height: rect.height))
            GameUI.text(label, x: rect.midX, top: rect.minY + 6, size: 22, align: .center, in: g, assets: assets, gradient: GameUI.cream)
        }
    }
}
