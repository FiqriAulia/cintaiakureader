import Foundation
import CoreGraphics
import CintaiAkuReader

/// Layar uji efek ("Effect Lab"): memperagakan fungsi sprite game di iPad/Mac memakai mesin dan penggambar yang sama dengan permainan, tanpa menyentuh permainan yang sedang berjalan
/// (mesin terpisah, tanpa suara). Dibuka dari layar Konfigurasi (kotak kecil kanan-atas). Setiap tombol memanggil fungsi skrip nyata (`0x120`, `0x122`, `0x123`, `0x127`, `0x12b`, `0x12e`, `0x13a`)
/// dengan argumen yang sama seperti di skrip cerita, jadi yang tampak = yang dilihat pemain di adegan.
@MainActor public final class EffectLab {
    public enum Action: Hashable {
        case nextSprite, nextLayer, nextBackground, show, hide, swap, reset
        case roll(Int), yaw(Int), pitch(Int), spin, zero
        case alpha(Int), kind(Int, Int)
        case jolt, hop, slide
        case zoom, pan, spinScene, haze, dizzy, blurOff
        case back
    }
    public struct Button: Equatable { public var action: Action; public var label: String; public var rect: CGRect }

    /// Sprite contoh (id `stand.dat` yang dipakai skrip Mayo) dan latar contoh (indeks latar `scene.dat`; 755 = ruang kelas `BG020002`).
    static let sprites: [(name: String, id: Int)] = [("Takuya", 13713), ("Kazuko", 2751), ("Mayo", 11734), ("Suguru", 14203), ("Gakuto", 13281), ("Shouichi", 12914)]
    static let backgrounds = [755, 753, 729, 731, 737, 743, 747, 715, 718]       // ruang kelas, …, hitam, putih (hitam/putih memperjelas rotasi)
    static let layers = [57, 53, 54]

    public private(set) var engine: PlayerEngine
    let assets: GameAssets
    var vm: ScriptInterpreter?
    public private(set) var layer = 57
    public private(set) var spriteIndex = 0
    public private(set) var bgIndex = 0
    public private(set) var roll = 0, yaw = 0, pitch = 0
    public private(set) var last = "—"
    public var hover: Action?
    /// Ketuk di luar tombol menyembunyikan/menampilkan panel tombol (kaki sprite = pivot rotasi tertutup panel bawah).
    public var panelHidden = false

    public init(assets: GameAssets) {
        self.assets = assets
        engine = PlayerEngine(assets: assets, audio: NullAudio())
        build()
    }

    /// Mesin baru dengan latar dan satu sprite di `layer`.
    func build() {
        engine = PlayerEngine(assets: assets, audio: NullAudio())
        engine.realtime = true
        if let s = assets.script(named: "System.bin") {
            _ = engine.start(script: "System.bin", entry: 0)
            vm = ScriptInterpreter(script: s.file, code: s.code)
        }
        roll = 0; yaw = 0; pitch = 0; last = "—"
        call(0xae, [Self.backgrounds[bgIndex], 0, 100, 100, 100])
        engine.scene.hidden = false
        showSprite()
        engine.advance(frames: 30)            // fade-in selesai
    }

    /// Panggil fungsi skrip nyata; semua tanpa menunggu (a4/tunggu = 1 atau 0 menurut fungsinya) supaya tidak mengubah status skrip.
    func call(_ f: Int, _ args: [Int]) {
        guard let vm else { return }
        _ = engine.call(function: f, args: args.map { Int32($0) }, flags: [Int32](repeating: 0, count: args.count), interpreter: vm)
    }

    func showSprite() {
        call(0x120, [layer, Self.sprites[spriteIndex].id, 0, 20, 1, 0, 100, 100, 100])
    }

    public var sprite: SpriteState? { engine.scene.sprites[layer] }
    public var spriteName: String { Self.sprites[spriteIndex].name }
    public var backgroundFile: String { assets.resolver.background(Self.backgrounds[bgIndex])?.entry.file ?? "?" }

