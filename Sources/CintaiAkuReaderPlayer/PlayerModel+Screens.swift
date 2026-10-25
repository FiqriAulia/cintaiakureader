import Foundation
import CoreGraphics
import CintaiAkuReader

// Bar simpan kanan, menu Muat/Simpan, dialog konfirmasi: orkestrasi di atas `SaveStore`/`SaveUI` (fase 10 langkah 2; docs/script-format.md §26).
enum BGMPopup { static let total = 300 }

extension PlayerModel {
    public static let hoverStripWidth = 30.0           // system.dat kolom 42 = 30 [V]

    /// Salah satu layar sistem (menu, Config, galeri) atau dialog sedang menutupi kanvas: lapisan tombol SwiftUI di bawahnya tidak boleh menerima klik.
    public var screenOpen: Bool { if case .waitingMovie = engine.status { return true }; return menu != nil || config != nil || gallery != nil || dialog != nil || backlog != nil || lab != nil || launcher != nil }

    /// Bar mode auto/skip tampak selama mode itu aktif dan tidak ada layar sistem / bar kontrol di atasnya.
    var modeBarVisible: Bool { (autoMode || skipMode) && !screenOpen && toolbarSlide == 0 }

    /// Klik pada bar mode: kunci (hanya tampilan), keluar mode, penggeser; true bila dipakai.
    func handleModeBar(_ p: CGPoint) -> Bool {
        guard modeBarVisible else { return false }
        let skip = skipMode, assets = engine.assets, id = ModeBarUI.ids(skip: skip)
        switch GameUI.hit(ModeBarUI.widgets(skip: skip, assets: assets), at: p)?.id {
        case .bar(let i)? where i == id.lock: modeBarLocked.toggle()
        case .bar(let i)? where i == id.exit: if skip { skipMode = false } else { autoMode = false }
        case .slider?:
            modeBarDrag = true; setModeSpeed(ModeBarUI.value(at: p.x, skip: skip, assets: assets))
        default: return false
        }
        refresh(); return true
    }

    func setModeSpeed(_ v: Int) {
        var st = settings
        if skipMode { st.skipSpeed = v } else { st.autoSpeed = v }
        settings = st
    }

    /// Bar sistem (kembali ke judul / keluar / tutup menu) di bawah layar menu, Config, dan galeri (bukan viewer CG).
    var systemBarVisible: Bool { menu != nil || config != nil || (gallery != nil && gallery?.viewer == nil && gallery?.sStyle != true) }

    /// Tangani klik pada bar sistem; true bila dipakai.
    func handleSystemBar(_ p: CGPoint) -> Bool {
        guard systemBarVisible, case .bar(let id)? = GameUI.hit(SystemBarUI.widgets(assets: engine.assets), at: p)?.id else { return false }
        switch id {
        case 29: if menu != nil { closeMenu() } else if config != nil { closeConfig() } else { closeGallery() }
        case 27: requestConfirm(kind: 9, detail: "", action: .returnToTitle) { returnToTitle() }
        case 28: requestConfirm(kind: 10, detail: "", action: .quitGame) { quitGame() }
        default: return false
        }
        return true
    }

    /// Keluar game: tutup semua layar (menu/Config/galeri) lalu jalankan jalur keluar `act_r` (§11.9); sesudah skrip keluar selesai (`.quit`) aplikasi ditutup lewat `onQuit`.
    func quitGame() {
        menu = nil; config = nil; gallery = nil; lab = nil; dialog = nil; engine.stopPreviewBGM()
        autoMode = false; skipMode = false
        exitGame()
    }

    /// Kembali ke judul: tutup semua layar dan jalankan slot boot 1 (`system.dat` kolom 67/68) [V slot].
    func returnToTitle() {
        menu = nil; config = nil; gallery = nil; lab = nil; dialog = nil; engine.stopPreviewBGM()
        autoMode = false; skipMode = false
        engine.boot(slot: 1); refresh()
    }

    // MARK: sinkronisasi dan gambar

    /// Menu judul "CONTINUE" (`0x3`) menampilkan menu Muat penuh di kanvas.
    /// Antrean putar mesin → indeks butir untuk balon (mode sama dengan antrean saja).
    func queueItems(for mode: GalleryMode) -> [Int] {
        guard mode.rawValue == engine.galleryQueueMode else { return [] }
        return engine.galleryQueue.compactMap { mode == .event ? galleryData.event.firstIndex(of: $0) : (mode == .music ? galleryData.music.firstIndex(of: $0) : $0) }
    }

    func syncScreens() {
        if var g = gallery { let q = queueItems(for: g.mode); if g.queue != q { g.queue = q; gallery = g } }
        if case .waitingScreen(.load) = engine.status, menu == nil { menu = SaveMenuState(mode: .load); dialog = nil }
        if case .waitingScreen(.config) = engine.status, config == nil { config = ConfigScreenState(); dialog = nil }
        if case .waitingScreen(.gallery(let f)) = engine.status, gallery == nil, let m = GalleryMode(rawValue: f) { var g = GalleryState(mode: m); g.sStyle = engine.assets.isMajikoiS; g.slideshowSpeed = settings.slideshowSpeed; gallery = g; dialog = nil }
    }

    /// Bar kanan terbuka selama permainan (`g_AppMode & 0x401`, UI aktif) bila opsi menyala dan penunjuk ada di 30 px kanan atau bar dikunci [V `FUN_00482760`].
    var barShouldOpen: Bool {
        guard barAllowed else { return false }
        if saveBar.locked { return true }
        guard let p = pointer else { return false }
        return saveBar.isVisible ? SaveUI.barHotRect(saveBar).contains(p) : p.x >= SceneRenderer.width.d - Self.hoverStripWidth
    }

