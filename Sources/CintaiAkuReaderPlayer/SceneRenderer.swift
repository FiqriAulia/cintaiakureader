import Foundation
import CoreGraphics
import CoreText
import CintaiAkuReader

/// Komposit kanvas native 800×600 (CoreGraphics + CoreText; sama dipakai UI dan uji PNG). Urutan lapisan: latar, sprite (menurut nomor layer
/// naik; urutan z sebenarnya belum diketahui; sprite variant ≠ 0 digambar dari geometri .spm: badan + bagian), gambar berkas, jendela pesan. Tanpa animasi transisi.
public enum SceneRenderer {
    public static let width = 800, height = 600

    public struct Options {
        public var labels = true          // label "posisi belum diketahui" pada sprite
        public var message = true
        /// Ikon bunga di kanan-bawah jendela pesan (`messageicon.png`): tampil saat menunggu klik (DUGAAN: kapan tampil belum diverifikasi).
        public var waitIcon = true
        /// Bar kontrol di bawah layar (`controlbar.png` + tombol dari `button.dat`; §15.6). Posisi dari data exe; tampil/sembunyi adalah dugaan.
        public var toolbar = false
        /// Bar kontrol meluncur dari bawah: geser ke bawah (px, 0 = penuh terlihat) dan keadaan kunci (tombol 3: gerakan 99 terkunci / 100 tidak) [K].
        public var toolbarOffset = 0.0, toolbarLocked = false
        /// Opsi exe `DAT_0063294c` (nilai awal 1 di `FUN_00407fd0`; mungkin diubah berkas konfigurasi yang tidak dibaca di sini). Bila 1, `0x157` dengan a0 ≠ 0
        /// memakai gerakan `Interface.spm` 1 ("メッセージウィンドウ（シンプル表示）") (wajah tetap digambar); bila 0, gaya apa pun tampil seperti normal.
        public var simpleWindow = true
        /// Layer `0x44` dengan a4 tanpa bit 4 digambar dengan hitam murni transparan (pembacaan kode exe, §18.3). Pengguna melaporkan kartu teks (CALL 315) "hitam di belakang":
        /// itu dijelaskan oleh `0xb2` (latar memudar ke hitam sebelum kartu, §20) — di atas latar hitam, kartu opak dan kartu transparan tampak sama.
        public var keyImageLayers = true
        /// Garis di bawah tiap baris teks (opsi Config 125/126 "Draw line rules under text").
        public var lines = true
        /// Layer tombol menu `0xab` yang sedang ditunjuk/disentuh: digambar lebih besar dan lebih putih (video asli: TUTORIAL/CONFIG membesar ±12 % dan memutih saat kursor di atasnya) [D angka].
        public var hoverLayer: Int?
        /// Majikoi S layar tanggal lahir: kerudung putih 30 % + garis `Interlace.png` 55 % di atas seluruh adegan (klip asli: hitam di luar panel tampil abu-abu bergaris) [D dari regresi piksel klip: 0,6·gambar + 50]
        public var veil = false
        /// Jam game (frame) untuk animasi berputar (`ImageState.loopMotion`).
        public var frameCount = 0
        /// Warna teks per kelompok (`FontColor.dat`; 0…16 per kanal) dari Config; kosong = nilai awal `FontColor.dat`.
        public var fontColors: [Int: [Int]] = [:]
        /// Keburaman jendela pesan 0…1 = opsi Config 150 / 32 (`FUN_00468a40`: alfa jendela × `DAT_0063298c` / 32) [V exe].
        public var windowAlpha = 1.0
        /// Fade buka/tutup jendela pesan 0…1 (kecepatan jendela, opsi 94) dikalikan ke alfa panel; `ghostWindow` = jendela sudah ditutup skrip tetapi panel masih memudar keluar (`ghostSimple` = gaya sederhana).
        public var windowFade = 1.0, ghostWindow = false, ghostSimple = false
        /// Gradasi/tebal/tepi/bayangan teks pesan (opsi Config 137–149).
        public var glyphStyle = GlyphStyle.standard
        /// Ikon tunggu pesan: bingkai 0…9 (tiap 4 frame permainan) dan apakah pesan sudah pernah dibaca (ikon abu-abu).
        public var iconPhase = 0, messageRead = false
        /// Alfa ikon tunggu 0…1 (`CModeIcon`: naik/turun 0x20 per frame dari 0x100).
        public var iconAlpha = 1.0
        /// Indeks font pesan di `GameAssets.fontChoices` (opsi Config 135/136).
        public var fontChoice = 0
        public init(labels: Bool = true, message: Bool = true, waitIcon: Bool = true, toolbar: Bool = false, simpleWindow: Bool = true, keyImageLayers: Bool = true, lines: Bool = true, toolbarOffset: Double = 0, toolbarLocked: Bool = false, fontColors: [Int: [Int]] = [:], windowAlpha: Double = 1, glyphStyle: GlyphStyle = .standard, iconPhase: Int = 0, messageRead: Bool = false, fontChoice: Int = 0, iconAlpha: Double = 1, windowFade: Double = 1, ghostWindow: Bool = false, ghostSimple: Bool = false) {
            self.fontColors = fontColors; self.windowAlpha = windowAlpha; self.glyphStyle = glyphStyle; self.iconPhase = iconPhase; self.messageRead = messageRead; self.fontChoice = fontChoice; self.iconAlpha = iconAlpha; self.windowFade = windowFade; self.ghostWindow = ghostWindow; self.ghostSimple = ghostSimple
            self.toolbarOffset = toolbarOffset; self.toolbarLocked = toolbarLocked
            self.labels = labels; self.message = message; self.waitIcon = waitIcon; self.toolbar = toolbar; self.simpleWindow = simpleWindow; self.keyImageLayers = keyImageLayers; self.lines = lines
        }
    }

