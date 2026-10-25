import Foundation
import CoreGraphics
import CintaiAkuReader

/// Bar mode auto/skip (`CAutoModeBar`/`CSkipModeBar`; `Interface.spm` 35/36, 370×30 di kanan-bawah (x = 800 − 370, y = 570); tombol `button.dat` 30–32 / 33–35 relatif ke bar):
/// kunci (tampilan tombol saja), keluar dari mode, dan penggeser kecepatan (panjang 175 px, nilai 0…32). Tampak di klip asli selama AUTO: ikon bulat hijau, ✕, dan "Slow … Fast" [V klip; tata letak dari data].
enum ModeBarUI {
    static func origin(skip: Bool, assets: GameAssets) -> CGPoint { CGPoint(x: assets.barX(skip ? .skip : .auto), y: 570) }
    /// Auto 0…32 (`DAT_00632980`); skip 0…8 (`DAT_00632984`, bawaan 8 = paling kanan) [V exe].
    static func maxValue(skip: Bool) -> Double { skip ? 8 : 32 }

    static func ids(skip: Bool) -> (lock: Int, exit: Int, slider: Int) { skip ? (33, 34, 35) : (30, 31, 32) }

    static func draw(skip: Bool, locked: Bool, speed: Int, hover: UIWidgetID?, in g: CGContext, assets: GameAssets) {
        let origin = origin(skip: skip, assets: assets)
        GameUI.draw(motion: skip ? 36 : 35, at: origin, in: g, assets: assets)
        let id = ids(skip: skip)
        let l = assets.buttonRows[id.lock], e = assets.buttonRows[id.exit], s = assets.buttonRows[id.slider]
        GameUI.draw(motion: locked ? l.motion : (l.altMotion >= 0 ? l.altMotion : l.motion), at: CGPoint(x: origin.x + l.x.d, y: origin.y + l.y.d), in: g, assets: assets)
        GameUI.draw(motion: e.motion, at: CGPoint(x: origin.x + e.x.d, y: origin.y + e.y.d), in: g, assets: assets, alpha: hover == .bar(id.exit) ? 1 : 0.92)
        GameUI.draw(motion: s.motion, at: CGPoint(x: origin.x + s.x.d + Double(s.c2) * Double(min(Int(maxValue(skip: skip)), max(0, speed))) / maxValue(skip: skip), y: origin.y + s.y.d), in: g, assets: assets)
    }

    static func widgets(skip: Bool, assets: GameAssets) -> [UIWidget] {
        let id = ids(skip: skip), origin = origin(skip: skip, assets: assets)
        var out: [UIWidget] = []
        for i in [id.lock, id.exit] {
            let r = assets.buttonRows[i]
            if let b = GameUI.bounds(motion: r.motion, at: CGPoint(x: origin.x + r.x.d, y: origin.y + r.y.d), assets: assets) { out.append(UIWidget(id: .bar(i), rect: b, help: r.help)) }
        }
        let s = assets.buttonRows[id.slider]
        out.append(UIWidget(id: .slider(id.slider), rect: CGRect(x: origin.x + s.x.d - 9, y: origin.y + s.y.d - 9, width: Double(s.c2) + 18, height: 18), help: s.help))
        return out
    }

    /// Nilai 0…32 untuk x layar `px` pada penggeser.
    static func value(at px: Double, skip: Bool, assets: GameAssets) -> Int {
        let s = assets.buttonRows[ids(skip: skip).slider]
        let f = min(1, max(0, (px - (origin(skip: skip, assets: assets).x + s.x.d)) / Double(s.c2)))
        return Int((f * maxValue(skip: skip)).rounded())
    }
}