    /// Syarat bar quicksave kanan boleh muncul (tanpa memandang posisi pointer).
    /// Majikoi S: layar yang digambar `system.bin` (logo, tanggal lahir, judul, submenu Extras) tidak memakai bar kontrol maupun bar simpan [laporan pemain].
    var inSystemScreen: Bool { engine.profile == .majikoiS && engine.currentScriptName.lowercased() == "system.bin" }

    var barAllowed: Bool {
        guard !inSystemScreen, settings.quicksaveEnabled, engine.uiEnabled, menu == nil, dialog == nil, config == nil, gallery == nil, !showBacklog else { return false }
        switch engine.status { case .waitingClick, .waitingChoice, .waitingMenu, .waitingEffect, .running: return true; default: return false }
    }

    public enum EdgeBar { case control, quickSave }

    /// iPad: ketukan di area hitam di luar kanvas 4:3 (kiri = bar kontrol, kanan = bar quicksave) menahan/melepas bar (setara tombol kunci) tanpa mengenai game,
    /// jadi tidak ada salah-ketuk ke adegan. true bila ada yang berubah.
    @discardableResult
    public func toggleEdgeBar(_ bar: EdgeBar) -> Bool {
        switch bar {
        case .control:
            guard toolbarLocked || toolbarAllowed else { return false }
            toolbarLocked.toggle()
        case .quickSave:
            guard saveBar.locked || barAllowed else { return false }
            saveBar.locked.toggle()
        }
        refresh(); return true
    }

    /// Sentuhan di strip 30 px kanan saat bar quicksave belum terlihat = memunculkan bar (setara menggerakkan mouse ke tepi kanan), BUKAN klik; true bila dipakai.
    public func revealSaveBarForTouch(_ p: CGPoint) -> Bool {
        guard p.x >= SceneRenderer.width.d - Self.hoverStripWidth, barAllowed, !saveBar.isVisible, !saveBar.locked else { return false }
        pointerMoved(p)
        return true
    }

    /// Setelah jari diangkat, pointer tetap di tepi bawah/kanan supaya bar yang baru muncul tidak langsung menutup.
    public static func touchKeepsPointer(_ p: CGPoint) -> Bool { p.y >= toolbarBand || p.x >= SceneRenderer.width.d - hoverStripWidth || (p.x <= hoverStripWidth && p.y >= QuickPanelUI.originY) }

    /// Bar kontrol bawah terbuka: opsi menyala, tidak ada layar menutupi, pointer di 30 px terakhir bawah (atau bar sedang terbuka dan pointer masih di atasnya) atau dikunci (tombol 3).
    var toolbarShouldOpen: Bool {
        guard toolbarAllowed else { return false }
        if toolbarLocked { return true }
        guard let p = pointer else { return false }
        return p.y >= Self.toolbarBand
    }

    /// Syarat bar kontrol boleh muncul (tanpa memandang posisi pointer).
    var toolbarAllowed: Bool {
        guard !inSystemScreen, settings.showToolbar, engine.uiEnabled, !screenOpen, !messageHidden, !showBacklog else { return false }
        // selama AUTO/SKIP aktif bar kontrol TIDAK dipicu pointer di bawah: bar mode menempati area yang sama dan harus tetap bisa diklik untuk mematikan mode [permintaan pemakai]
        guard !autoMode, !skipMode else { return false }
        switch engine.status { case .waitingClick, .waitingChoice, .waitingMenu, .waitingEffect, .running: return true; default: return false }
    }

    /// Pita 30 px di dasar kanvas tempat pointer memunculkan bar kontrol.
    static var toolbarBand: Double { SceneRenderer.height.d - 30 }

    /// Sentuhan di pita dasar saat bar kontrol belum terlihat = memunculkan bar (setara menggerakkan mouse ke bawah), BUKAN klik; true bila sentuhan dipakai.
    /// Di iPad tidak ada "gerak tanpa klik", jadi tanpa ini bar kontrol tidak terjangkau.
    public func revealToolbarForTouch(_ p: CGPoint) -> Bool {
        guard p.y >= Self.toolbarBand, toolbarAllowed, toolbarSlide == 0, !toolbarLocked else { return false }
        pointerMoved(p)
        return true
    }

    /// Panel pengaturan cepat boleh dipakai: Majikoi S, opsi menyala (Config 95/96), tidak ada layar/dialog di atas adegan, pesan terlihat.
    var quickPanelAllowed: Bool {
        guard engine.profile == .majikoiS, QuickPanelUI.enabled(settings), !inSystemScreen, engine.uiEnabled, !screenOpen, !messageHidden, !showBacklog, dialog == nil else { return false }
        switch engine.status { case .waitingClick, .waitingChoice, .waitingMenu, .waitingEffect, .running: return true; default: return false }
    }

    /// Panel terbuka selama pointer ada di persegi panel (atau penggeser sedang diseret).
    var quickShouldOpen: Bool {
        guard quickPanelAllowed else { return false }
        if quickDrag != nil { return true }
        guard let p = pointer else { return false }
        return QuickPanelUI.sensor.contains(p)
    }

    /// iPad: sentuhan di strip 30 px kiri (sebelah bawah) saat panel belum terlihat memunculkan panel, bukan klik.
    public func revealQuickPanelForTouch(_ p: CGPoint) -> Bool {
        guard engine.profile == .majikoiS, p.x <= Self.hoverStripWidth, p.y >= QuickPanelUI.originY, quickPanelAllowed, quickSlide == 0 else { return false }
        pointerMoved(p)
        return true
    }

