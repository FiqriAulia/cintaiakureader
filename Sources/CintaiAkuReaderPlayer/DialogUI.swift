import Foundation
import CoreGraphics
import CintaiAkuReader

/// Jendela konfirmasi (`CCheckWindow`; `CheckWindow01…10.png` 440×120, tombol Ya/Tidak `CheckWindowButton.png` 215×45, kotak "Do not ask next time"; `Interface.spm` 161…165 [V]).
/// Kesepuluh jenis = sepuluh opsi konfirmasi Config 96…117 (urutan K). Letak: jendela di (185, 244) (diukur dari klip asli: tepi pita 186/613 × 245; tombol/judul/kotak sejajar) [V klip].
public struct ConfirmDialog: Equatable {
    public var kind: Int                 // 1…10 = opsi konfirmasi Config; 11 = tombol Default Config (selalu ditanya)
    public var detail: String
    public var dontAsk = false
    public var action: SaveAction
    public var hover: UIWidgetID?
    public init(kind: Int, detail: String, action: SaveAction) { self.kind = kind; self.detail = detail; self.action = action }

    public static let names = ["save", "load", "quicksave", "quickload", "move", "delete", "skip to next choice", "return to previous choice", "return to title", "end game", "reset settings"]
    /// Nomor berkas `CheckWindow%02d.png` per jenis (urutan `names`). Gambar yang ada di arsip: 01 "Save?", 02 "Load?", 03 "Move saved data?", 05 "Delete saved data?",
    /// 06 "Jump to previous choice?", 07 "Jump to next choice?", 08 "Return to title?", 10 "Okay?" (04 dan 09 tidak ada) [V]; quicksave/quickload memakai 01/02 dan keluar memakai 10 [D].
    public static let imageNumber = [1, 2, 1, 2, 3, 5, 7, 6, 8, 10, 10]
    public var imageName: String { String(format: "CheckWindow%02d.png", Self.imageNumber[kind - 1]) }
}

enum DialogUI {
    static let origin = CGPoint(x: 185, y: 244), size = CGSize(width: 440, height: 120)
    /// Tombol Ya/Tidak (215×45 berpusat di jangkar, tengahnya transparan) terletak di pita biru jendela (y 35…80 pada gambar 440×120; dua tombol = 430 px) [D].
    static let yesCenter = CGPoint(x: 185 + 5 + 107.5, y: 244 + 57), noCenter = CGPoint(x: 185 + 5 + 215 + 107.5, y: 244 + 57)
    static let checkCenter = CGPoint(x: 185 + 183, y: 244 + 96)

    static func draw(_ d: ConfirmDialog, in g: CGContext, assets: GameAssets) {
        // klip asli: tidak ada peredupan tambahan di belakang jendela konfirmasi
        if let img = assets.image(d.imageName) { GameUI.draw(img, in: CGRect(origin: origin, size: size), ctx: g) }
        GameUI.draw(motion: 161, at: yesCenter, in: g, assets: assets, alpha: d.hover == .dialogYes ? 1 : 0.85)
        GameUI.draw(motion: 162, at: noCenter, in: g, assets: assets, alpha: d.hover == .dialogNo ? 1 : 0.85)
        if d.hover == .dialogCheck { GameUI.draw(motion: 165, at: CGPoint(x: checkCenter.x + 95, y: checkCenter.y), in: g, assets: assets) }
        GameUI.draw(motion: d.dontAsk ? 163 : 164, at: checkCenter, in: g, assets: assets)
    }

    static func widgets(assets: GameAssets) -> [UIWidget] {
        var w: [UIWidget] = []
        if let r = GameUI.bounds(motion: 161, at: yesCenter, assets: assets) { w.append(UIWidget(id: .dialogYes, rect: r)) }
        if let r = GameUI.bounds(motion: 162, at: noCenter, assets: assets) { w.append(UIWidget(id: .dialogNo, rect: r)) }
        w.append(UIWidget(id: .dialogCheck, rect: CGRect(x: checkCenter.x - 12, y: checkCenter.y - 12, width: 215, height: 24)))
        return w
    }
}