    // MARK: aksi

    public func perform(_ a: Action) {
        func note(_ s: String) { last = s }
        switch a {
        case .nextSprite:
            spriteIndex = (spriteIndex + 1) % Self.sprites.count
            showSprite(); note("0x120(\(layer), \(Self.sprites[spriteIndex].id)) — ganti gambar = crossfade")
        case .nextLayer:
            let old = layer
            layer = Self.layers[(Self.layers.firstIndex(of: layer).map { $0 + 1 } ?? 0) % Self.layers.count]
            call(0x126, [old, 0]); roll = 0; yaw = 0; pitch = 0
            showSprite(); note("layer \(old) → \(layer)")
        case .nextBackground:
            bgIndex = (bgIndex + 1) % Self.backgrounds.count
            call(0xae, [Self.backgrounds[bgIndex], 0, 100, 100, 100]); note("latar \(backgroundFile)")
        case .show: showSprite(); note("0x120(\(layer), \(Self.sprites[spriteIndex].id), …, fade 20)")
        case .hide: call(0x122, [layer, 0, 20, 1]); roll = 0; yaw = 0; pitch = 0; note("0x122(\(layer), 0, 20) — memudar lalu hilang")
        case .swap:
            let other = layer == 57 ? 53 : 57
            call(0x120, [other, Self.sprites[(spriteIndex + 1) % Self.sprites.count].id, 0, 20, 1, 0, 100, 100, 100])
            engine.advance(frames: 14)
            call(0x123, [layer, other, 50, 1]); note("0x123(\(layer), \(other), 50) — tukar layer")
        case .reset: build()
        case .roll(let v): roll = v; call(0x12b, [layer, 50, roll, 0, 0]); note("0x12b(\(layer), 50, \(roll)) — roll, pivot = jangkar")
        case .yaw(let v): yaw = v; call(0x12e, [layer, 50, yaw, pitch, 0, 0]); note("0x12e(\(layer), 50, \(yaw), \(pitch)) — yaw")
        case .pitch(let v): pitch = v; call(0x12e, [layer, 50, yaw, pitch, 0, 0]); note("0x12e(\(layer), 50, \(yaw), \(pitch)) — pitch")
        case .spin: yaw += 360; call(0x12e, [layer, 100, yaw, pitch, 0, 0]); note("0x12e(\(layer), 100, \(yaw)) — putar 360°")
        case .zero:
            roll = 0; yaw = 0; pitch = 0
            engine.tweens.removeAll { switch $0.target { case .spriteRoll, .spriteYaw, .spritePitch: return true; default: return false } }
            engine.scene.sprites[layer]?.roll = 0; engine.scene.sprites[layer]?.yaw = 0; engine.scene.sprites[layer]?.pitch = 0
            note("rotasi dinolkan")
        case .alpha(let v): call(0x13a, [layer, 20, 3, v, 0, 0]); note("0x13a(\(layer), 20, jenis 3 = alfa, \(v)%)")
        case .kind(let k, let v):
            call(0x13a, [layer, 20, k, v, 0, 0])
            note("0x13a(\(layer), 20, jenis \(k), \(v)) — jenis \(k) \(k == 3 ? "= alfa" : "belum punya tampilan (mode blit exe 0x\(String([0, 0x10, 0x20, 0x80, 0x100, 0x200, 0x100000][min(k, 6)], radix: 16)))")")
        case .zoom:
            call(0xff, [50, 200, 200, 400, 300, 0]); note("0xff(50, 200%, 200%, pusat (400,300)) — zoom adegan [dugaan tampilan]")
        case .pan:
            call(0x105, [50, -150, 0, 0]); note("0x105(50, dx −150, dy 0) — kamera ke kiri, isi bergeser ke kanan [arah dari geometri pembuka]")
        case .spinScene:
            call(0x101, [50, 0, 180, 0]); note("0x101(50, yaw 0, pitch 180) — adegan terbalik atas-bawah [sumbu dari teks adegan Kosugi]")
        case .haze:
            call(0xf6, [50, 8, 8, 8, 0]); note("0xf6(50, amplitudo 8/8 px, 8 gelombang) — fatamorgana panas (musim panas, aura Yukie) [dugaan tampilan]")
        case .dizzy:
            call(0xf6, [50, 50, 50, 10, 0]); note("0xf6(50, amplitudo 50/50 px, 10 gelombang) — pusing/berdenging [dugaan tampilan]")
        case .blurOff:
            call(0xff, [30, 100, 100, 400, 300, 0]); call(0x105, [30, 0, 0, 0]); call(0x101, [30, 0, 0, 0]); call(0x102, [30, 0, 0]); note("zoom/geser/putar/gelombang dikembalikan")
        case .jolt:
            call(0x127, [layer, 0x2000A, -10, 0, 1, 0]); call(0x127, [layer, 20, 10, 0, 1, 0]); call(0x127, [layer, 0x1000A, 0, 0, 1, 0])
            note("0x127 ×3 berantrean: −10 (perlambatan) → +10 (linear) → 0 (percepatan)")
        case .hop:
            call(0x127, [layer, 0x2000F, 0, 8, 1, 0]); call(0x127, [layer, 0x1000F, 0, 0, 1, 0]); note("0x127 ×2: loncat +8 lalu kembali")
        case .slide:
            call(0x127, [layer, 50, 200, 0, 0, 0]); call(0x127, [layer, 50, 0, 0, 1, 0]); note("0x127(\(layer), 50, +200) lalu kembali (antre)")
        case .back: break
        }
    }