    /// Klik di panel pengaturan cepat; true bila panel terlihat dan titik ada di persegi panel (klik tidak diteruskan ke adegan).
    func handleQuickPanel(_ p: CGPoint) -> Bool {
        guard quickSlide > 0, QuickPanelUI.rect(slide: quickSlide).contains(p) else { return false }
        let assets = engine.assets
        guard let item = QuickPanelUI.hit(p, slide: quickSlide, assets: assets) else { return true }
        var st = settings
        switch item {
        case .screen(let i): ConfigStore.selectRadio(&st, group: QuickPanelUI.screenGroup[0], ids: QuickPanelUI.screenGroup, index: i)
        case .skip(let i): ConfigStore.selectRadio(&st, group: QuickPanelUI.skipGroup[0], ids: QuickPanelUI.skipGroup, index: i)
        case .slider(let row):
            quickDrag = row
            if let v = QuickPanelUI.value(row: row, at: p.x, slide: quickSlide, assets: assets) { ConfigStore.setSlider(&st, v.id, v.value, max: v.max) }
        case .disable: QuickPanelUI.disable(&st); quickHover = nil
        }
        if st != settings { settings = st }
        refresh(); return true
    }

    /// Id tombol bar kontrol (3…13) di titik `p` bila bar terlihat.
    func toolbarHit(_ p: CGPoint) -> Int? {
        guard toolbarSlide > 0 else { return nil }
        let off = (1 - toolbarSlide) * 30
        return SceneRenderer.toolbarButtonRects(assets: engine.assets).first { $0.rect.offsetBy(dx: 0, dy: off).contains(p) }?.id
    }