    public static func composite(_ scene: SceneState, assets: GameAssets, options: Options = Options()) -> CGImage? {
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var baseBlack = false
        switch scene.transitionStyle { case .scroll, .scrollCross, .turn: baseBlack = scene.overlayAlpha > 0 || scene.crossAlpha > 0; default: break }     // area terbuka oleh gulir = hitam (klip asli)
        // dasar adegan = hitam murni seperti permukaan exe sebelum latar pertama (sebelumnya biru tua (14,15,26) sebagai penanda pengembang → layar "biru" setelah klik Start) [V laporan pemakai + klip]
        _ = baseBlack
        g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        g.fill(CGRect(x: 0, y: 0, width: width, height: height))
        g.interpolationQuality = .high
        // getar layar (`0xf5`/`0x5b`): SELURUH adegan (latar, sprite, gambar, jendela pesan) bergeser; bar kontrol/UI sistem tidak [V pengguna: "semua bergetar"]
        g.saveGState(); g.translateBy(x: scene.screenShakeX, y: -scene.screenShakeY)

        // Transisi masuk: adegan lama penuh di bawah, adegan baru di atasnya dengan alfa (1 − crossAlpha); gaya bertopeng/gulir (§25).
        if scene.crossAlpha > 0, let from = scene.crossFrom {
            let q = scene.crossAlpha
            if case .scrollCross(let enter, let exit) = scene.transitionStyle {
                // CScrollCrossFade (`FUN_00497330`): adegan lama bergeser keluar ke arah `exit` sambil menggelap; adegan baru bergeser masuk dari arah `enter` sambil memudar masuk [V kode; kurva linear D]
                let t = 1 - q, vo = TransitionStyle.scrollVector(exit), vn = TransitionStyle.scrollVector(enter)
                drawWorld(from.scene, in: g, assets: assets, options: options, offset: CGSize(width: CGFloat(vo.dx * Double(width) * t), height: CGFloat(-vo.dy * Double(height) * t)))
                g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: CGFloat(t))); g.fill(CGRect(x: 0, y: 0, width: width, height: height))
                g.saveGState(); g.beginTransparencyLayer(auxiliaryInfo: nil); g.setAlpha(CGFloat(t))
                drawWorld(scene, in: g, assets: assets, options: options, offset: CGSize(width: CGFloat(vn.dx * Double(width) * q), height: CGFloat(-vn.dy * Double(height) * q)))
                g.endTransparencyLayer(); g.restoreGState()
            } else if isPixelMasked(scene.transitionStyle, assets: assets) {
                drawWorld(scene, in: g, assets: assets, options: options)
                if from.rendered == nil { from.rendered = worldImage(from.scene, assets: assets, options: options) }
                if let old = from.rendered, let mask = coverImage(style: scene.transitionStyle, q: q, reveal: true, white: false, assets: assets) {
                    // adegan lama × alfa penutup: lapisan transparan + `destinationIn` (dikerjakan CoreGraphics, bukan gelung piksel)
                    let full = CGRect(x: 0, y: 0, width: width, height: height)
                    g.saveGState(); g.beginTransparencyLayer(auxiliaryInfo: nil)
                    g.draw(old, in: full)
                    g.setBlendMode(.destinationIn); g.draw(mask, in: full)
                    g.endTransparencyLayer(); g.restoreGState()
                }
            } else {
                drawWorld(from.scene, in: g, assets: assets, options: options)
                g.saveGState(); g.beginTransparencyLayer(auxiliaryInfo: nil); g.setAlpha(CGFloat(max(0, 1 - q)))
                drawWorld(scene, in: g, assets: assets, options: options, offset: scrollOffset(scene.transitionStyle, q: q))
                g.endTransparencyLayer(); g.restoreGState()
            }
        } else if case .turn(let axis) = scene.transitionStyle, scene.overlayAlpha > 0, scene.overlayAlpha < 1 {
            // CTurnFade: adegan diputar hingga 90° (skala cos terhadap pusat layar) lalu digelapkan/diputihkan sebesar `overlayAlpha` (sudut = 90°·q; q = penutup) [V struktur kode; kurva linear D]
            var open = scene; open.overlayAlpha = 0
            let q = scene.overlayAlpha, c = CGFloat(cos(q * .pi / 2))
            if let w = worldImage(open, assets: assets, options: options) {
                g.saveGState()
                g.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
                g.scaleBy(x: axis == 0 ? c : 1, y: axis == 1 ? c : 1)
                g.translateBy(x: -CGFloat(width) / 2, y: -CGFloat(height) / 2)
                g.draw(w, in: CGRect(x: 0, y: 0, width: width, height: height))
                g.restoreGState()
            }
            let col: CGFloat = scene.hiddenWhite ? 1 : 0
            g.setFillColor(CGColor(red: col, green: col, blue: col, alpha: CGFloat(q))); g.fill(CGRect(x: 0, y: 0, width: width, height: height))
        } else if case .mosaic = scene.transitionStyle, scene.overlayAlpha > 0, scene.overlayAlpha < 1 {
            // CMosaicFade: adegan dipikselkan (blok 1 + 64·q px; q = penutup 0…1) lalu digelapkan/diputihkan sebesar `overlayAlpha`
            var open = scene; open.overlayAlpha = 0
            let q = scene.overlayAlpha
            if let w = worldImage(open, assets: assets, options: options), let m = pixelate(w, block: 1 + 64 * q) { g.draw(m, in: CGRect(x: 0, y: 0, width: width, height: height)) }
            let c: CGFloat = scene.hiddenWhite ? 1 : 0
            g.setFillColor(CGColor(red: c, green: c, blue: c, alpha: CGFloat(q))); g.fill(CGRect(x: 0, y: 0, width: width, height: height))
        } else if case .wave(let amp, let freq) = scene.transitionStyle, scene.overlayAlpha > 0, scene.overlayAlpha < 1 {
            // CWaveFade: adegan (tanpa penutup) dibelokkan gelombang, lalu ditutup warna sebesar `overlayAlpha`
            var open = scene; open.overlayAlpha = 0
            let world = worldImage(open, assets: assets, options: options)
            let q = scene.overlayAlpha
            let linear = Int((256 * q).rounded()), t = scene.hiddenWhite ? linear : 256 - linear            // mode 0/2 (hitam): t = 256(1−q); 1/3 (putih): t = 256q
            // amplitudenya menurun sedikit lebih cepat dari linear terhadap kecerahan: faktor = 256·q^1,25 (galat distorsi ternormalisasi klip asli CALL 829–833: 10,7 / 7,9 / 5,1 / 4,3 / 3,2 / 2,7 / 1,8 / 1,4 / 0,9 pada 0,1…0,9 dtk; model q^1: 7,2 / 12,1 / 7,8 / 4,6 / 4,3 / 6,2 / 2,6 / 1,5 / 1,1; q^1,5: 6,9 / 10,8 / 6,6 / 3,7 / 2,9 / 3,8 / 1,4 / 0,9 / 0,4) [K]
            let factor = Int((256 * WaveEnvelope.gain(q)).rounded())
            if let w = world, let d = waveDistort(w, factor: factor, amp: amp, freq: freq, t: t, white: scene.hiddenWhite) { g.draw(d, in: CGRect(x: 0, y: 0, width: width, height: height)) }
            let c: CGFloat = scene.hiddenWhite ? 1 : 0
            g.setFillColor(CGColor(red: c, green: c, blue: c, alpha: CGFloat(q))); g.fill(CGRect(x: 0, y: 0, width: width, height: height))
        } else if scene.view.isActive {
            drawViewWorld(scene, in: g, assets: assets, options: options)
        } else {
            drawWorld(scene, in: g, assets: assets, options: options, offset: scrollOffset(scene.transitionStyle, q: scene.overlayAlpha))
        }
        if options.veil {
            g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.3)); g.fill(CGRect(x: 0, y: 0, width: width, height: height))
            if let il = assets.image("Interlace.png") { g.saveGState(); g.setAlpha(0.55); g.interpolationQuality = .none; g.draw(il, in: CGRect(x: 0, y: 0, width: width, height: height)); g.restoreGState() }
        }
        if options.message, scene.windowOpen, let m = scene.message {
            drawMessage(m, simple: scene.windowStyle != 0 && options.simpleWindow, in: g, assets: assets, waitIcon: options.waitIcon, lines: options.lines, options: options)
        } else if options.message, options.ghostWindow, options.windowFade > 0 {
            drawPanel(simple: options.ghostSimple, alpha: options.windowAlpha * options.windowFade, in: g, assets: assets)
        }
        g.restoreGState()
        if options.toolbar { drawToolbar(in: g, assets: assets, yOffset: options.toolbarOffset, locked: options.toolbarLocked) }
        return g.makeImage()
    }

    // MARK: efek tingkat adegan (zoom/geser/putar/gaung) dan gaung objek

    /// Gelombang/riak: baris 2 px digeser horizontal `amplitudeX·sin(2π·gelombang·y/tinggi + fase)`, lalu kolom 2 px digeser vertikal `amplitudeY·sin(2π·gelombang·x/lebar + 1,3·fase)`;
    /// fase = 2π·kecepatan·frame/60. Bidang di luar hasil geser transparan. [D bentuk]
    static func waveWarp(_ img: CGImage, _ w: WaveFX, frame: Int) -> CGImage? {
        guard w.isActive, let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return img }
        let W = img.width, H = img.height
        let phase = 2 * Double.pi * w.speed * Double(frame) / 60
        let k = 0.12                                                   // skala amplitudo skrip → piksel [D; permintaan pemain: "kecil aja"; (8, 8, 8) ≈ 1 px, (50, 50, 10) ≈ 6 px]
        func ctx() -> CGContext? { CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) }
        var cur = img
        if w.amplitudeX > 0.05, let c = ctx() {
            c.interpolationQuality = .low
            for y0 in stride(from: 0, to: H, by: 2) {
                let hh = min(2, H - y0)
                guard let strip = cur.cropping(to: CGRect(x: 0, y: y0, width: W, height: hh)) else { continue }
                let dx = k * w.amplitudeX * sin(2 * Double.pi * Double(w.waves) * Double(y0) / Double(H) + phase)
                c.draw(strip, in: CGRect(x: dx, y: Double(H - y0 - hh), width: Double(W), height: Double(hh)))
            }
            if let out = c.makeImage() { cur = out }
        }
        if w.amplitudeY > 0.05, let c = ctx() {
            c.interpolationQuality = .low
            for x0 in stride(from: 0, to: W, by: 2) {
                let ww = min(2, W - x0)
                guard let strip = cur.cropping(to: CGRect(x: x0, y: 0, width: ww, height: H)) else { continue }
                let dy = k * w.amplitudeY * sin(2 * Double.pi * Double(w.waves) * Double(x0) / Double(W) + 1.3 * phase)
                c.draw(strip, in: CGRect(x: Double(x0), y: -dy, width: Double(ww), height: Double(H)))
            }
            if let out = c.makeImage() { cur = out }
        }
        return cur
    }

    /// Bitmap layar transparan untuk satu objek (sprite/gambar) yang akan digelombangkan.
    static func offscreen(_ draw: (CGContext) -> Void) -> CGImage? {
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        draw(c)
        return c.makeImage()
    }

    /// Gambar dunia (latar, gambar, sprite) dengan efek adegan. Zoom dan geser dipasang SEBELUM menggambar (transformasi CTM, seperti objek exe yang diskalakan per objek), supaya bagian gambar
    /// yang tadinya di luar layar (mis. `#BG006.bmp` 1600×1200 di pembuka) ikut terlihat; putaran yaw/pitch berperspektif memproyeksikan hasilnya (bitmap layar) terhadap pusat layar;
    /// gaung menumpuk salinan bergeser beralfa menurun di atas gambar asli.
    static func drawViewWorld(_ scene: SceneState, in g: CGContext, assets: GameAssets, options: Options) {
        let v = scene.view
        let w = Double(width), h = Double(height)
        func world(into ctx: CGContext) {
            ctx.saveGState()
            ctx.translateBy(x: -CGFloat(v.panX), y: CGFloat(v.panY))      // geser kamera: isi bergeser berlawanan arah (CG: y ke atas)
            if v.scaleX != 1 || v.scaleY != 1 {
                let px = CGFloat(v.pivotX), py = CGFloat(h - v.pivotY)
                ctx.translateBy(x: px, y: py); ctx.scaleBy(x: CGFloat(v.scaleX), y: CGFloat(v.scaleY)); ctx.translateBy(x: -px, y: -py)
            }
            drawWorld(scene, in: ctx, assets: assets, options: options)
            ctx.restoreGState()
        }
        if v.yaw == 0, v.pitch == 0, !v.wave.isActive { world(into: g); return }
        // gelombang dan/atau putaran: dunia dirender ke bitmap layar dulu
        guard var img = offscreen({ world(into: $0) }) else { return }
        if v.wave.isActive, let warped = waveWarp(img, v.wave, frame: options.frameCount) {
            g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))       // tepi yang tergeser keluar tetap terisi gambar asli (bukan hitam)
            img = warped
        }
        if v.yaw != 0 || v.pitch != 0 { drawRotatedCell(img, left: 0, top: 0, w: w, h: h, pivot: (w / 2, h / 2), roll: 0, yaw: v.yaw, pitch: v.pitch, in: g) }
        else { g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h)) }
    }

    /// Latar + overlay, sprite, penutup (adegan tersembunyi), gambar berkas. Urutan sprite = layer naik (dugaan).
    static func drawWorld(_ scene: SceneState, in g: CGContext, assets: GameAssets, options: Options, offset: CGSize = .zero) {
        // `offset` (gulir §25) hanya menggeser latar dan sprite; penutup dan gambar berkas tetap
        g.saveGState(); g.translateBy(x: offset.width, y: offset.height)
        if let bg = scene.background, let img = assets.image(bg.file) {
            g.saveGState()
            if bg.scaleX != 1 || bg.scaleY != 1 {
                // zoom latar (0xb0): skala di sekitar titik pusat (CG: y dibalik)
                let px = CGFloat(bg.pivotX), py = CGFloat(height) - CGFloat(bg.pivotY)
                g.translateBy(x: px, y: py); g.scaleBy(x: CGFloat(bg.scaleX), y: CGFloat(bg.scaleY)); g.translateBy(x: -px, y: -py)
            }
            defer { g.restoreGState() }
            g.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
            // Overlay: gambar selisih parsial di (x, y) sudut kiri-atas latar (dugaan-kuat, §13.5).
            if !bg.overlay.isEmpty, let ov = assets.overlayImage(bg.overlay) {
                // latar yang bukan 800×600 digambar menyusut (perilaku fase 5), jadi overlay memakai faktor skala yang sama
                let sx = CGFloat(width) / CGFloat(img.width), sy = CGFloat(height) / CGFloat(img.height)
                let w = CGFloat(ov.width) * sx, h = CGFloat(ov.height) * sy
                g.draw(ov, in: CGRect(x: CGFloat(bg.overlayX) * sx, y: CGFloat(height) - CGFloat(bg.overlayY) * sy - h, width: w, height: h))
            }
            if bg.brightness < 1 {
                // mode gambar 0x10 (FUN_0050e600): dest = src × nilai/256 → hitam sebesar (1 − kecerahan); hanya latar (sprite menyusul di atasnya)
                g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: CGFloat(min(1, max(0, 1 - bg.brightness)))))
                g.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            if bg.whiten > 0 {
                // mode gambar 0x20 (`0xf2`): menuju putih sebesar `whiten`
                g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: CGFloat(min(1, bg.whiten))))
                g.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        // Adegan tertutup (keluar-hitam/putih): SEMUA layer gambar berkas ikut tertutup; hanya animasi `0x45` (tombol menu judul) tetap di atas penutup. Klip asli CALL 641–644: gambar `#BG001` (layer 50)
        // ikut hilang menjadi hitam lewat mosaik; dulu kartu/gambar digambar di atas penutup sehingga latar hitam "tidak hitam" [V klip; perubahan perilaku lama §20].
        let lowAfterCover = false
        g.saveGState(); g.translateBy(x: -offset.width, y: -offset.height)      // gambar berkas tetap diam saat gulir (§25), walau digambar di bawah sprite
        for key in scene.images.keys.sorted() {
            guard !lowAfterCover, let im = scene.images[key], im.alpha > 0, !imageIsAboveSprites(im) else { continue }
            drawImageLayer(im, in: g, assets: assets, options: options)
        }
        g.restoreGState()
        for key in scene.sprites.keys.sorted() {
            guard let sp = scene.sprites[key], sp.alpha > 0 else { continue }
            // Sprite = beberapa sel (badan + mata + mulut …): alfa < 1 harus berlaku pada GABUNGAN sel. Alfa per sel menghitung ganda area mata/mulut yang menimpa badan, sehingga wajah
            // tampak lebih terang/tidak menyatu (adegan sosok samar alfa 0,3 "Yamato/Gakuto/Capt") [V render]. Grup dicampur sekali lewat transparency layer.
            g.saveGState()
            let crossing = sp.crossFrom != nil && sp.crossAlpha > 0
            let grouped = sp.alpha < 1 || crossing
            if grouped { g.setAlpha(CGFloat(sp.alpha)); g.beginTransparencyLayer(auxiliaryInfo: nil); g.setAlpha(1) }
            var rect: CGRect?
            if crossing, let look = sp.crossFrom {
                // crossfade penggantian gambar (`FUN_00421d00`: gambar lama dirender ke permukaan sementara, gambar baru ke layar, lalu yang lama dicampur dengan bobot penghitung 0x100 → 0): hasil =
                // (1 − c)·[latar + baru] + c·[latar + lama] = latar·(1 − A) + (1 − c)·P_baru + c·P_lama dengan P berbobot-alfa (premultiplied) — jumlahkan keduanya di lapisan transparan (plusLighter).
                let c = CGFloat(min(1, max(0, sp.crossAlpha)))
                var old = sp; old.png = look.png; old.variant = look.variant; old.spm = look.spm; old.crossFrom = nil
                var new = sp; new.crossFrom = nil
                g.saveGState(); g.setAlpha(1 - c); g.beginTransparencyLayer(auxiliaryInfo: nil); g.setAlpha(1)
                rect = drawSprite(new, in: g, assets: assets)
                g.endTransparencyLayer(); g.restoreGState()
                g.saveGState(); g.setBlendMode(.plusLighter); g.setAlpha(c); g.beginTransparencyLayer(auxiliaryInfo: nil); g.setAlpha(1); g.setBlendMode(.normal)
                let oldRect = drawSprite(old, in: g, assets: assets)
                g.endTransparencyLayer(); g.restoreGState()
                if rect == nil { rect = oldRect }
            } else if sp.wave.isActive {
                // gelombang sprite (`0x134`): sprite dirender ke bitmap layar lalu digelombangkan
                var plain = sp; plain.wave = WaveFX()
                if let img = offscreen({ _ = drawSprite(plain, in: $0, assets: assets) }), let warped = waveWarp(img, sp.wave, frame: options.frameCount) {
                    g.draw(warped, in: CGRect(x: 0, y: 0, width: width, height: height))
                }
                rect = nil
            } else {
                rect = drawSprite(sp, in: g, assets: assets)
            }
            if grouped { g.endTransparencyLayer() }
            g.restoreGState()
            // Layer di luar tabel standpos (0..86): jangkar tidak diketahui dari tabel; ditandai.
            if let rect, options.labels, sp.layer < 0 || sp.layer >= assets.resolver.tables.standPos.count { label("layer di luar standpos", in: g, at: CGPoint(x: rect.minX + 4, y: rect.minY + 4)) }
        }
        g.restoreGState()
        // objek 9000 = pemudar hitam `0xb1` (Majikoi S) digambar lebih dulu: kartu judul / film di atasnya tetap terlihat saat latar memudar ke hitam [D dari klip asli]
        for key in scene.images.keys.sorted(by: { ($0 == 9000 ? Int.min : $0) < ($1 == 9000 ? Int.min : $1) }) {
            guard let im = scene.images[key], im.alpha > 0, !animationAboveCover(im), imageIsAboveSprites(im) else { continue }
            drawImageLayer(im, in: g, assets: assets, options: options)
        }
        if scene.overlayAlpha > 0 {
            // adegan tersembunyi (`0x6311b8` = 1): isi hitam (`0x632160` = 0) atau putih (0xffffff) sebesar `overlayAlpha`; gaya tirai/aturan memakai topeng per piksel (§25)
            if isPixelMasked(scene.transitionStyle, assets: assets), scene.overlayAlpha < 1,
               let cover = coverImage(style: scene.transitionStyle, q: scene.overlayAlpha, reveal: !scene.hidden, white: scene.hiddenWhite, assets: assets) {
                g.draw(cover, in: CGRect(x: 0, y: 0, width: width, height: height))
            } else {
                let c: CGFloat = scene.hiddenWhite ? 1 : 0
                g.setFillColor(CGColor(red: c, green: c, blue: c, alpha: CGFloat(min(1, scene.overlayAlpha))))
                g.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        for key in scene.images.keys.sorted() {
            guard let im = scene.images[key], im.alpha > 0, animationAboveCover(im) else { continue }
            drawImageLayer(im, in: g, assets: assets, options: options)
        }
    }

    /// Prioritas gambar layer (`FUN_0047fbc0`): `layer + {bit 0x80: 0x19653, bit 2: 0x1926b, bit 0x40: 0x18e72, bit 1: 0x18a8a, lainnya: 2}`; sprite `(999 − n)·100 + 0x3ea + posisi` ≈ 100.9xx.
    /// Jadi gambar dengan a4 tanpa bit kelas (0, 4) atau hanya bit 1 berada DI BAWAH sprite; bit 0x40/2/0x80 di atasnya [V dari kode; angka sprite dibaca dari `CStand_ctor`]. Animasi `0x45` (tombol menu) tetap di atas (z tak diperiksa).
    /// Animasi `0x45` yang tetap di atas penutup fade (tombol menu judul/pilihan, pilih karakter: flag akhir 0 atau 1024). Animasi efek berflag 1 (`EF_00_day/week` kartu tanggal, `EF_12/13`, `KICK_A`)
    /// memudar bersama adegan: dulu teks tanggal tidak ikut memudar lalu muncul lagi di atas layar hitam sebelum `0x4e` [V laporan + data flag; peringkat z di exe belum dibaca] .
    static func animationAboveCover(_ im: ImageState) -> Bool { im.isAnimation && im.flags & 1 == 0 }

    /// KOREKSI (10 Okt): `FUN_0047fbc0` memberi prioritas `layer + {bit 7: 0x19653, bit 1 (nilai 2): 0x1926b, bit 6: 0x18e72, bit 0 (nilai 1): 0x18a8a, lainnya: 2}`; sprite paling tinggi
    /// `(999)·100 + 0x3ea + 86 = 100.988` < `0x18a8a` = 101.002. Jadi gambar berflag nilai 1 (276 dari 370 `0x44` di korpus) berada DI ATAS sprite (di bawah jendela pesan `0x19263`); hanya flag tanpa
    /// bit kelas (0, 4, 0x400 …) yang di bawah sprite. Catatan lama ("hanya bit 1 di bawah sprite") salah membandingkan angka [V kode exe `FUN_0047fbc0` + `CStand_ctor`].
    static func imageIsAboveSprites(_ im: ImageState) -> Bool { im.isAnimation || im.flags & (0x80 | 0x40 | 0x2 | 0x1) != 0 }

    static let hoverScale: CGFloat = 1.12, hoverWhiten: CGFloat = 0.35

    /// Bagian `.spm` yang digambar untuk animasi `0x45`: gerakan multi-bingkai memilih bingkai menurut jam — `EF_*` dan `CharSelectPersonalAction` dari `animTicks` (sekali jalan, tiap bingkai
    /// `max(1, durasi)` tik), gerakan berputar `0x84` (`MCSD-*`) dari `frame − animStart` modulo total; selain itu bagian ke-`grup` seperti dulu.
    static func animatedPart(_ im: ImageState, assets: GameAssets, frame: Int = 0) -> Int {
        guard im.isAnimation, let doc = assets.spmDocument(im.file), im.spmGroup >= 0, im.spmGroup < doc.motions.count else { return im.spmGroup }
        let up = im.file.uppercased()
        let m = doc.motions[im.spmGroup]
        guard m.frames.count > 1 else { return im.spmGroup }
        var t: Int
        if im.loopMotion {
            let total = max(1, m.frames.reduce(0) { $0 + max(1, Int($1.first)) })
            t = ((frame - im.animStart) % total + total) % total
        } else if up.hasPrefix("EF_") || up.hasPrefix("CHARSELECTPERSONALACTION") {
            t = Int(im.animTicks)
        } else { return im.spmGroup }
        var idx = 0
        for (i, f) in m.frames.enumerated() { idx = i; let d = max(1, Int(f.first)); if t < d { break }; t -= d }
        return Int(m.frames[idx].values.first ?? Int32(im.spmGroup))
    }

    static func drawImageLayer(_ im: ImageState, in g: CGContext, assets: GameAssets, options: Options) {
        if im.wave.isActive {
            // gelombang layer gambar (`0x5c`): gambar dirender ke bitmap layar lalu digelombangkan
            var plain = im; plain.wave = WaveFX()
            if let img = offscreen({ drawImageLayer(plain, in: $0, assets: assets, options: options) }), let warped = waveWarp(img, im.wave, frame: options.frameCount) {
                g.draw(warped, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            return
        }
        g.saveGState(); g.setAlpha(CGFloat(im.alpha))
        defer { g.restoreGState() }
        if im.layer == 9001 { g.setBlendMode(.plusLighter) }       // Majikoi S `0xb4`: warna tambahan layar (kilat putih)
        if im.isAnimation {
            let anchor = CGPoint(x: im.x, y: im.y)
            let part = animatedPart(im, assets: assets, frame: options.frameCount)
            let hovered = im.isButton && options.hoverLayer == im.layer
            let white = max(hovered ? Double(hoverWhiten) : 0, im.whiten)
            guard hovered || im.whiten > 0.001, let b = spmPartBounds(file: im.file, group: im.spmGroup, anchor: anchor, assets: assets) else {
                drawSpmPart(file: im.file, group: part, anchor: anchor, in: g, assets: assets); return
            }
            // sorotan tombol menu: skala di sekitar pusat bagian + dipucatkan ke putih hanya di piksel berisi; kilat putih `0x64` kind 2: hanya memutih (tanpa skala)
            if hovered {
                let cx = b.midX, cy = CGFloat(height) - b.midY
                g.translateBy(x: cx, y: cy); g.scaleBy(x: hoverScale, y: hoverScale); g.translateBy(x: -cx, y: -cy)
            }
            g.beginTransparencyLayer(auxiliaryInfo: nil)
            drawSpmPart(file: im.file, group: part, anchor: anchor, in: g, assets: assets)
            g.setBlendMode(.sourceAtop)
            g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: CGFloat(white)))
            g.fill(CGRect(x: b.minX - 4, y: CGFloat(height) - b.maxY - 4, width: b.width + 8, height: b.height + 8))
            g.endTransparencyLayer()
            return
        }
        let film = im.file.lowercased().hasSuffix(".nmv")
        guard let img = film ? assets.nmvImage(im.file, elapsedMS: max(0, options.frameCount - im.animStart) * 1000 / 60)
                             : (options.keyImageLayers && im.keysBlack ? assets.overlayImage(im.file) : assets.image(im.file)) else { return }
        // film: bendera objek `0x127` bit 0x4 (semua `エア・*` dan `ヒット04*_A`: tanpa alfa, latar hitam) dan bit 0x10000 (kilau: `日差し`, `打撃1/14/15`, `暴風2`, `突撃9`) = campur aditif;
        // lainnya alfa biasa. Tanpa ini kilau `日差し` (alfa ≈ 0,94, warna gelap) menggelapkan seluruh latar jadi hitam [D dari korelasi bendera–berkas di 187 adegan]
        if film, im.flags & (0x4 | 0x10000) != 0 { g.setBlendMode(.plusLighter) }
        // (x, y) = sudut kiri-atas: DUGAAN (arti koordinat 0x44 belum diverifikasi).
        let h = CGFloat(img.height), w = CGFloat(img.width)
        let r = CGRect(x: CGFloat(im.x) + CGFloat(im.shakeDX), y: CGFloat(height) - CGFloat(im.y) - CGFloat(im.shakeDY) - h, width: w, height: h)
        if im.scaleX != 1 || im.scaleY != 1 || im.roll != 0 || im.yaw != 0 || im.pitch != 0 {
            let pv = CGPoint(x: im.pivotX.map { r.minX + CGFloat($0) } ?? r.midX, y: im.pivotY.map { r.maxY - CGFloat($0) } ?? r.midY)
            applyRotation(g, pivot: pv, roll: im.roll, yaw: im.yaw, pitch: im.pitch, scaleX: im.scaleX, scaleY: im.scaleY)   // pivot = tengah gambar (CActionObject [0x18d/0x18e] = w/2, h/2) kecuali diatur `0x82`
        }
        if im.isButton, options.hoverLayer == im.layer {
            // sorotan tombol PNG polos (judul/menu S): dipucatkan ke putih hanya di piksel berisi [D: tampilan asli belum dicocokkan dengan video]
            g.beginTransparencyLayer(auxiliaryInfo: nil)
            g.draw(img, in: r)
            g.setBlendMode(.sourceAtop); g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.35)); g.fill(r.insetBy(dx: -2, dy: -2))
            g.endTransparencyLayer()
            return
        }
        g.draw(img, in: r)
    }

    // MARK: rotasi dan skala di sekitar pivot

    /// Transformasi objek aksi (`D3DXMatrixRotationYawPitchRoll` + skala di `FUN_00473790`): skala, roll (bidang), yaw (sumbu tegak → lebar × cos) dan pitch (sumbu datar → tinggi × cos).
    /// Proyeksi perspektif tidak ditiru [D]; yaw/pitch 180° memberi gambar tercermin (cos = −1) [V dari rumus]. Sudut dalam derajat; roll positif searah jarum jam (tanda: dugaan).
    static func applyRotation(_ g: CGContext, pivot: CGPoint, roll: Double, yaw: Double, pitch: Double, scaleX: Double, scaleY: Double) {
        g.translateBy(x: pivot.x, y: pivot.y)
        if roll != 0 { g.rotate(by: CGFloat(-roll * .pi / 180)) }
        let cy = cos(yaw * .pi / 180), cp = cos(pitch * .pi / 180)
        g.scaleBy(x: CGFloat(scaleX * (abs(cy) < 1e-6 ? 0 : cy)), y: CGFloat(scaleY * (abs(cp) < 1e-6 ? 0 : cp)))
        g.translateBy(x: -pivot.x, y: -pivot.y)
    }

    // MARK: rotasi sprite (proyeksi perspektif)

    /// Titik (x, y layar, sumbu y ke bawah) setelah rotasi roll → pitch → yaw terhadap `pivot` dan perspektif jarak `d` (`FUN_00518090`): `v·Rz(roll)·Rx(pitch)·Ry(yaw)` dengan matriks kidal D3DX,
    /// layar = pivot + d·(x', y') / (d + z'). Sudut dalam derajat; `yaw` sudah dinegasikan seperti di exe (yaw radian = −nilai·2π/65536). nil bila titik di belakang kamera.
    static func projectRotated(x: Double, y: Double, pivot: (Double, Double), roll: Double, yaw: Double, pitch: Double, d: Double) -> (Double, Double)? {
        let rad = Double.pi / 180
        let rz = roll * rad, rx = pitch * rad, ry = -yaw * rad
        let vx = x - pivot.0, vy = y - pivot.1
        let x1 = vx * cos(rz) - vy * sin(rz), y1 = vx * sin(rz) + vy * cos(rz)
        let y2 = y1 * cos(rx), z2 = y1 * sin(rx)
        let x3 = x1 * cos(ry) + z2 * sin(ry), z3 = -x1 * sin(ry) + z2 * cos(ry)
        let zz = d + z3
        guard zz > 1e-3 else { return nil }
        return (pivot.0 + d * x3 / zz, pivot.1 + d * y2 / zz)
    }

    /// Gambar satu sel sprite dengan rotasi/perspektif exe: sel dibagi kisi n×n, tiap kotak dipetakan afin dari tiga titik terproyeksi dan dipotong ke kuadrannya (perspektif mulus sebagai pendekatan
    /// kisi). `left/top` sudut kiri-atas sel di koordinat layar (y ke bawah); `d` = 3 × setengah sisi terpanjang sel (`FUN_00518090`: `max(w·0,5, h·0,5)·3,0`).
    /// Jarak perspektif satu objek berputar: 3 × setengah sisi terpanjang gabungan SEMUA selnya (badan + wajah diputar sebagai satu objek). Dulu tiap sel memakai jaraknya sendiri,
    /// sehingga sel kecil (wajah ±190 px) terdistorsi jauh lebih kuat daripada badan saat yaw/pitch sebagian — wajah "melengkung" sepanjang putaran lalu pas lagi di 0°/180° [laporan pemain].
    static func rotationDistance(cells: [(w: Double, h: Double)]) -> Double { 3 * max(cells.map(\.w).max() ?? 0, cells.map(\.h).max() ?? 0) / 2 }

    static func drawRotatedCell(_ image: CGImage, left: Double, top: Double, w: Double, h: Double, pivot: (Double, Double), roll: Double, yaw: Double, pitch: Double, distance: Double? = nil, in g: CGContext) {
        guard w > 0, h > 0 else { return }
        let d = distance ?? max(w * 0.5, h * 0.5) * 3
        let n = min(12, max(4, Int(max(w, h) / 32)))
        let H = Double(height)
        // transformasi afin murni (cermin yaw 180°, roll, tanpa perspektif): gambar satu kali penuh. Pecahan kuadran yang berimpit membuat garis tipis
        // (tepi antialias bertumpuk di piksel semi-transparan) pada sprite cermin yang bergerak.
        if let c0 = projectRotated(x: left, y: top, pivot: pivot, roll: roll, yaw: yaw, pitch: pitch, d: d),
           let c1 = projectRotated(x: left + w, y: top, pivot: pivot, roll: roll, yaw: yaw, pitch: pitch, d: d),
           let c2 = projectRotated(x: left, y: top + h, pivot: pivot, roll: roll, yaw: yaw, pitch: pitch, d: d),
           let c3 = projectRotated(x: left + w, y: top + h, pivot: pivot, roll: roll, yaw: yaw, pitch: pitch, d: d),
           let cc = projectRotated(x: left + w / 2, y: top + h / 2, pivot: pivot, roll: roll, yaw: yaw, pitch: pitch, d: d),
           abs(c1.0 + c2.0 - c0.0 - c3.0) < 0.01, abs(c1.1 + c2.1 - c0.1 - c3.1) < 0.01,
           abs(cc.0 - (c0.0 + c3.0) / 2) < 0.01, abs(cc.1 - (c0.1 + c3.1) / 2) < 0.01 {
            let tl = CGPoint(x: c0.0, y: H - c0.1), tr = CGPoint(x: c1.0, y: H - c1.1), bl = CGPoint(x: c2.0, y: H - c2.1)
            let a = (tr.x - tl.x) / w, b = (tr.y - tl.y) / w, c = (tl.x - bl.x) / h, dd = (tl.y - bl.y) / h
            let ox = left, oy = H - top - h
            g.saveGState()
            g.concatenate(CGAffineTransform(a: a, b: b, c: c, d: dd, tx: bl.x - a * ox - c * oy, ty: bl.y - b * ox - dd * oy))
            g.draw(image, in: CGRect(x: ox, y: oy, width: w, height: h))
            g.restoreGState()
            return
        }
        let whole = CGRect(x: left, y: H - top - h, width: w, height: h)          // sel tak terproyeksi, koordinat CG
        func proj(_ x: Double, _ y: Double) -> CGPoint? { projectRotated(x: x, y: y, pivot: pivot, roll: roll, yaw: yaw, pitch: pitch, d: d).map { CGPoint(x: $0.0, y: H - $0.1) } }
        for i in 0..<n {
            for j in 0..<n {
                let x0 = left + w * Double(i) / Double(n), x1 = left + w * Double(i + 1) / Double(n)
                let y0 = top + h * Double(j) / Double(n), y1 = top + h * Double(j + 1) / Double(n)
                guard let tl = proj(x0, y0), let tr = proj(x1, y0), let bl = proj(x0, y1), let br = proj(x1, y1) else { continue }
                let sw = x1 - x0, sh = y1 - y0
                if abs((br.x - bl.x) * (tl.y - bl.y) - (br.y - bl.y) * (tl.x - bl.x)) < 0.05 { continue }     // kotak merosot (mis. yaw 90°: tepi sejajar sinar) tidak digambar
                // afin dari koordinat CG sel tak terproyeksi ke terproyeksi: BL → bl, BR → br, TL → tl
                let ox = x0, oy = H - y1                                             // pojok kiri-bawah kotak (CG)
                let a = (br.x - bl.x) / sw, b = (br.y - bl.y) / sw, c = (tl.x - bl.x) / sh, dd = (tl.y - bl.y) / sh
                let t = CGAffineTransform(a: a, b: b, c: c, d: dd, tx: bl.x - a * ox - c * oy, ty: bl.y - b * ox - dd * oy)
                // kuadran dikembangkan 0,5 px ke luar supaya tidak ada celah antar kotak
                let cx = (tl.x + tr.x + bl.x + br.x) / 4, cy = (tl.y + tr.y + bl.y + br.y) / 4
                func grow(_ p: CGPoint) -> CGPoint { let dx = p.x - cx, dy = p.y - cy, l = max(1e-6, (dx * dx + dy * dy).squareRoot()); return CGPoint(x: p.x + dx / l * 0.5, y: p.y + dy / l * 0.5) }
                g.saveGState()
                g.beginPath(); g.move(to: grow(bl)); g.addLine(to: grow(br)); g.addLine(to: grow(tr)); g.addLine(to: grow(tl)); g.closePath(); g.clip()
                g.concatenate(t)
                g.draw(image, in: whole)
                g.restoreGState()
            }
        }
    }

    // MARK: sprite

    /// Sprite berdiri. Jangkar = `standpos[layer] + (offsetX, offsetY)` (tabel `standpos.dat`; konstruktor `CStand` `0x4216a0`, TERVERIFIKASI dari kode dan
    /// dari tangkapan layar asli, docs/script-format.md §14.1); tiap sel `.spm` digambar di jangkar + rect `dest` (diskalakan `scalePercent/100` terhadap jangkar:
    /// DUGAAN untuk skala ≠ 100, hanya 2 pemanggilan). Layer di luar tabel: jangkar = (offsetX, offsetY) saja (juga dari kode). Arah masuk (`p1`) hanya gerak masuk.
    /// Urutan gambar = layer naik (dugaan). Mengembalikan kotak sel 0 (koordinat CG) atau nil bila tak ada yang digambar.
    @discardableResult
    static func drawSprite(_ sp: SpriteState, in g: CGContext, assets: GameAssets) -> CGRect? {
        struct Item { var image: CGImage; var dest: SpmRect; var name = "" }
        var items: [Item] = []
        if let spm = sp.spm, let doc = assets.spmDocument(spm), sp.variant >= 0, sp.variant < doc.parts.count {
            for c in doc.parts[sp.variant].cells {
                guard let nm = doc.pngName(c), var img = assets.image(nm) else { continue }
                let full = CGRect(x: 0, y: 0, width: img.width, height: img.height)
                let src = CGRect(x: Int(c.src.left), y: Int(c.src.top), width: c.src.width, height: c.src.height)
                if src != full, src.width > 0, src.height > 0, let cut = img.cropping(to: src.intersection(full)) { img = cut }
                items.append(Item(image: img, dest: c.dest, name: nm))
            }
        }
        if items.isEmpty {
            // Cadangan (tanpa .spm valid): satu PNG, alas di jangkar dan tengah horizontal; hanya variant 0.
            guard sp.variant == 0, let png = sp.png, let img = assets.image(png) else { return nil }
            items = [Item(image: img, dest: SpmRect(left: Int32(-img.width / 2), top: Int32(-img.height), right: Int32(img.width / 2), bottom: 0))]
        }
        let table = assets.resolver.tables.standPos
        var ax = Double(sp.offsetX) + sp.shakeDX + sp.slideDX, ay = Double(sp.offsetY) + sp.shakeDY + sp.slideDY
        if sp.layer >= 0, sp.layer < table.count { ax += Double(table[sp.layer].x); ay += Double(table[sp.layer].y) }
        let k = Double(sp.scalePercent) / 100
        let kx = k * sp.stretchX          // peregangan X tambahan (S `0xfb`); 1 untuk sprite biasa
        if assets.isMajikoiS, (k != 1 || kx != k), !items.isEmpty {
            // Majikoi S [V footage Windows, Guile `0xeb(50, 0, 150, 150)`: kepala berselisih ±234 px dari skala berpusat jangkar]: skala berpusat di TENGAH sel gambar utama sprite (sel yang berkas PNG-nya = png sprite, mis. wajah;
            // objek `CActionObject` berpusat di (lebar/2, tinggi/2) gambarnya), bukan di jangkar kaki. Setara menggeser jangkar efektif sebesar (1 − k) × pusat sel; putar (roll) tetap berpusat di jangkar.
            let png = (sp.png ?? "").lowercased()
            let prim = items.last { $0.name.lowercased() == png } ?? items[items.count - 1]
            let fx = Double(prim.dest.left + prim.dest.right) / 2, fy = Double(prim.dest.top + prim.dest.bottom) / 2
            ax += (1 - kx) * fx; ay += (1 - k) * fy
        }
        var first: CGRect?
        let rotated = sp.roll != 0 || sp.yaw != 0 || sp.pitch != 0
        // lebar/tinggi objek = kotak gabungan semua sel (dest), dipakai sebagai satu jarak perspektif bersama
        let unionW = Double((items.map { Int($0.dest.right) }.max() ?? 0) - (items.map { Int($0.dest.left) }.min() ?? 0)) * k
        let unionH = Double((items.map { Int($0.dest.bottom) }.max() ?? 0) - (items.map { Int($0.dest.top) }.min() ?? 0)) * k
        let sharedD = rotationDistance(cells: [(unionW, unionH)])
        g.saveGState()
        for it in items {
            let w = Double(it.dest.width) * kx, h = Double(it.dest.height) * k
            let rect = CGRect(x: ax + Double(it.dest.left) * kx, y: Double(height) - (ay + Double(it.dest.top) * k) - h, width: w, height: h)
            if first == nil { first = rect }
            if rotated {
                // rotasi sprite (`0x12b` roll, `0x12e` yaw/pitch): tiap sel diproyeksikan seperti `FUN_00518090` — pivot = jangkar sprite (titik asal objek `CStand`, BUKAN tengah badan), matriks
                // `D3DXMatrixRotationYawPitchRoll(−yaw, pitch, roll)` pada sudut-sudut sel relatif pivot, lalu perspektif jarak d = 3 × setengah sisi terpanjang sel [V kode exe + konstanta .rdata]
                drawRotatedCell(it.image, left: ax + Double(it.dest.left) * k, top: ay + Double(it.dest.top) * k, w: w, h: h, pivot: (ax, ay), roll: sp.roll, yaw: sp.yaw, pitch: sp.pitch, distance: sharedD, in: g)
            } else {
                g.draw(it.image, in: rect)
            }
        }
        g.restoreGState()
        return first
    }

    /// Bagian `.spm` yang digambar di jangkar (kanvas, sumbu y ke bawah) + rect `dest` tiap sel. Geometri sel terverifikasi (§13.4); arti (x, y) sebagai
    /// jangkar DUGAAN-KUAT (rect `dest` bertanda dan berpusat di sekitar 0, sedangkan koordinat menghasilkan tata letak simetris).
    static func drawSpmPart(file: String, group: Int, anchor: CGPoint, in g: CGContext, assets: GameAssets) {
        guard let doc = assets.spmDocument(file), group >= 0, group < doc.parts.count else { return }
        for c in doc.parts[group].cells {
            guard let nm = doc.pngName(c), var img = assets.image(nm) else { continue }
            let full = CGRect(x: 0, y: 0, width: img.width, height: img.height)
            let src = CGRect(x: Int(c.src.left), y: Int(c.src.top), width: c.src.width, height: c.src.height).intersection(full)
            if src != full, src.width > 0, src.height > 0, let cut = img.cropping(to: src) { img = cut }
            let w = CGFloat(c.dest.width), h = CGFloat(c.dest.height)
            g.draw(img, in: CGRect(x: anchor.x + CGFloat(c.dest.left), y: CGFloat(height) - (anchor.y + CGFloat(c.dest.top)) - h, width: w, height: h))
        }
    }

    /// Kotak gabungan semua sel bagian `.spm` pada kanvas (sumbu y ke bawah); nil bila tidak bisa dihitung. Dipakai UI untuk area klik tombol.
    /// Kotak klik (koordinat layar, sudut kiri-atas) tombol objek `0xab`/`0x58`: bagian `.spm` untuk animasi, selain itu ukuran gambar di (x, y) — Majikoi S memakai PNG polos
    /// (`TitleMenu_n.png`, `BirthDay_up.png`…); skala objek (`0x12d`) berpusat di tengah gambar.
    static func buttonBounds(_ im: ImageState, assets: GameAssets) -> CGRect? {
        if let r = spmPartBounds(file: im.file, group: im.spmGroup, anchor: CGPoint(x: im.x, y: im.y), assets: assets) { return r }
        guard !im.isAnimation, let img = assets.image(im.file) else { return nil }
        let w = CGFloat(img.width) * CGFloat(abs(im.scaleX)), h = CGFloat(img.height) * CGFloat(abs(im.scaleY))
        let cx = CGFloat(im.x) + CGFloat(img.width) / 2, cy = CGFloat(im.y) + CGFloat(img.height) / 2
        return CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
    }

    static func spmPartBounds(file: String, group: Int, anchor: CGPoint, assets: GameAssets) -> CGRect? {
        guard let doc = assets.spmDocument(file), group >= 0, group < doc.parts.count else { return nil }
        var box: CGRect?
        for c in doc.parts[group].cells {
            let r = CGRect(x: anchor.x + CGFloat(c.dest.left), y: anchor.y + CGFloat(c.dest.top), width: CGFloat(c.dest.width), height: CGFloat(c.dest.height))
            box = box.map { $0.union(r) } ?? r
        }
        return box
    }

    // MARK: teks

    /// Gaya teks pesan. `size` = tinggi sel font (px logis 800×600); `cellHalf` = lebar sel karakter setengah-lebar (= lebar `CreateFontA`). Semuanya DUGAAN-KUAT:
    /// diukur dari satu tangkapan layar asli (tinggi huruf besar 19,5 px → 26; 48 karakter selebar ≈ 528 px → 11 px/karakter); bukan dari data exe.
    enum TextStyle {
        static let size: CGFloat = 26, cellHalf: CGFloat = 11
        static let wrapWidth = 600.0            // dugaan; pesan memakai baris baru eksplisit
        static let outline = CGColor(red: 11 / 255, green: 15 / 255, blue: 5 / 255, alpha: 1)
        static let outlineRadius: CGFloat = 1.8, boldStroke: CGFloat = 0.9
        static let gradientTop = CGColor(red: 248 / 255, green: 250 / 255, blue: 243 / 255, alpha: 1)
        static let gradientBottom = CGColor(red: 160 / 255, green: 156 / 255, blue: 146 / 255, alpha: 1)
        /// Skala horizontal supaya advans karakter setengah-lebar = `cellHalf` (GDI menyetel lebar rata-rata dengan lebar yang diminta).
        static func xScale(for font: CTFont) -> CGFloat {
            var g = CTFontGetGlyphWithName(font, "n" as CFString)
            if g == 0 { var c: UniChar = 0x6E; _ = CTFontGetGlyphsForCharacters(font, &c, &g, 1) }       // font tanpa nama glif "n" (Osaka-Mono)
            var adv = CGSize.zero
            _ = CTFontGetAdvancesForGlyphs(font, .horizontal, &g, &adv, 1)
            // lebar sel proporsional terhadap tinggi (11/26 pada ukuran pesan; DUGAAN untuk ukuran lain)
            return adv.width > 0 ? (cellHalf * CTFontGetSize(font) / size) / adv.width : 1
        }
        /// Skala horizontal bila lebar sel setengah-lebar diketahui (`@sAABB`: `CreateFontA` lebar = AA/2, tidak bergantung tinggi) [V korpus].
        static func xScale(for font: CTFont, cellHalf explicit: CGFloat) -> CGFloat {
            var g = CTFontGetGlyphWithName(font, "n" as CFString)
            if g == 0 { var c: UniChar = 0x6E; _ = CTFontGetGlyphsForCharacters(font, &c, &g, 1) }       // font tanpa nama glif "n" (Osaka-Mono)
            var adv = CGSize.zero
            _ = CTFontGetAdvancesForGlyphs(font, .horizontal, &g, &adv, 1)
            return adv.width > 0 ? explicit / adv.width : 1
        }
    }

    /// Pilihan gaya teks pesan dari Config (`button.dat` 137–149; variabel exe `DAT_00632990/94/98/9c`, bawaan 2/0/1/1 [V `FUN_00407fd0`]):
    /// gradasi 0…3 = nonaktif / gelap / standar / terang (`FUN_00467540`: tabel offset kecerahan atas/bawah (0,0), (0,−128), (+64,−64), (+128,0) ditambahkan ke warna dasar per baris glyph, dijepit 0…255),
    /// tebal 0…2 = tanpa / tipis / sangat tebal (glyph digeser-jumlah 1 / 2 piksel ke kanan, jepit 64), tepi 0…2 = radius kotak 0/1/2 px, bayangan 0…2 = perpanjangan tepi 0/1/2 px ke bawah.
    /// Algoritma exe diketahui, tetapi rasterisasinya (GDI `GGO_GRAY8`) berbeda dari CoreText: nilai bawaan dikalibrasi ke tangkapan asli, nilai lain dihitung relatif terhadapnya [D].
    public struct GlyphStyle: Equatable {
        public var gradation = 2, bold = 0, border = 1, shadow = 1
        public init(gradation: Int = 2, bold: Int = 0, border: Int = 1, shadow: Int = 1) {
            self.gradation = min(3, max(0, gradation)); self.bold = min(2, max(0, bold)); self.border = min(2, max(0, border)); self.shadow = min(2, max(0, shadow))
        }
        public static let standard = GlyphStyle()
        /// Offset kecerahan (atas, bawah) per tingkat gradasi (`local_10c` di `FUN_00467540`).
        public static let gradationOffsets: [(top: Double, bottom: Double)] = [(0, 0), (0, -128), (64, -64), (128, 0)]
    }

    /// Warna isi atas/bawah untuk `style`: tingkat standar = pasangan kalibrasi (`top`, `bottom`); lainnya = warna dasar (= bawah + 64) ± offset exe.
    static func gradient(top: CGColor, bottom: CGColor, style: GlyphStyle) -> (CGColor, CGColor) {
        guard style.gradation != 2 else { return (top, bottom) }
        let bc = bottom.components ?? [0, 0, 0, 1]
        func shift(_ v: Double) -> CGFloat { CGFloat(min(1, max(0, v))) }
        let o = GlyphStyle.gradationOffsets[style.gradation]
        func col(_ off: Double) -> CGColor { CGColor(red: shift(Double(bc[0]) + (64 + off) / 255), green: shift(Double(bc[1]) + (64 + off) / 255), blue: shift(Double(bc[2]) + (64 + off) / 255), alpha: 1) }
        return (col(o.top), col(o.bottom))
    }

    /// Teks bertepi: (1) tepi gelap sebagai stroke di BELAKANG (+ bayangan ke bawah), (2) isi ditebalkan (stroke tipis) dengan gradien vertikal (krem-putih di atas ke
    /// abu-krem di garis dasar), memakai klip glyph. Koordinat logis 800×600; `baseline` dalam sumbu CG (y ke atas).
    static func drawStyled(_ line: CTLine, font: CTFont, x: Double, baseline: Double, in g: CGContext, gradient: (CGColor, CGColor)? = nil, outline: CGColor? = nil, style: GlyphStyle = .standard, xScale: CGFloat? = nil) {
        let k = xScale ?? TextStyle.xScale(for: font)
        let sizeFactor = CTFontGetSize(font) / TextStyle.size
        let (gTop, gBottom) = Self.gradient(top: gradient?.0 ?? TextStyle.gradientTop, bottom: gradient?.1 ?? TextStyle.gradientBottom, style: style)
        let unit = sizeFactor / ((1 + k) / 2)                                   // 1 px layar dalam satuan stroke (sumbu x diskalakan k)
        let boldExtra = CGFloat(style.bold) * 0.8
        let fillWidth = TextStyle.boldStroke + boldExtra
        let outlineColor = outline ?? TextStyle.outline
        g.saveGState()
        g.translateBy(x: x, y: baseline)
        g.scaleBy(x: k, y: 1)
        g.textMatrix = .identity
        g.textPosition = .zero
        g.setLineJoin(.round)
        // bayangan: tepi diperpanjang ke bawah (s px); tanpa tepi hanya isi yang digeser ke bawah
        if style.shadow > 1 || (style.border == 0 && style.shadow > 0) {
            g.saveGState()
            for dy in 1...max(1, style.shadow - (style.border == 0 ? 0 : 1)) {
                g.translateBy(x: 0, y: -1)
                g.textPosition = .zero
                if style.border == 0 {
                    g.setTextDrawingMode(.fillStroke); g.setFillColor(outlineColor); g.setStrokeColor(outlineColor); g.setLineWidth(fillWidth * unit)
                } else {
                    g.setTextDrawingMode(.stroke); g.setStrokeColor(outlineColor); g.setLineWidth((TextStyle.outlineRadius * 2 * CGFloat(style.border) + fillWidth) * unit)
                }
                CTLineDraw(line, g); _ = dy
            }
            g.restoreGState()
        }
        if style.border > 0 {
            g.setStrokeColor(outlineColor)
            g.setLineWidth((TextStyle.outlineRadius * 2 * CGFloat(style.border) + fillWidth) * unit)
            g.setTextDrawingMode(.stroke)
            g.textPosition = .zero
            CTLineDraw(line, g)
        }
        // Isi + gradien: satu klip per CTRun. Satu klip untuk seluruh baris gagal setelah pergantian font di tengah baris (huruf yang tidak ada di MotoyaLMaruM, mis. `É` dari
        // byte 0xC9 → CoreText memakai Helvetica): semua huruf sesudahnya tergambar hitam-tebal tanpa isi ("É Yo" di "<kalimat> |*°∋°)É Yo") [V render + tes].
        let cap = CTFontGetCapHeight(font)
        let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [gTop, gBottom] as CFArray, locations: [0, 1])
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            g.saveGState()
            g.setTextDrawingMode(.fillStrokeClip)
            g.setFillColor(gTop); g.setStrokeColor(gTop)
            g.setLineWidth(fillWidth * unit)
            g.textPosition = .zero
            CTRunDraw(run, g, CFRange(location: 0, length: 0))
            if let grad { g.drawLinearGradient(grad, start: CGPoint(x: 0, y: cap), end: CGPoint(x: 0, y: -1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
            g.restoreGState()
        }
        g.restoreGState()
    }

    private static func attributed(_ s: String, font: CTFont, color: CGColor, outline: CGColor? = nil) -> CFAttributedString {
        var attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color]
        if let o = outline { attrs[kCTStrokeColorAttributeName] = o; attrs[kCTStrokeWidthAttributeName] = -5.0 }   // isi + garis tepi
        return CFAttributedStringCreate(nil, s as CFString, attrs as CFDictionary)
    }

    private static func label(_ text: String, in g: CGContext, at p: CGPoint) {
        let font = CTFontCreateWithName("Helvetica Neue" as CFString, 13, nil)
        let line = CTLineCreateWithAttributedString(attributed(text, font: font, color: CGColor(red: 1, green: 0.85, blue: 0.2, alpha: 1)))
        let b = CTLineGetBoundsWithOptions(line, [])
        g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.6))
        g.fill(CGRect(x: p.x - 2, y: p.y - 3, width: b.width + 6, height: b.height + 6))
        g.textPosition = CGPoint(x: p.x, y: p.y)
        CTLineDraw(line, g)
    }

    // Tata letak diukur dari tangkapan layar referensi (1 adegan, kanvas 800×600): panel x=20, atas y≈425, 760 lebar; teks mulai x≈175,
    // baris pertama y≈492 dan jarak baris ≈38 (diukur dari atas); nama di y≈455; wajah 260×260 diskalakan ke ≈190 di kiri-bawah (0, 410).
    // Semua angka ini DUGAAN dari satu tangkapan layar, bukan dari data/exe.
    static let panelTop = 425.0, textX = 176.0, nameX = 165.0, nameBaseline = 455.0, firstBaseline = 495.0, lineHeight = 38.0, faceX = -5.0, faceY = 382.0, faceSize = 260.0
    /// Garis di bawah tiap baris teks (`messageline.png` 586×2, System.pac) dan ikon bunga (`messageicon.png`, bingkai 0: sel 20×20 di (0,0)).
    /// Diukur dari tangkapan layar asli (jendela game 666×500 px → kanvas 800×600): garis kiri ≈161, atas ≈ baseline+6, jarak = jarak baris;
    /// pusat ikon ≈ (753, 567). Aset NYATA; posisi dan waktu tampilnya DUGAAN dari satu tangkapan (±3 px).
    /// Majikoi S — tata letak pesan; asal tiap angka (docs/script-format.md "asal tiap angka"):
    /// kotak teks = `system.dat` kolom 288 (x = 170), 287 + 289 (atas = 425 + 40 = 465), 290 (lebar 600) [V exe `FUN_0056a000`/`FUN_00558f30` → `FUN_005023d0(x, y, lebar)`];
    /// font = tabel kolom 642…663: normal (sel 22, tinggi 30), jarak baris 4 → pitch 34; baseline = atas + tinggi − 6 dan garis panduan = baseline + 7 [V rekaman: 489/496 dan 486/493 untuk tinggi 30/27];
    /// nama pembicara terpusat di x ≈ 229,5, baseline 458 [V rekaman, ±3 px].
    enum SLayout {
        static let lineOffset = 7.0, baseDescent = 6.0, nameSize: CGFloat = 32, nameCenter = 229.5, nameBaseline = 458.0
        static func left(_ a: GameAssets) -> Double { a.sysInt(288) > 0 ? Double(a.sysInt(288)) : 170 }
        static func top(_ a: GameAssets) -> Double { a.sysInt(287) > 0 ? Double(a.sysInt(287) + a.sysInt(289)) : 465 }
        /// Tinggi huruf ukuran normal (baris ke-3 tabel).
        static func bodySize(_ a: GameAssets) -> CGFloat { CGFloat(a.sTextRows.count > 2 ? a.sTextRows[2].h : 30) }
        static func baseline(bb: Double, top: Double) -> Double { top + bb - baseDescent }
        /// Asal jendela pesan = kolom 286/287 = (0, 425); ikon tunggu = kolom 295/296 relatif jendela = (760, 565); tanda sudah-dibaca = kolom 298/299 = (750, 415) [V exe `FUN_0053f400`: `[+0x120] = col 286`, `[+0x124] = col 287`]
        static func origin(_ a: GameAssets) -> CGPoint { CGPoint(x: a.sysInt(286), y: a.sysInt(287) > 0 ? a.sysInt(287) : 425) }
        static func icon(_ a: GameAssets) -> CGPoint { let o = origin(a); return CGPoint(x: o.x + Double(a.sysInt(295) > 0 ? a.sysInt(295) : 760), y: o.y + Double(a.sysInt(296) > 0 ? a.sysInt(296) : 140)) }
        static func readMark(_ a: GameAssets) -> CGPoint { let o = origin(a); return CGPoint(x: o.x + Double(a.sysInt(298) > 0 ? a.sysInt(298) : 750), y: o.y + Double(a.sysInt(299) != 0 ? a.sysInt(299) : -10)) }
        static func hang(_ text: String, runs: [SizeRun]) -> Double {
            guard let c = text.first, "「『（".contains(c) else { return 0 }
            return Double(runs.first(where: { $0.offset == 0 })?.cell ?? 22)
        }
    }
    static let lineX = 161.0, lineOffset = 4.0, iconCenter = CGPoint(x: 753, y: 568), readMarkOrigin = CGPoint(x: 751, y: 410), iconCell = 20.0
    // `system.dat` kolom 126/127 = (734, 140) ikon tunggu dan kolom 129/130 = (732, −18) tanda sudah-dibaca, relatif ke jendela pesan (19, 428) [V `CModeIcon` `FUN_0045efe0`]

    /// Jendela pesan. `simple`: gerakan `Interface.spm` 1 (bagian 1: irisan bawah `MessageWindow.png` (0,168)-(760,336), 760×168) di jangkar yang sama dengan jendela normal
    /// (ctor `CMessageWindow` `0x468730` menyimpan `system.dat` kol. 117/118 untuk kedua mode) [V]; wajah TETAP digambar (pengguna: kepala Tesshin muncul di awal alur Start; dugaan lama "tanpa wajah" dari rutin `0x41ec50` dibantah).
    /// Panel jendela pesan (tanpa teks): irisan atas/bawah `MessageWindow.png` atau cadangan polos; `alpha` = opsi 150 × fade buka/tutup.
    /// Lebar relatif (dari awal transisi) selama gelombang masih bergerak; setelah itu hanya kecerahan yang naik.
    enum WaveEnvelope {
        static let power = 1.25
        static func gain(_ q: Double) -> Double { pow(max(0, min(1, q)), power) }
    }

    static func drawPanel(simple: Bool, alpha: Double, in g: CGContext, assets: GameAssets) {
        let H = Double(height)
        let slice = simple ? CGRect(x: 0, y: 168, width: 760, height: 168) : CGRect(x: 0, y: 0, width: 760, height: 165)
        if let sheet = assets.image("messagewindow.png"), let panel = sheet.cropping(to: slice) {
            g.saveGState(); g.setAlpha(CGFloat(alpha))
            g.draw(panel, in: CGRect(x: 20, y: H - panelTop - slice.height, width: 760, height: slice.height))   // normal: irisan atas (jendela hijau)
            g.restoreGState()
        } else {
            g.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.5, alpha: 0.7 * CGFloat(alpha))); g.fill(CGRect(x: 20, y: H - panelTop - 160, width: 760, height: 160))
        }
    }

    private static func drawMessage(_ m: MessageState, simple: Bool, in g: CGContext, assets: GameAssets, waitIcon: Bool, lines drawLines: Bool = true, options: Options = Options()) {
        let H = Double(height)
        drawPanel(simple: simple, alpha: options.windowAlpha * options.windowFade, in: g, assets: assets)
        if let f = m.face, let img = assets.image(f) {
            // Wajah: ukuran asli 260×260 (skala 1,0), sudut kiri-atas ≈ (−5, 382), terpotong di tepi bawah: diukur dari tangkapan asli (±1 px) [dugaan-kuat]
            if assets.isMajikoiS {
                // Majikoi S: wajah (lebar 145…200, tinggi 210) digambar pada ukuran asli, sudut kiri-atas (0, 394), terpotong di tepi bawah [V templat-cocok pada klip asli: selisih warna rata-rata 26]
                g.draw(img, in: CGRect(x: 0, y: H - 394 - Double(img.height), width: Double(img.width), height: Double(img.height)))
            } else {
                g.draw(img, in: CGRect(x: faceX, y: H - faceY - faceSize, width: faceSize, height: faceSize))
            }
        }
        // Teks: gaya diukur dari tangkapan layar asli (§14.3). Dari exe: CreateFontA(tinggi, lebar = tinggi sel / 2, bobot 900, kualitas 2, charset 0,
        // font = system.dat kolom 13) dan GetGlyphOutlineA(format 6 = 65 level abu); tepi digambar oleh kode game.
        let isS = assets.isMajikoiS
        let font = assets.messageFont(size: isS ? SLayout.bodySize(assets) : TextStyle.size, choice: options.fontChoice)
        let tint = messageTint(group: m.colorGroup, options: options, assets: assets)
        let sOutline: CGColor? = isS ? CGColor(red: 0.008, green: 0.024, blue: 0.036, alpha: 1) : nil       // S: tepi hampir hitam bila kelompok tak berwarna
        if !m.name.isEmpty, !simple {       // jendela "simple" (`0x157` a0 = 1; Interface.spm gerakan 1) tidak punya nama pembicara [V klip: Tesshin/Momoyo/Ageha/"???" tanpa nama di adegan awal]
            let nameFont = isS ? assets.messageFont(size: SLayout.nameSize, choice: options.fontChoice) : font
            let l = CTLineCreateWithAttributedString(plainLine(m.name, font: nameFont, fixed: isS))
            var nx = nameX
            if isS {       // nama terpusat [V video: Kosugi 195…262, Matsunaga 180…279, Gates 200…255]
                let w = CTLineGetTypographicBounds(l, nil, nil, nil) * Double(TextStyle.xScale(for: nameFont, cellHalf: TextStyle.cellHalf))
                nx = SLayout.nameCenter - w / 2
            }
            drawStyled(l, font: nameFont, x: nx, baseline: H - (isS ? SLayout.nameBaseline : nameBaseline), in: g, gradient: tint?.0, outline: tint?.1 ?? sOutline, style: options.glyphStyle, xScale: isS ? TextStyle.xScale(for: nameFont, cellHalf: TextStyle.cellHalf) : nil)       // nama memakai warna kelompok pembicara yang sama [V pengguna/klip]
        }
        // isi: bungkus dengan CTFramesetter (lebar sebelum skala horizontal), gambar tiap baris sendiri supaya jarak baris tetap
        let displayText = m.displayText
        let (lines, body, _) = messageLines(m, assets: assets, fontChoice: options.fontChoice)
        let runs = m.displaySizeRuns
        let sBase = isS ? Double(SLayout.bodySize(assets)) : 0
        let tops = lineTops(lines: lines, text: displayText, runs: runs, isS: isS, sBase: sBase, sGap: Double(assets.sLineGap))
        let baseY = isS ? SLayout.baseline(bb: Double(runs.first { $0.offset == 0 }?.size ?? Int(sBase)), top: SLayout.top(assets)) : firstBaseline
        let textLeft = isS ? SLayout.left(assets) : textX, ruleX = isS ? SLayout.left(assets) : lineX, ruleDY = isS ? SLayout.lineOffset : lineOffset
        let hang = isS ? SLayout.hang(displayText, runs: runs) : 0
        let inks = m.displayColorRuns.map { InkTint(offset: $0.offset, tint: messageTint(group: $0.group, options: options, assets: assets)) }
        if drawLines, let ln = assets.image("messageline.png") {
            // garis hanya untuk baris yang berisi huruf: exe membuat `CMessageLine` per indeks baris objek huruf (`FUN_0043a090`/`FUN_0046c660`); baris kosong tidak punya objek sehingga tidak punya garis
            // sendiri (garisnya jatuh di posisi pena = bawah baris terakhir, menumpuk dengan garis baris itu) [V kode exe]. Garis baris isi pertama tampil sejak pesan muncul, baris berikutnya
            // begitu mesin ketik mulai masuk ke baris itu [V pengguna].
            func isBlank(_ i: Int) -> Bool { let r = CTLineGetStringRange(lines[i]); return (displayText as NSString).substring(with: NSRange(location: r.location, length: r.length)).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let firstText = (0..<min(lines.count, 4)).first { !isBlank($0) }
            for i in 0..<min(lines.count, 4) where !isBlank(i) && (i == firstText || m.shown > CTLineGetStringRange(lines[i]).location) {
                g.draw(ln, in: CGRect(x: ruleX, y: H - (baseY + ruleDY + tops[i]) - Double(ln.height), width: Double(ln.width), height: Double(ln.height)))
            }
        }
        for (i, line) in lines.enumerated() where i < 4 {
            let base = H - baseY - tops[i]
            let lx = textLeft + (i > 0 ? hang : 0)
            let r = CTLineGetStringRange(line)
            let visCount = min(r.length, max(0, m.shown - r.location))
            guard visCount > 0 else { continue }
            if m.shown == Int.max || m.ages.isEmpty || m.ages.count < r.location + r.length {
                drawRuns(line: line, body: body, range: CFRange(location: r.location, length: visCount), runs: m.displaySizeRuns, base: font, assets: assets, fontChoice: options.fontChoice, x: lx, baseline: base, in: g, gradient: tint?.0, outline: tint?.1 ?? sOutline, style: options.glyphStyle, inks: inks)
                continue
            }
            // huruf yang baru muncul memudar masuk (alfa = umur / fadeFrames): gambar per kelompok umur yang sama
            var a = 0
            while a < visCount {
                let lvl = min(MessageState.fadeFrames, Int(m.ages[r.location + a])); var b = a + 1
                while b < visCount, min(MessageState.fadeFrames, Int(m.ages[r.location + b])) == lvl { b += 1 }
                if lvl > 0 {
                    g.saveGState(); g.setAlpha(CGFloat(lvl) / CGFloat(MessageState.fadeFrames))
                    drawRuns(line: line, body: body, range: CFRange(location: r.location + a, length: b - a), runs: m.displaySizeRuns, base: font, assets: assets, fontChoice: options.fontChoice, x: lx, baseline: base, in: g, gradient: tint?.0, outline: tint?.1 ?? sOutline, style: options.glyphStyle, inks: inks)
                    g.restoreGState()
                }
                a = b
            }
        }
        // tanda sudah-dibaca (`Interface.spm` gerakan 8, panah bulu 18×36): digambar selama pesan yang tampil sudah pernah dibaca, di (19+732, 428−18) [V `CModeIcon`]
        if options.messageRead, let doc = assets.spmDocument("Interface.spm"), let part = assets.uiPartIndex(of: 8, in: doc) {
            drawUiPart(doc, part: part, at: isS ? SLayout.readMark(assets) : readMarkOrigin, in: g, assets: assets)
        }
        if waitIcon, m.isFullyShown || options.iconAlpha < 1, options.iconAlpha > 0 {
            g.saveGState(); g.setAlpha(CGFloat(options.iconAlpha)); defer { g.restoreGState() }
            // ikon bunga 10 bingkai: `Interface.spm` gerakan 5 "メッセージアイコン（通常時）" (merah muda mengisi) / 6 "（既読時）" (abu-abu) — tiap bingkai 4 tik [K dari nama + data gerakan]
            let motion = assets.uiMotion(options.messageRead ? 6 : 5)
            if let doc = assets.spmDocument("Interface.spm"), motion >= 0, motion < doc.motions.count, !doc.motions[motion].frames.isEmpty {
                let frames = doc.motions[motion].frames
                if let part = frames[max(0, options.iconPhase) % frames.count].values.first.map({ Int($0) }), part >= 0, part < doc.parts.count {
                    drawUiPart(doc, part: part, at: isS ? SLayout.icon(assets) : iconCenter, in: g, assets: assets)
                }
            } else if let sheet = assets.image("messageicon.png"), let cell = sheet.cropping(to: CGRect(x: 0, y: 0, width: iconCell, height: iconCell)) {
                g.draw(cell, in: CGRect(x: (isS ? SLayout.icon(assets) : iconCenter).x - iconCell / 2, y: H - (isS ? SLayout.icon(assets) : iconCenter).y - iconCell / 2, width: iconCell, height: iconCell))
            }
        }
        // (label "0x15a: dugaan" dihapus: `0x15a` = pesan tanpa pembicara, terkonfirmasi klip asli)
    }

    /// Warna teks pesan menurut kelompok pembicara (`char.dat` kolom pertama → baris `FontColor.dat`; nilai 0…16 per kanal, ×16 = 0…255): isi bergradien dari warna itu (atas ×0,97, bawah ×0,63 — sama dengan gradien
    /// krem bawaan untuk "Other" = 16,16,16) dan tepi gelap = (11,15,5) + warna ×0,07 [V klip: isi dan tepi Momoyo cokelat-krem, Yukie hijau, Tesshin hijau pucat; angka D]. nil bila kelompok tak dikenal (gaya bawaan).
    static func messageTint(group: Int, options: Options, assets: GameAssets) -> ((CGColor, CGColor), CGColor)? {
        guard group >= 0, let rgb = options.fontColors[group] ?? assets.fontColorRGB(group), rgb.count >= 3 else { return nil }
        if rgb[0] >= 16, rgb[1] >= 16, rgb[2] >= 16 { return nil }          // putih (kelompok "Other"): gaya krem bawaan
        func ch(_ v: Int) -> Double { Double(min(255, max(0, v) * 16)) / 255 }
        let r = ch(rgb[0]), g = ch(rgb[1]), b = ch(rgb[2])
        func col(_ k: Double) -> CGColor { CGColor(red: min(1, r * k), green: min(1, g * k), blue: min(1, b * k), alpha: 1) }
        if assets.isMajikoiS { return ((col(0.975), col(0.63)), CGColor(red: 0.008 + r * 0.02, green: 0.024 + g * 0.02, blue: 0.036 + b * 0.02, alpha: 1)) }       // S: tepi hampir hitam (video Windows: (2,6,9)) [V]
        return ((col(0.975), col(0.63)), CGColor(red: 0.043 + r * 0.07, green: 0.059 + g * 0.07, blue: 0.02 + b * 0.07, alpha: 1))
    }

    /// Teks isi dengan font per run ukuran (`@sAABB`: tinggi font BB; sebelum run pertama = `baseFont`). Lebar sel AA diterapkan saat menggambar (`runSegments`), bukan di font.
    /// Majikoi S memakai "ＭＳ ゴシック" (lebar tetap): huruf setengah-lebar maju selebar 'n' dan huruf penuh dua kali lebar itu. Dibuat dengan kern per karakter pada font yang tersedia
    /// (skala horizontal `TextStyle.xScale` membuat 'n' = 11 px ⇒ setengah-lebar 11 px, penuh 22 px) [V klip asli: "<kalimat>" = 560 px / 51 huruf ≈ 11 px].
    static func applyFixedPitch(_ body: CFMutableAttributedString, range: CFRange, font: CTFont) {
        var nch: UniChar = 0x6E; var ng = CGGlyph(0); var advN = CGSize.zero
        guard CTFontGetGlyphsForCharacters(font, &nch, &ng, 1) else { return }
        _ = CTFontGetAdvancesForGlyphs(font, .horizontal, &ng, &advN, 1)
        let text = CFAttributedStringGetString(body) as NSString
        for p in range.location..<(range.location + range.length) {
            var u = text.character(at: p)
            if u == 0x0A || (0xD800...0xDFFF).contains(u) { continue }
            var g = CGGlyph(0), adv = CGSize.zero
            let target = (u < 0x80 || (0xFF61...0xFF9F).contains(u)) ? advN.width : advN.width * 2
            if CTFontGetGlyphsForCharacters(font, &u, &g, 1) { _ = CTFontGetAdvancesForGlyphs(font, .horizontal, &g, &adv, 1) } else { adv.width = target }
            var kern = Double(target - adv.width)
            if let num = CFNumberCreate(nil, .doubleType, &kern) { CFAttributedStringSetAttribute(body, CFRange(location: p, length: 1), kCTKernAttributeName, num) }
        }
    }

    static func plainLine(_ text: String, font: CTFont, fixed: Bool) -> CFAttributedString {
        let a = CFAttributedStringCreateMutable(nil, 0)!
        CFAttributedStringReplaceString(a, CFRange(location: 0, length: 0), text as CFString)
        CFAttributedStringSetAttribute(a, CFRange(location: 0, length: text.utf16.count), kCTFontAttributeName, font)
        if fixed, !text.isEmpty { applyFixedPitch(a, range: CFRange(location: 0, length: text.utf16.count), font: font) }
        return a
    }

    static func attributedBody(_ text: String, runs: [SizeRun], baseFont: CTFont, assets: GameAssets, fontChoice: Int = 0) -> CFAttributedString {
        let n = text.utf16.count
        let body = CFAttributedStringCreateMutable(nil, 0)!
        CFAttributedStringReplaceString(body, CFRange(location: 0, length: 0), text as CFString)
        CFAttributedStringSetAttribute(body, CFRange(location: 0, length: n), kCTFontAttributeName, baseFont)
        for (k, r) in runs.enumerated() {
            let end = k + 1 < runs.count ? runs[k + 1].offset : n
            let a = min(max(0, r.offset), n), b = min(max(a, end), n)
            if b > a { CFAttributedStringSetAttribute(body, CFRange(location: a, length: b - a), kCTFontAttributeName, assets.messageFont(size: CGFloat(r.size), choice: fontChoice)) }
        }
        if assets.isMajikoiS {
            var pos = 0
            while pos < n {
                var eff = CFRange()
                guard let f = CFAttributedStringGetAttribute(body, pos, kCTFontAttributeName, &eff) else { break }
                applyFixedPitch(body, range: CFRange(location: pos, length: eff.length), font: f as! CTFont)
                pos += max(1, eff.length)
            }
        }
        return body
    }

    /// Satu potongan teks dengan font dan skala horizontal sendiri.
    struct RunSegment { var range: CFRange; var font: CTFont; var k: CGFloat }

    /// Potong `range` menurut batas run `@sAABB`; tiap potongan memakai font ukuran BB dan skala horizontal yang membuat advans 'n' = AA/2 px (lebar sel, tidak bergantung tinggi) [V korpus: baris bertag
    /// `@s1826` baru muat dalam batas ±572 px bila lebar = 18/22 dari bawaan]. Tanpa run / AA tak diketahui: skala bawaan (lebar sel proporsional tinggi).
    static func runSegments(in range: CFRange, runs: [SizeRun], base: CTFont, assets: GameAssets, fontChoice: Int) -> [RunSegment] {
        let end = range.location + range.length
        var cuts = [range.location]
        for r in runs where r.offset > range.location && r.offset < end { cuts.append(r.offset) }
        cuts.append(end)
        var out: [RunSegment] = []
        for i in 0..<(cuts.count - 1) where cuts[i + 1] > cuts[i] {
            let pos = cuts[i]
            let run = runs.last { $0.offset <= pos }
            let font = run.map { assets.messageFont(size: CGFloat($0.size), choice: fontChoice) } ?? base
            let k: CGFloat
            if let aa = run?.cell, aa > 0 { k = TextStyle.xScale(for: font, cellHalf: CGFloat(aa) / 2) }
            else if assets.isMajikoiS { k = TextStyle.xScale(for: font, cellHalf: TextStyle.cellHalf) }       // S: sel setengah-lebar tetap 11 px (ukuran dasar 24, bukan 26)
            else { k = TextStyle.xScale(for: font) }
            out.append(RunSegment(range: CFRange(location: pos, length: cuts[i + 1] - pos), font: font, k: k))
        }
        return out
    }

    /// Baris pesan hasil tata letak CoreText. Penulis naskah memenggal semua baris sendiri (`@n`; korpus: 118.182 baris, maksimum ±572 px setelah lebar sel AA) ⇒ TIDAK ada pembungkus otomatis
    /// (lebar tata letak sangat besar); pembungkus 600 px yang dulu ditebak memenggal 466 pesan secara keliru.
    static func messageLines(_ m: MessageState, assets: GameAssets, fontChoice: Int = 0) -> (lines: [CTLine], body: CFAttributedString, font: CTFont) {
        let font = assets.messageFont(size: assets.isMajikoiS ? SLayout.bodySize(assets) : TextStyle.size, choice: fontChoice)
        let body = attributedBody(m.displayText, runs: m.displaySizeRuns, baseFont: font, assets: assets, fontChoice: fontChoice)
        let fs = CTFramesetterCreateWithAttributedString(body)
        let path = CGPath(rect: CGRect(x: 0, y: 0, width: 100_000, height: Double(height)), transform: nil)
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), path, nil)
        return ((CTFrameGetLines(frame) as! [CTLine]), body, font)
    }

    /// Lebar (px layar) rentang `r` pada `body`: jumlah lebar alami tiap potongan × skalanya.
    static func segmentsWidth(_ r: CFRange, body: CFAttributedString, runs: [SizeRun], base: CTFont, assets: GameAssets, fontChoice: Int) -> Double {
        runSegments(in: r, runs: runs, base: base, assets: assets, fontChoice: fontChoice).reduce(0.0) { acc, seg in
            guard let sub = CFAttributedStringCreateWithSubstring(nil, body, seg.range) else { return acc }
            return acc + CTLineGetTypographicBounds(CTLineCreateWithAttributedString(sub), nil, nil, nil) * Double(seg.k)
        }
    }

    /// Lebar tiap baris pesan dalam piksel layar.
    static func messageLineWidths(_ m: MessageState, assets: GameAssets, fontChoice: Int = 0) -> [Double] {
        let (lines, body, font) = messageLines(m, assets: assets, fontChoice: fontChoice)
        return lines.map { segmentsWidth(CTLineGetStringRange($0), body: body, runs: m.displaySizeRuns, base: font, assets: assets, fontChoice: fontChoice) }
    }

    /// Menggambar `range` (satuan UTF-16 di dalam teks, harus berada di `line`) per potongan run: tebal tepi, isi, lebar huruf dan gradien `drawStyled` bergantung pada ukuran font dan lebar sel,
    /// jadi huruf 26 px tidak boleh ikut parameter font 40 px dari simbol besar `@s4040` di baris yang sama (laporan "tulisan jadi tebal/sempit kalau ada simbol"). Potongan diletakkan berurutan:
    /// x berikutnya = x sebelumnya + lebar alami potongan × skalanya.
    /// Perubahan warna `@iNN` yang sudah diselesaikan: sejak `offset` memakai `tint` (nil = gaya bawaan).
    struct InkTint { var offset: Int; var tint: ((CGColor, CGColor), CGColor)? }

    static func drawRuns(line: CTLine, body: CFAttributedString, range: CFRange, runs: [SizeRun], base: CTFont, assets: GameAssets, fontChoice: Int, x: Double, baseline: Double, in g: CGContext,
                         gradient: (CGColor, CGColor)? = nil, outline: CGColor? = nil, style: GlyphStyle = .standard, inks: [InkTint] = []) {
        let lineStart = CTLineGetStringRange(line).location
        var cursor = range.location > lineStart ? segmentsWidth(CFRange(location: lineStart, length: range.location - lineStart), body: body, runs: runs, base: base, assets: assets, fontChoice: fontChoice) : 0.0     // bagian baris sebelum `range` (mis. huruf yang sudah tampil penuh)
        for seg in runSegments(in: range, runs: runs, base: base, assets: assets, fontChoice: fontChoice) {
            // tiap segmen dipecah lagi di batas `@iNN` (warna berganti di tengah pesan)
            var cuts = [seg.range.location]
            for ink in inks where ink.offset > seg.range.location && ink.offset < seg.range.location + seg.range.length { cuts.append(ink.offset) }
            cuts.append(seg.range.location + seg.range.length)
            for k in 0..<(cuts.count - 1) {
                let r = CFRange(location: cuts[k], length: cuts[k + 1] - cuts[k])
                guard r.length > 0, let sub = CFAttributedStringCreateWithSubstring(nil, body, r) else { continue }
                var grad = gradient, out = outline
                if let ink = inks.last(where: { $0.offset <= r.location }) { grad = ink.tint?.0; out = ink.tint?.1 }
                let l = CTLineCreateWithAttributedString(sub)
                drawStyled(l, font: seg.font, x: x + cursor, baseline: baseline, in: g, gradient: grad, outline: out, style: style, xScale: seg.k)
                cursor += CTLineGetTypographicBounds(l, nil, nil, nil) * Double(seg.k)
            }
        }
    }


    /// Jarak vertikal tiap baris dari baris pertama (px). Exe (`FUN_0046b8d0`, `@n`): `y += tinggi font saat ini (BB dari @sAABB) + jarak baris (0x18c)`, jadi baris kosong `@s1515`
    /// hanya memajukan 15 + 12 px, bukan satu baris penuh (38) [V kode exe]. Jarak baris = `lineHeight − ukuran dasar` (38 − 26 = 12; nilai 0x18c bawaan tidak dibaca dari exe, dugaan-kuat).
    /// Letak huruf terhadap puncak baris tidak bergantung ukuran font (sama seperti sebelumnya; selisih ukuran 25 vs 26 < 1 px) [D].
    static func lineTops(lines: [CTLine], text: String, runs: [SizeRun], isS: Bool = false, sBase: Double = 30, sGap: Double = 4) -> [Double] {
        var out: [Double] = [], acc = 0.0
        let ns = text as NSString
        for line in lines {
            out.append(acc)
            let r = CTLineGetStringRange(line)
            let end = r.location + r.length
            let nl = end > r.location && ns.character(at: end - 1) == 0x0A ? end - 1 : end      // posisi karakter Enter (ukuran yang berlaku saat Enter)
            if isS {       // S: jarak = tinggi huruf baris itu + jarak tabel (4) [V `system.dat` 649; rekaman: 34 untuk tinggi 30, 31 untuk 27]
                acc += Double(runs.last { $0.offset <= nl }?.size ?? Int(sBase)) + sGap
                continue
            }
            let bb = runs.last { $0.offset <= nl }?.size ?? Int(TextStyle.size)
            acc += Double(bb) + (lineHeight - Double(TextStyle.size))
        }
        return out
    }

    /// Font terbesar pada rentang `line` (untuk tepi/gradien `drawStyled`).
    static func dominantFont(of line: CTLine, body: CFAttributedString, base: CTFont) -> CTFont {
        let r = CTLineGetStringRange(line)
        guard r.length > 0, r.location + r.length <= CFAttributedStringGetLength(body) else { return base }
        var best = base, pos = r.location
        while pos < r.location + r.length {
            var eff = CFRange()
            if let f = CFAttributedStringGetAttribute(body, pos, kCTFontAttributeName, &eff) {
                let font = f as! CTFont
                if CTFontGetSize(font) > CTFontGetSize(best) { best = font }
            }
            pos = max(pos + 1, eff.location + eff.length)
        }
        return best
    }

    /// Bagian baris yang sudah tampil (mesin ketik): `shown` satuan UTF-16 dari seluruh teks. nil bila belum ada yang tampil. Atribut font tiap run dipertahankan.
    static func visiblePart(of line: CTLine, body: CFAttributedString, shown: Int) -> CTLine? {
        let r = CTLineGetStringRange(line)
        let vis = min(r.length, max(0, shown - r.location))
        if vis >= r.length { return line }
        if vis <= 0 { return nil }
        guard let sub = CFAttributedStringCreateWithSubstring(nil, body, CFRange(location: r.location, length: vis)) else { return nil }
        return CTLineCreateWithAttributedString(sub)
    }

    // MARK: bar kontrol (CControlBar)

    /// Bar kontrol: `controlbar.png` di (system.dat kolom 187 = 195, 600 − tinggi) dan tombol `button.dat` 3…13 relatif ke bar; gambar dari `Interface.spm`
    /// lewat id gerakan → bagian. Posisi akhir bar = alas layar (y awal 600 di exe lalu naik; DUGAAN); keadaan tombol kunci = "tidak terkunci" (dugaan).
    static func drawToolbar(in g: CGContext, assets: GameAssets, yOffset: Double = 0, locked: Bool = false) {
        guard let doc = assets.spmDocument("Interface.spm"), let barPart = assets.uiPartIndex(of: 32, in: doc), let barCell = doc.parts[barPart].cells.first else { return }
        let barX = assets.barX(.control), barH = Double(barCell.dest.height), barY = Double(height) - barH + yOffset
        drawUiPart(doc, part: barPart, at: CGPoint(x: barX, y: barY), in: g, assets: assets)
        for id in 3...13 where id < assets.buttonRows.count {
            let row = assets.buttonRows[id]
            let motion = id == 3 ? (locked ? row.motion : (row.altMotion >= 0 ? row.altMotion : row.motion)) : row.motion
            guard let part = assets.uiPartIndex(of: motion, in: doc) else { continue }
            drawUiPart(doc, part: part, at: CGPoint(x: barX + Double(row.x), y: barY + Double(row.y)), in: g, assets: assets)
        }
    }

    /// Kotak klik tombol bar kontrol (id `button.dat` 3…13) pada kanvas 800×600 (sumbu y ke bawah).
    public static func toolbarButtonRects(assets: GameAssets) -> [(id: Int, rect: CGRect)] {
        guard let doc = assets.spmDocument("Interface.spm"), let barPart = assets.uiPartIndex(of: 32, in: doc), let barCell = doc.parts[barPart].cells.first else { return [] }
        let barX = assets.barX(.control), barY = Double(height) - Double(barCell.dest.height)
        var out: [(Int, CGRect)] = []
        for id in 3...13 where id < assets.buttonRows.count {
            let row = assets.buttonRows[id]
            let motion = row.altMotion >= 0 && id == 3 ? row.altMotion : row.motion
            guard let part = assets.uiPartIndex(of: motion, in: doc), let c = doc.parts[part].cells.first else { continue }
            out.append((id, CGRect(x: barX + Double(row.x), y: barY + Double(row.y), width: Double(c.dest.width), height: Double(c.dest.height))))
        }
        return out
    }

    /// Gambar semua sel bagian `.spm` dengan titik acuan sudut kiri-atas `at` (bagian UI memakai dest mulai (0,0)).
    static func drawUiPart(_ doc: SpmDocument, part: Int, at p: CGPoint, in g: CGContext, assets: GameAssets) {
        for c in doc.parts[part].cells {
            guard let nm = doc.pngName(c), var img = assets.image(nm) else { continue }
            let full = CGRect(x: 0, y: 0, width: img.width, height: img.height)
            let src = CGRect(x: Int(c.src.left), y: Int(c.src.top), width: c.src.width, height: c.src.height).intersection(full)
            if src != full, src.width > 0, src.height > 0, let cut = img.cropping(to: src) { img = cut }
            g.draw(img, in: CGRect(x: p.x + Double(c.dest.left), y: Double(height) - (p.y + Double(c.dest.top)) - Double(c.dest.height), width: Double(c.dest.width), height: Double(c.dest.height)))
        }
    }

    // MARK: tombol pilihan (0xa9)

    /// Tombol pilihan: `selectmenu.png` irisan-tiga (bagian 99/100/101 `Interface.spm`: tutup kiri 8, tengah 32 diulang, tutup kanan 8; tinggi 47) dan label
    /// berfont game. Ukuran/jarak dari `CSelectMenuManager_ctor` (jarak 50, lebar max(300, …)). Warna teks DUGAAN (Asli-D tidak terlampir): kuning-hijau bertepi gelap.
    public static func choiceButtonImage(label text: String, width w: Int, assets: GameAssets, chosen: Bool = false) -> CGImage? {
        guard let doc = assets.spmDocument("Interface.spm"), doc.parts.count > 101 || assets.isMajikoiS,
              let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGContext(data: nil, width: w, height: 47, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.interpolationQuality = .none
        func slice(_ part: Int) -> CGImage? {
            guard let c = doc.parts[part].cells.first, let nm = doc.pngName(c), let img = assets.image(nm) else { return nil }
            return img.cropping(to: CGRect(x: Int(c.src.left), y: Int(c.src.top), width: c.src.width, height: c.src.height))
        }
        // Majikoi S: `Interface.spm` berbeda; tombol = `selectmenu.png` 55×50 (tutup kiri 10, tengah 35, tutup kanan 10; 3 baris terbawah = bayangan, terpotong ke tinggi 47) [V banding video]
        var capped: (l: CGImage, m: CGImage, r: CGImage, h: Int)?
        if assets.isMajikoiS, let sm = assets.image("selectmenu.png"), sm.width == 55,
           let l = sm.cropping(to: CGRect(x: 0, y: 0, width: 10, height: sm.height)), let m = sm.cropping(to: CGRect(x: 27, y: 0, width: 1, height: sm.height)), let r = sm.cropping(to: CGRect(x: 45, y: 0, width: 10, height: sm.height)) {
            capped = (l, m, r, sm.height)
        }
        guard let (l, m, r, ph) = capped ?? { () -> (CGImage, CGImage, CGImage, Int)? in
            guard let l = slice(99), let m = slice(100), let r = slice(101) else { return nil }
            return (l, m, r, 47)
        }() else { return nil }
        let oy = 47 - ph       // baris atas digambar tepat di tepi atas; kelebihan di bawah terpotong
        g.draw(l, in: CGRect(x: 0, y: oy, width: l.width, height: ph))
        g.draw(r, in: CGRect(x: w - r.width, y: oy, width: r.width, height: ph))
        var x = l.width
        if m.width == 1 { g.draw(m, in: CGRect(x: x, y: oy, width: w - l.width - r.width, height: ph)); x = w }       // S: tengah = satu kolom yang diregangkan (tanpa sambungan)
        while x < w - r.width {
            let cw = min(m.width, w - r.width - x)
            if let part = cw == m.width ? m : m.cropping(to: CGRect(x: 0, y: 0, width: cw, height: m.height)) { g.draw(part, in: CGRect(x: x, y: oy, width: cw, height: ph)) }
            x += m.width
        }
        // label (rata tengah)
        let font = assets.font(size: TextStyle.size)
        let line = CTLineCreateWithAttributedString(plainLine(text, font: font, fixed: assets.isMajikoiS))
        let k = TextStyle.xScale(for: font)
        let tw = CTLineGetTypographicBounds(line, nil, nil, nil) * Double(k)
        var top = CGColor(red: 235 / 255, green: 246 / 255, blue: 130 / 255, alpha: 1), bottom = CGColor(red: 170 / 255, green: 205 / 255, blue: 60 / 255, alpha: 1)
        if chosen { top = CGColor(red: 214 / 255, green: 214 / 255, blue: 214 / 255, alpha: 1); bottom = CGColor(red: 140 / 255, green: 140 / 255, blue: 140 / 255, alpha: 1) }      // pilihan yang sudah pernah dipilih = abu-abu [laporan pemain; nilai warna D]
        drawStyled(line, font: font, x: assets.isMajikoiS ? 16 : (Double(w) - tw) / 2, baseline: 47 - 29, in: g, gradient: (top, bottom))      // S: rata kiri [V video]
        return g.makeImage()
    }
}