    // MARK: tata letak tombol (kanvas 800×600, sumbu y ke bawah)

    public static let backRect = CGRect(x: 690, y: 6, width: 104, height: 26)

    public static let buttons: [Button] = {
        var out: [Button] = []
        func row(_ y: Double, _ items: [(Action, String)], width w: Double = 94, gap: Double = 5) {
            for (i, it) in items.enumerated() { out.append(Button(action: it.0, label: it.1, rect: CGRect(x: 8 + Double(i) * (w + gap), y: y, width: w, height: 28))) }
        }
        row(428, [(.nextSprite, "SPRITE >"), (.nextLayer, "LAYER >"), (.nextBackground, "LATAR >"), (.show, "TAMPIL"), (.hide, "HILANG"), (.swap, "TUKAR"), (.reset, "ULANG")])
        row(458, [(.roll(-30), "ROLL -30"), (.roll(30), "ROLL +30"), (.yaw(60), "YAW 60"), (.yaw(180), "YAW 180"), (.pitch(40), "PITCH 40"), (.pitch(180), "PITCH 180"), (.spin, "PUTAR 360"), (.zero, "NOL")])
        row(488, [(.alpha(0), "0x13A ALFA 0"), (.alpha(100), "ALFA 100"), (.alpha(50), "ALFA 50"), (.kind(6, 0), "JENIS 6 =0"), (.kind(6, 100), "JENIS 6 =100"), (.kind(2, 100), "JENIS 2"), (.kind(4, 100), "JENIS 4")], width: 100)
        row(518, [(.jolt, "LONCAT 127"), (.hop, "HOP 127"), (.slide, "GESER 127")])
        row(548, [(.zoom, "ZOOM 0xFF"), (.pan, "GESER 0x105"), (.spinScene, "PUTAR 0x101"), (.haze, "HAZE 0xF6"), (.dizzy, "PUSING 0xF6"), (.blurOff, "ADEGAN NOL")], width: 122)
        out.append(Button(action: .back, label: "KEMBALI", rect: backRect))
        return out
    }()

    public func hit(_ p: CGPoint) -> Action? { Self.buttons.first { $0.rect.contains(p) && (!panelHidden || $0.action == .back) }?.action }