    func composeUI(over base: CGImage?) -> CGImage? {
        let assets = engine.assets
        guard launcher != nil || lab != nil || menu != nil || config != nil || gallery != nil || backlog != nil || saveBar.isVisible || modeBarVisible || dialog != nil || infoText != nil || bgmPopup != nil || toolbarHover != nil || quickSlide > 0, let g = GameUI.makeContext() else { return base }
        if let ls = launcher { SceneLauncherUI.draw(ls, assets: assets, in: g) }
        else if let l = lab { EffectLabUI.draw(l, assets: assets, in: g) }
        else if let b = backlog { BacklogUI.draw(b, entries: engine.backlog, scene: base, assets: assets, in: g) }
        else if let m = menu { SaveUI.drawMenu(m, store: store, newest: newestSlot, scene: base, assets: assets, in: g) }
        else if let c = config { ConfigUI.draw(c, settings: settings, controls: configControls, scene: base, assets: assets, in: g); if !assets.isMajikoiS { EffectLabUI.drawEntry(in: g, assets: assets) } }
        else if let gs = gallery { GalleryUI.draw(gs, data: galleryData, flags: engine.flagTables, assets: assets, scene: base, in: g, viewer: viewerImage(gs)) }
        else {
            if let b = base { g.draw(b, in: CGRect(x: 0, y: 0, width: GameUI.W, height: GameUI.H)) }
            if saveBar.isVisible { SaveUI.drawBar(saveBar, store: store, newest: newestSlot, in: g, assets: assets) }
        }
        if screenFade > 0 { g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: CGFloat(screenFade) / 12)); g.fill(CGRect(x: 0, y: 0, width: GameUI.W, height: GameUI.H)) }
        if let t = infoText {
            // `CInfoMessage`: kotak biru-abu tembus di kiri-bawah (klip asli ±0…145 × 574…600), teks hijau tebal bertepi gelap [V klip; warna K]
            let alpha = CGFloat(min(1, Double(infoFrames) / 30))
            let w = GameUI.measure(t, size: 18, assets: assets) + 18
            g.saveGState(); g.setAlpha(alpha)
            let r = CGRect(x: 0, y: 0, width: w, height: 26)               // CG: bawah layar
            g.setFillColor(CGColor(red: 0.27, green: 0.31, blue: 0.43, alpha: 0.82)); g.fill(r)
            g.setStrokeColor(CGColor(red: 0.12, green: 0.14, blue: 0.25, alpha: 1)); g.setLineWidth(1); g.stroke(r.insetBy(dx: 0.5, dy: 0.5))
            GameUI.text(t, x: 9, top: GameUI.H - 25, size: 18, in: g, assets: assets, gradient: (CGColor(red: 0.45, green: 1, blue: 0.35, alpha: 1), CGColor(red: 0.1, green: 0.78, blue: 0.1, alpha: 1)))
            g.restoreGState()
        }
        if let b = bgmPopup, menu == nil, config == nil, gallery == nil {
            let alpha = CGFloat(min(1, Double(b.frames) / 40, Double(BGMPopup.total - b.frames) / 20))
            g.saveGState(); g.setAlpha(max(0, alpha))
            if let d = assets.spmDocument("PlayBGMName.spm"), b.index < d.parts.count, let c = d.parts[b.index].cells.first {
                GameUI.drawNamePart(file: "PlayBGMName.spm", index: b.index, at: CGPoint(x: GameUI.W - Double(c.dest.width) - 12, y: 10), in: g, assets: assets)
            }
            g.restoreGState()
        }
        if systemBarVisible { SystemBarUI.draw(in: g, assets: assets, hover: sysBarHover) }
        if quickSlide > 0, !screenOpen {
            QuickPanelUI.draw(slide: quickSlide, settings: settings, hover: quickHover, in: g, assets: assets)
            if settings.tooltips, let h = quickHover, let p = pointer { let t = QuickPanelUI.help(h, assets: assets); if !t.isEmpty { ConfigUI.drawHelp(t, near: CGPoint(x: p.x, y: p.y - 60), in: g, assets: assets) } }
        }
        if modeBarVisible { ModeBarUI.draw(skip: skipMode, locked: modeBarLocked, speed: skipMode ? settings.skipSpeed : settings.autoSpeed, hover: sysBarHover, in: g, assets: assets) }
        if settings.tooltips, let h = toolbarHover, toolbarSlide > 0, !screenOpen, let p = pointer, h < assets.buttonRows.count, !assets.buttonRows[h].help.isEmpty {
            ConfigUI.drawHelp(assets.buttonRows[h].help, near: CGPoint(x: p.x, y: p.y - 60), in: g, assets: assets)
        }
        if let (text, rect) = tooltipTarget() { GameUI.tooltip(text, above: rect, in: g, assets: assets) }
        if let d = dialog { DialogUI.draw(d, in: g, assets: assets) }
        return g.makeImage()
    }

    /// Tooltip tombol di bawah penunjuk (bar sistem, menu simpan/muat, tombol bawah Config) bila opsi "Help" menyala; berpusat di atas tombol [V klip asli].
    func tooltipTarget() -> (String, CGRect)? {
        guard settings.tooltips, dialog == nil, let p = pointer else { return nil }
        let assets = engine.assets
        if systemBarVisible, let w = GameUI.hit(SystemBarUI.widgets(assets: assets), at: p), !w.help.isEmpty { return (w.help, w.rect) }
        if let m = menu, let w = GameUI.hit(SaveUI.menuWidgets(m, assets: assets), at: p), !w.help.isEmpty { return (w.help, w.rect) }
        if config != nil, let w = GameUI.hit(ConfigUI.chromeWidgets(assets: assets), at: p), !w.help.isEmpty { return (w.help, w.rect) }
        return nil
    }

    /// Satu langkah jam UI; true bila gambar perlu dibuat ulang.
    @discardableResult
    /// Kecepatan slideshow digeser di viewer → disimpan di pengaturan.
    func syncSlideshowSpeed(_ gs: GalleryState) {
        if gs.slideshowSpeed != settings.slideshowSpeed { var st = settings; st.slideshowSpeed = gs.slideshowSpeed; settings = st }
    }

    func stepUI(frames n: Int) -> Bool {
        var changed = false
        if engine.profile == .majikoiS {
            let open = gallery != nil || menu != nil || config != nil
            if open, !screenWasOpen { screenFade = 12; changed = true }
            screenWasOpen = open
            if screenFade > 0 { screenFade = max(0, screenFade - n); changed = true }
        }
        if engine.profile == .majikoiS, launcher == nil, engine.status == .ended { bootSTitle(); return true }
        if let l = lab { l.engine.advance(frames: n); changed = true }
        if gallery?.mode == .music, let next = engine.musicQueueTick(frames: n), var gs = gallery, let k = galleryData.music.firstIndex(of: next) { gs.playing = galleryData.music[k]; gallery = gs; changed = true }
        if var gs = gallery, gs.slideshowTick(frames: n, data: galleryData, flags: engine.flagTables) { gallery = gs; changed = true }
        if engine.pendingAutoSave, engine.status == .waitingClick, menu == nil { engine.pendingAutoSave = false; performAutoSave(); changed = true }
        if let sv = engine.choiceAutoSave { engine.choiceAutoSave = nil; performAutoSave(sv); changed = true }
        let before = saveBar
        saveBar.step(frames: n, open: barShouldOpen, speedFrames: menuAnimFrames)
        if saveBar != before { changed = true }
        let ts = toolbarSlide, step = Double(n) / Double(menuAnimFrames)
        toolbarSlide = toolbarShouldOpen ? min(1, ts + step) : max(0, ts - step)
        if toolbarSlide != ts { changed = true }
        let qs = quickSlide
        quickSlide = quickShouldOpen ? min(1, qs + step) : max(0, qs - step)
        if quickSlide != qs { changed = true }
        if quickSlide == 0, quickHover != nil || quickDrag != nil { quickHover = nil; quickDrag = nil; changed = true }
        if infoFrames > 0 { infoFrames -= n; changed = true; if infoFrames <= 0 { infoText = nil } }
        // nama BGM: tampil saat lagu berganti bila opsi menyala
        // pemicu: lagu berganti ATAU objek BGM baru dimulai (lagu sama dihentikan lalu diputar lagi dalam satu langkah skrip tidak mengubah nama)
        let cur = engine.scene.bgm, starts = engine.bgmStarts
        if cur != lastBGMName || starts != lastBGMStarts {
            lastBGMName = cur; lastBGMStarts = starts
            if cur != nil, settings.bgmNames, let i = engine.bgmId { bgmPopup = (i, BGMPopup.total) }
            changed = true
        }
        if var b = bgmPopup { b.frames -= n; bgmPopup = b.frames > 0 ? b : nil; changed = true }
        return changed
    }

    func showInfo(_ t: String) { guard settings.infoMessages else { return }; infoText = t; infoFrames = 150 }
    /// Pesan bar kiri-bawah: Majikoi S memakai teks Jepang asli exe (tambalan Inggris tidak menerjemahkannya) [V rekaman: オートセーブしました / N番にセーブしました / 最初に戻りました; lainnya D].
    func info(_ en: String, ja: String) { showInfo(engine.profile == .majikoiS ? ja : en) }     // opsi Config 80/81

    /// Simpan otomatis (`0x2c`): geser riwayat 101…109 → 102…110 (exe memindahkan berkas `Save%03d.dat` satu nomor ke atas, `Func_2c_AutoSave`) lalu tulis ke 101; pesan "autosave completed." [V].
    /// `save` diberikan untuk simpan otomatis di menu pilihan (keadaan sebelum menu); tanpa itu menyimpan keadaan sekarang.
    func performAutoSave(_ save: PlayerEngine.SaveFile? = nil) {
        guard let sv = save ?? engine.makeSave() else { return }
        for s in stride(from: SaveStore.normalCount + SaveStore.autoCount - 1, through: SaveStore.normalCount + 1, by: -1) { store.move(from: s, to: s + 1) }
        let shot = SceneRenderer.composite(engine.scene, assets: engine.assets, options: .init(waitIcon: false, toolbar: false)).flatMap { SaveStore.makeThumbnail(from: $0) }
        try? store.write(SaveStore.normalCount + 1, save: sv, meta: SaveMeta(date: Date(), title: judul()), thumbnail: shot)
        info("autosave completed.", ja: "オートセーブしました")
    }

    /// Frame animasi bar/menu: `(0x20 − DAT_00632ac8) × 8 / 16`, minimal 1 (`FUN_00482450`) [V]; 8 frame pada kecepatan 16.
    var menuAnimFrames: Int { max(1, (32 - settings.menuSpeed) * 8 / 16) }

    // MARK: menu

    /// Gambar CG layar penuh untuk viewer galeri (di-cache per indeks visual).
    func viewerImage(_ s: GalleryState) -> CGImage? {
        guard let v = s.viewer, v.pos < v.variants.count else { return nil }
        let idx = v.variants[v.pos]
        if let c = cgCache, c.visual == idx { return c.image }
        guard let sc = engine.cgScene(visual: idx), let img = SceneRenderer.composite(sc, assets: engine.assets, options: .init(labels: false, message: false, waitIcon: false)) else { return nil }
        cgCache = (idx, img); return img
    }

    public func closeGallery() {
        gallery = nil; dialog = nil; engine.stopPreviewBGM()
        if case .waitingScreen(.gallery) = engine.status { engine.closeScreen() }
        refresh()
    }

    func perform(_ a: GalleryAction) {
        switch a {
        case .close: closeGallery()
        case .playBGM(let i): _ = engine.playFromQueue(mode: 6, payload: i)
        case .stopBGM: engine.stopPreviewBGM()
        case .toggleQueue(let i):
            if let g = gallery { engine.toggleQueued(mode: g.mode.rawValue, payload: g.mode == .event ? galleryData.event[i] : (g.mode == .music ? galleryData.music[i] : i)) }
        case .clearQueue: engine.clearQueue()
        case .playReplay(let i): gallery = nil; engine.stopPreviewBGM(); if !engine.playFromQueue(mode: 7, payload: i) { notice = "Adegan \(i + 1) tidak bisa diputar" }
        case .playEvent(let r): gallery = nil; engine.stopPreviewBGM(); if !engine.playFromQueue(mode: 8, payload: r) { notice = "Peristiwa \(r + 1) tidak bisa diputar" }
        case .showCG: break
        case .notice(let t): showInfo(t)
        }
    }

    /// Buka/tutup Effect Lab (layar uji efek sprite).
    public func openLab() {
        guard lab == nil else { return }
        lab = EffectLab(assets: engine.assets); config = nil; menu = nil; dialog = nil
        refresh()
    }
    public func closeLab() {
        guard lab != nil else { return }
        lab = nil; config = ConfigScreenState()
        refresh()
    }

    public func openConfig() {
        switch engine.status { case .waitingClick, .waitingChoice, .waitingMenu, .waitingEffect, .waitingScreen: break; default: notice = "Konfigurasi hanya saat permainan menunggu"; return }
        config = ConfigScreenState(); menu = nil; dialog = nil; saveBar.list.hover = nil
        refresh()
    }

    public func closeConfig() {
        config = nil; dialog = nil
        showInfo("Settings saved")          // pengaturan sudah ditulis ke config.json tiap perubahan
        if case .waitingScreen(.config) = engine.status { engine.closeScreen() }
        refresh()
    }

    public func openMenu(_ mode: SaveMenuMode) {
        switch engine.status { case .waitingClick, .waitingChoice, .waitingMenu: break; default: notice = "Menu simpan/muat hanya saat permainan menunggu"; return }
        menu = SaveMenuState(mode: mode); dialog = nil; skipMode = false; saveBar.list.hover = nil
        refresh()
    }

    public func openBacklog() {
        guard backlog == nil, menu == nil, config == nil, gallery == nil else { return }
        backlog = BacklogScreenState.opened(entries: engine.backlog, assets: engine.assets); dialog = nil; refresh()
    }
    public func closeBacklog() { guard backlog != nil else { return }; backlog = nil; refresh() }

    public func closeMenu() {
        menu = nil; dialog = nil
        if case .waitingScreen(.load) = engine.status { engine.closeScreen() }
        refresh()
    }

    // MARK: simpan / muat / hapus / pindah

    func judul() -> String {
        guard let m = engine.scene.message else { return "" }
        let body = m.displayText.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return String((m.name.isEmpty ? body : m.name + ": " + body).prefix(60))
    }

    @discardableResult
    public func saveNow(_ slot: Int) -> Bool {
        guard SaveStore.isValid(slot) else { return false }
        if store.meta(slot)?.locked == true { showInfo("Slot \(slot) is locked"); return false }
        guard let sv = engine.makeSave() else { notice = "Simpan hanya saat menunggu klik pada sebuah pesan"; showInfo("Cannot save right now"); return false }
        let shot = SceneRenderer.composite(engine.scene, assets: engine.assets, options: .init(waitIcon: false, toolbar: false)).flatMap { SaveStore.makeThumbnail(from: $0) }
        let old = store.meta(slot)
        do {
            try store.write(slot, save: sv, meta: SaveMeta(date: Date(), title: judul(), comment: old?.comment ?? "", locked: false), thumbnail: shot)
        } catch { notice = "Gagal menyimpan: \(error)"; showInfo("Save failed"); return false }
        newestSlot = slot
        notice = "Tersimpan di slot \(slot)"; info("Saved into slot \(slot)", ja: "\(slot)番にセーブしました")      // string exe: "Saved into slot %d  "
        if menu != nil { menu = nil }                                                  // exe: sesudah simpan dari menu kembali ke permainan (`FUN_004268c0` kasus 1)
        refresh()
        return true
    }

    @discardableResult
    public func loadNow(_ slot: Int) -> Bool {
        do {
            let sv = try store.read(slot)
            guard engine.load(sv) else { notice = "Skrip simpanan tidak ditemukan di arsip"; return false }
            autoMode = false; skipMode = false; dialog = nil
            menu = nil; saveBar.list.hover = nil
            windowFade = engine.scene.windowOpen && engine.scene.message != nil ? 1 : 0      // jendela hasil muat langsung tampil penuh
            notice = "Dimuat dari slot \(slot)"; info(SaveStore.isAuto(slot) ? "Loaded autosave slot \(slot - SaveStore.normalCount)" : "Loaded from slot \(slot)", ja: SaveStore.isAuto(slot) ? "オートセーブ\(slot - SaveStore.normalCount)番からロードしました" : "\(slot)番からロードしました")      // string exe "Loaded from slot %d " / "Loaded autosave slot %d "
            refresh()
            return true
        } catch { notice = "Slot \(slot) kosong atau rusak"; showInfo(SaveStore.isAuto(slot) ? "Autosave slot \(slot - SaveStore.normalCount) is empty" : "Slot \(slot) is empty"); return false }
    }

    func requestConfirm(kind: Int, detail: String, action: SaveAction, then run: () -> Void) {
        if settings.confirm[kind - 1] { dialog = ConfirmDialog(kind: kind, detail: detail, action: action); refresh() } else { run() }
    }

    /// Jalankan aksi dari bar/menu (dengan konfirmasi menurut pengaturan).
    func perform(_ a: SaveAction, fromBar: Bool) {
        switch a {
        case .close: closeMenu()
        case .resetConfig, .returnToTitle, .quitGame, .previousChoice, .nextChoice: break          // hanya lewat dialog
        case .notice(let t): showInfo(t)
        case .toggleLock(let s): if let m = store.meta(s) { store.setLocked(s, !m.locked); showInfo(m.locked ? "Unlocked slot \(s)" : "Locked slot \(s)") }
        case .save(let s):
            if store.meta(s)?.locked == true { showInfo("Slot \(s) is locked"); return }
            guard engine.status == .waitingClick else { showInfo("Cannot save right now"); return }
            requestConfirm(kind: fromBar ? 3 : 1, detail: "Slot \(s)", action: a) { saveNow(s) }
        case .load(let s): requestConfirm(kind: fromBar ? 4 : 2, detail: "Slot \(s)", action: a) { loadNow(s) }
        case .delete(let s):
            if store.meta(s)?.locked == true { showInfo("Slot \(s) is locked"); return }
            requestConfirm(kind: 6, detail: "Slot \(s)", action: a) { deleteNow(s) }
        case .move(let from, let to):
            if store.meta(to)?.locked == true || store.meta(from)?.locked == true { showInfo("Slot is locked"); return }
            requestConfirm(kind: 5, detail: "Slot \(from) → \(to)", action: a) { moveNow(from, to) }
        case .rename(let s):
            requestText?("Slot \(s)", store.meta(s)?.comment ?? "") { [weak self] t in
                guard let self, let t else { return }
                self.store.setComment(s, t); self.refresh()
            }
        }
    }

    func deleteNow(_ s: Int) { store.delete(s); if newestSlot == s { newestSlot = nil }; showInfo("Deleted slot \(s)"); refresh() }
    func moveNow(_ a: Int, _ b: Int) { if store.move(from: a, to: b) { newestSlot = b; showInfo("Moved slot \(a) to \(b)") }; refresh() }

    // MARK: penunjuk

    /// `p` dalam koordinat kanvas 800×600 (sumbu y ke bawah); nil bila penunjuk keluar dari kanvas.
    public func pointerMoved(_ p: CGPoint?) {
        pointer = p
        var changed = false
        if var ls = launcher { let h = p.flatMap { SceneLauncherUI.hit($0, state: ls, assets: engine.assets) }; if h != ls.hover { ls.hover = h; launcher = ls; refresh() }; return }
        if let l = lab { let h = p.flatMap { l.hit($0) }; if h != l.hover { l.hover = h }; refresh(); return }
        if modeBarDrag, let p, modeBarVisible { setModeSpeed(ModeBarUI.value(at: p.x, skip: skipMode, assets: engine.assets)); changed = true }
        let sh: UIWidgetID? = (systemBarVisible && dialog == nil) ? p.flatMap { GameUI.hit(SystemBarUI.widgets(assets: engine.assets), at: $0)?.id } : nil
        if sh != sysBarHover { sysBarHover = sh; changed = true }
        if quickSlide > 0 {
            let qh = p.flatMap { QuickPanelUI.hit($0, slide: quickSlide, assets: engine.assets) }
            if qh != quickHover { quickHover = qh; changed = true }
            if let row = quickDrag, let p, let v = QuickPanelUI.value(row: row, at: p.x, slide: quickSlide, assets: engine.assets) {
                var st = settings; ConfigStore.setSlider(&st, v.id, v.value, max: v.max); if st != settings { settings = st }; changed = true
            }
        }
        let th = p.flatMap { toolbarHit($0) }
        if th != toolbarHover { toolbarHover = th; changed = true }
        let mh = menuHoverLayer
        if mh != menuHoverShown { menuHoverShown = mh; changed = true }
        if dialog != nil {
            let h: UIWidgetID? = p.flatMap { GameUI.hit(DialogUI.widgets(assets: engine.assets), at: $0)?.id }
            if dialog?.hover != h { dialog?.hover = h; changed = true }
        } else if var b = backlog {
            b.pointerMoved(p ?? CGPoint(x: -1, y: -1), entries: engine.backlog, assets: engine.assets)
            if b != backlog { backlog = b; changed = true }
        } else if var m = menu {
            m.pointerMoved(p ?? CGPoint(x: -1, y: -1), widgets: SaveUI.menuWidgets(m, assets: engine.assets))
            if m != menu { menu = m; changed = true }
        } else if var gs = gallery {
            gs.pointerMoved(p ?? CGPoint(x: -1, y: -1), data: galleryData, assets: engine.assets)
            if p == nil { gs.pointer = nil }
            if gs != gallery { gallery = gs; changed = true; syncSlideshowSpeed(gs) }
        } else if var c = config {
            var st = settings
            c.pointerMoved(p ?? CGPoint(x: -1, y: -1), settings: &st, controls: configControls, assets: engine.assets)
            if st != settings { settings = st; changed = true }
            if c != config { config = c; changed = true }
        } else if saveBar.isVisible {
            var b = saveBar
            b.pointerMoved(p ?? CGPoint(x: -1, y: -1), widgets: SaveUI.barWidgets(b))
            if b != saveBar { saveBar = b; changed = true }
        }
        if changed { refresh() }
    }

    /// true bila klik dipakai UI (bukan "maju").
    @discardableResult
    public func pointerDown(_ p: CGPoint, button: PointerButton) -> Bool {
        if panicActive { endPanic(); return true }
        engine.cancelReadSkip()
        pointer = p
        let assets = engine.assets
        if case .waitingMovie = engine.status { engine.finishMovie(); refresh(); return true }      // klik melewati video [D]
        if var ls = launcher {
            switch SceneLauncherUI.hit(p, state: ls, assets: assets) {
            case .prev?: ls.page -= 1; launcher = ls
            case .next?: ls.page += 1; launcher = ls
            case .row(let i)?: startScene(row: i)
            default: break
            }
            refresh(); return true
        }
        if let l = lab {
            if button == .right { closeLab(); return true }
            if let a = l.hit(p) { if a == .back { closeLab(); return true }; l.perform(a) } else { l.panelHidden.toggle() }
            refresh(); return true
        }
        if config != nil, button == .left, dialog == nil, !engine.assets.isMajikoiS, EffectLabUI.entryRect.contains(p) { openLab(); return true }
        if var d = dialog {
            switch GameUI.hit(DialogUI.widgets(assets: assets), at: p)?.id {
            case .dialogYes?:
                if d.dontAsk, d.kind <= 10 { settings.confirm[d.kind - 1] = false }
                dialog = nil; runConfirmed(d.action)
            case .dialogNo?: dialog = nil
            case .dialogCheck?: d.dontAsk.toggle(); dialog = d
            default: if button == .right { dialog = nil }
            }
            refresh(); return true
        }
        if var b = backlog {
            let act = b.pointerDown(p, button: button, entries: engine.backlog, assets: assets)
            backlog = b
            switch act {
            case .close?: closeBacklog(); return true
            case .playVoice(let v)?: engine.playVoiceFile(v)
            case nil: break
            }
            refresh(); return true
        }
        if button == .left, menu != nil, handleSystemBar(p) { refresh(); return true }
        if var m = menu {
            let act = m.pointerDown(p, button: button, widgets: SaveUI.menuWidgets(m, assets: assets), store: store)
            menu = m
            if let act { perform(act, fromBar: false) }
            refresh(); return true
        }
        if button == .left, handleSystemBar(p) { refresh(); return true }
        if var gs = gallery {
            let act = gs.pointerDown(p, button: button, data: galleryData, flags: engine.flagTables, assets: assets)
            gallery = gs; syncSlideshowSpeed(gs)
            if let act { perform(act) }
            refresh(); return true
        }
        if var c = config {
            var st = settings
            let act = c.pointerDown(p, button: button, settings: &st, controls: configControls, assets: engine.assets)
            config = c
            if st != settings { settings = st }
            switch act {
            case .close?: closeConfig(); return true
            case .requestReset?: dialog = ConfirmDialog(kind: 11, detail: "", action: .resetConfig)
            case nil: break
            }
            refresh(); return true
        }
        if saveBar.isVisible, GameUI.hit(SaveUI.barWidgets(saveBar), at: p) != nil {
            var b = saveBar
            let act = b.pointerDown(p, button: button, widgets: SaveUI.barWidgets(b), store: store)
            saveBar = b
            if let act { perform(act, fromBar: true) }
            refresh(); return true
        }
        if button == .left, handleQuickPanel(p) { return true }
        if button == .left, handleModeBar(p) { return true }
        if button == .left, let id = toolbarHit(p) { toolbarButton(id); return true }                 // bar kontrol digambar kanvas (tombol 3 = kunci)
        // klik kanan (iPad: dua jari) pada menu layer `0xab` yang boleh dibatalkan (menu EXTRA → kembali ke judul): `A ← −1` seperti di game asli, tanpa tombol di layar
        if button == .right, engine.status == .waitingMenu, engine.layerMenu?.cancelAllowed == true { cancelMenu(); return true }
        if messageHidden { messageHidden = false; refresh(); return true }          // klik menampilkan lagi jendela pesan (tombol bar kontrol 4)
        return false
    }

    /// Tombol bar kontrol 6: kembali ke pilihan sebelumnya.
    func previousChoice() {
        guard engine.goToPreviousChoice() else { info("No previous choice", ja: "前の選択肢がありません"); return }
        autoMode = false; skipMode = false; refresh()
        info("Returned to the previous choice", ja: engine.choiceHistory.isEmpty ? "最初に戻りました" : "前の選択肢に戻りました")       // [V rekaman: "最初に戻りました" saat kembali ke pilihan pertama]
    }
    /// Tombol bar kontrol 10: skip (semua teks) sampai menu pilihan berikut.
    func nextChoice() {
        guard engine.status == .waitingClick || engine.status == .waitingEffect else { return }
        engine.skipToChoice = true; engine.skipUnread = true; skipMode = true; refresh()
    }

    func runConfirmed(_ a: SaveAction) {
        switch a {
        case .save(let s): saveNow(s)
        case .load(let s): loadNow(s)
        case .delete(let s): deleteNow(s)
        case .move(let f, let t): moveNow(f, t)
        case .returnToTitle: returnToTitle()
        case .previousChoice: previousChoice()
        case .nextChoice: nextChoice()
        case .quitGame: quitGame()
        case .resetConfig:
            var st = settings; let keep = st.showToolbar; st = PlayerSettings.defaults(for: engine.assets); st.showToolbar = keep; settings = st
            showInfo("Settings restored to defaults")
        default: break
        }
    }

    public func pointerUp() {
        modeBarDrag = false
        quickDrag = nil
        if var gs = gallery, gs.dragSlideshow { gs.pointerUp(); gallery = gs }
        for b in [PointerButton.right, .middle, .left] { release(source: .mouse(b)) }
        guard var c = config, c.drag != nil else { return }
        c.pointerUp(); config = c
    }

    public func scrollWheel(_ dy: Double) {
        if var ls = launcher { ls.page = min(max(0, ls.page + (dy > 0 ? -1 : 1)), SceneLauncherUI.pageCount(engine.assets) - 1); launcher = ls; refresh(); return }
        if var b = backlog { b.scroll(by: dy > 0 ? 76 : -76, entries: engine.backlog, assets: engine.assets); if let p = pointer { b.pointerMoved(p, entries: engine.backlog, assets: engine.assets) }; backlog = b; refresh() }
        else if var m = menu { m.scroll(dy); menu = m; refresh() }
        else if var c = config { c.scroll(dy, assets: engine.assets); config = c; refresh() }
        else if var gs = gallery { gs.scroll(dy, data: galleryData); gallery = gs; refresh() }
        else if saveBar.isVisible, let p = pointer, SaveUI.barHotRect(saveBar).contains(p) { saveBar.scroll(dy); refresh() }
    }

    /// Tombol Escape: tutup dialog, lalu menu.
    public func escape() {
        if case .waitingMovie = engine.status { engine.finishMovie(); refresh(); return }
        if launcher != nil { if engine.profile == .majikoiS { bootSTitle() }; return }     // daftar adegan → kembali ke judul
        if engine.profile == .majikoiS, dialog == nil, backlog == nil, menu == nil, config == nil, gallery == nil, lab == nil, !messageHidden {
            // judul (`system.bin`) → daftar adegan `event.dat` (alat pengembang); di dalam adegan → kembali ke judul
            if engine.currentScriptName.lowercased() == "system.bin" { openLauncher() } else { bootSTitle() }
            return
        }
        if lab != nil { closeLab(); return }
        if dialog != nil { dialog = nil; refresh() } else if backlog != nil { closeBacklog() } else if menu != nil { closeMenu() } else if config != nil { closeConfig() }
        else if var gs = gallery { if gs.viewer != nil { gs.viewer = nil; gallery = gs; refresh() } else { closeGallery() } } else if messageHidden { messageHidden = false; refresh() }
        else if engine.status == .waitingMenu, engine.layerMenu?.cancelAllowed == true { cancelMenu() }
    }
}

extension PlayerModel {
    /// Majikoi S: tampilkan peluncur adegan (hentikan adegan yang berjalan).
    public func openLauncher(page: Int = 0) {
        engine.reset(); engine.stopPreviewBGM(); engine.audio.stopAll()
        autoMode = false; skipMode = false; menu = nil; config = nil; gallery = nil; dialog = nil; messageHidden = false
        launcher = SceneLauncherState(page: page)
        refresh()
    }

    /// Majikoi S: jalankan `system.bin` entri 0 (logo → tanggal lahir pada pertama kali → layar judul) — skrip asli yang menggambar semua menu.
    func bootSTitle() {
        engine.reset(); engine.stopPreviewBGM(); engine.audio.stopAll()
        autoMode = false; skipMode = false; menu = nil; config = nil; gallery = nil; dialog = nil; messageHidden = false; launcher = nil
        if engine.start(script: "system.bin", entry: 0) { engine.resume() } else { showInfo("system.bin not found") }
        refresh()
    }

    /// Majikoi S: mulai peristiwa `event.dat` baris `i` (skrip + entri).
    func startScene(row i: Int) {
        guard i >= 0, i < engine.assets.eventRows.count else { return }
        let r = engine.assets.eventRows[i]
        launcher = nil
        engine.reset()
        if engine.start(script: r.script, entry: r.entry) { engine.resume() } else { showInfo("Scene not found: \(r.script)"); launcher = SceneLauncherState(page: i / SceneLauncherUI.perPage) }
        refresh()
    }
}