    /// Teks keadaan (tiga baris) untuk pembacaan di layar.
    public var readout: [String] {
        let s = sprite
        let a1 = "LAYER \(layer)  SPRITE \(spriteName)  LATAR \(backgroundFile)"
        guard let s else { return [a1, "(tidak ada sprite di layer ini)", "terakhir: \(last)"] }
        let a2 = String(format: "roll %.0f  yaw %.0f  pitch %.0f   alfa %.2f%@   offset (%d,%d)  geser (%.0f,%.0f)", s.roll, s.yaw, s.pitch, s.alpha, s.crossFrom != nil ? String(format: "  silang %.2f", s.crossAlpha) : "", s.offsetX, s.offsetY, s.slideDX, s.slideDY)
        return [a1, a2, "terakhir: \(last)"]
    }
}

/// Penggambaran Effect Lab dan kotak masuknya di layar Konfigurasi.
@MainActor enum EffectLabUI {
    /// Kotak kecil kanan-atas layar Konfigurasi yang membuka Effect Lab.
    static let entryRect = CGRect(x: 612, y: 5, width: 142, height: 24)

    static func drawEntry(in g: CGContext, assets: GameAssets) {
        GameUI.helpChip(entryRect, in: g, assets: assets)
        GameUI.text("EFFECT LAB", x: entryRect.midX, top: entryRect.minY + 3, size: 15, align: .center, in: g, assets: assets, gradient: GameUI.helpText)
    }

    private static func rr(_ r: CGRect, fill: CGColor, stroke: CGColor? = nil, in g: CGContext) {
        let cg = CGRect(x: r.minX, y: GameUI.H - r.maxY, width: r.width, height: r.height)
        let path = CGPath(roundedRect: cg, cornerWidth: 5, cornerHeight: 5, transform: nil)
        g.setFillColor(fill); g.addPath(path); g.fillPath()
        if let stroke { g.setStrokeColor(stroke); g.setLineWidth(1); g.addPath(path); g.strokePath() }
    }

    static func draw(_ lab: EffectLab, assets: GameAssets, in g: CGContext) {
        if let img = SceneRenderer.composite(lab.engine.scene, assets: assets, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)) {
            g.draw(img, in: CGRect(x: 0, y: 0, width: GameUI.W, height: GameUI.H))
        }
        // panel bacaan atas dan panel tombol bawah (tembus supaya sprite tetap terlihat)
        rr(CGRect(x: 4, y: 4, width: 680, height: 62), fill: CGColor(red: 0, green: 0.05, blue: 0.08, alpha: 0.62), in: g)
        if !lab.panelHidden { rr(CGRect(x: 4, y: 422, width: 792, height: 176), fill: CGColor(red: 0, green: 0.05, blue: 0.08, alpha: 0.7), in: g) }
        GameUI.text("EFFECT LAB", x: 12, top: 5, size: 15, in: g, assets: assets, gradient: GameUI.helpText)
        for (i, line) in lab.readout.enumerated() {
            GameUI.text(line, x: 12, top: 22 + Double(i) * 14, size: 12, in: g, assets: assets, gradient: GameUI.cream, maxWidth: 660)
        }
        for b in EffectLab.buttons where !lab.panelHidden || b.action == .back {
            let hot = lab.hover == b.action
            rr(b.rect, fill: hot ? CGColor(red: 0.12, green: 0.5, blue: 0.55, alpha: 0.95) : CGColor(red: 0.04, green: 0.22, blue: 0.27, alpha: 0.92), stroke: CGColor(red: 0.5, green: 0.9, blue: 0.92, alpha: 0.9), in: g)
            GameUI.text(b.label, x: b.rect.midX, top: b.rect.minY + 5, size: 13, align: .center, in: g, assets: assets, gradient: GameUI.cream, maxWidth: b.rect.width - 6)
        }
        GameUI.text(lab.panelHidden ? "Ketuk layar = tampilkan tombol · klik kanan / ESC = kembali" : "Ketuk tombol untuk memutar efek · ketuk layar = sembunyikan panel · ESC = kembali", x: 400, top: 582, size: 11, align: .center, in: g, assets: assets, gradient: GameUI.cream)
    }
}
