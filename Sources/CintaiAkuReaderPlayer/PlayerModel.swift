import Foundation
import SwiftUI
import CoreGraphics
import CintaiAkuReader

/// Model SwiftUI di atas `PlayerEngine`: semua aksi sinkron di main thread; setelah tiap aksi gambar dikomposit ulang.
@MainActor
public final class PlayerModel: ObservableObject {
    public let engine: PlayerEngine
    @Published public private(set) var frame: CGImage?
    @Published public private(set) var revision = 0
    @Published public var muted = false { didSet { realAudio.setSilenced(muted); engine.audio = realAudio;      // bisu = volume 0 pada keluaran asli (lagu tetap berjalan/berganti diam-diam; tidak lagi hanya mengganti sink sehingga BGM yang sedang main tetap terdengar)
         engine.movie?.setGain(muted ? 0 : MovieMix.gain(bgmVolume: engine.bgmVolume, masterVolume: engine.masterVolume, a1: engine.movieA1)) } }
    @Published public var debugMode = false
    @Published public var manualFunction = "34"
    @Published public var manualValue = "0"
    /// Bar kontrol bawah (data exe; tampil/sembunyi = dugaan). Tidak aktif untuk tombol (inert); tanda di UI.
    @Published public var showToolbar = true { didSet { refresh(); if settings.showToolbar != showToolbar { settings.showToolbar = showToolbar } } }
    @Published public var runToCall = "300"
    @Published public var autoMode = false { didSet { engine.autoMode = autoMode; if autoMode { skipMode = false } } }
    @Published public var skipMode = false { didSet { engine.skipMode = skipMode; if skipMode { autoMode = false } else { engine.skipUnread = settings.skipUnread } } }
    /// Backlog di kanvas (`BacklogUI`); `showBacklog` = ada layarnya (dibuka tombol bar kontrol 7 / tombol UI).
    @Published public var backlog: BacklogScreenState?
    public var showBacklog: Bool { get { backlog != nil } set { if newValue { openBacklog() } else { closeBacklog() } } }
    /// Layar Konfigurasi di kanvas (dari bar kontrol tombol 13 "Config menu" atau `0x4` di menu judul).
    @Published public var config: ConfigScreenState?
    public var showConfig: Bool { get { config != nil } set { if newValue { openConfig() } else { config = nil; refresh() } } }
    /// Jendela pesan disembunyikan (tombol bar kontrol 4 "Close window" / klik kanan): klik berikutnya menampilkannya lagi.
    @Published public var messageHidden = false
    let configControls: [ConfigControl]
    /// Gamepad → kode tombol (kolom Config 165…167); dibuat di `init`.
    var gamepad: GamepadInput?
    /// Galeri (CG/musik/adegan/peristiwa) di kanvas, dibuka oleh `0x5…0x8`.
    @Published public var gallery: GalleryState?
    /// Layar uji efek (`EffectLab`), dibuka dari kotak "EFFECT LAB" di layar Konfigurasi; memakai mesin terpisah sehingga permainan tidak terganggu.
    @Published public var lab: EffectLab?
    /// Cintai Aku dengan Serius S: peluncur adegan (menggantikan menu judul S); nil = adegan sedang dimainkan.
    @Published public var launcher: SceneLauncherState?
    /// Cintai Aku dengan Serius S: sisa frame pudar-masuk layar menu (galeri/Muat/Config) setelah layar hitam singkat dari skrip; 0 = tidak ada.
    var screenFade = 0
    var screenWasOpen = false
    let galleryData: GalleryData
    var cgCache: (visual: Int, image: CGImage)?
    /// Nama BGM kanan-atas (`CBGMName`, opsi Config 82/83): indeks bgm dan sisa frame; lama dan letak = DUGAAN.
    var bgmPopup: (index: Int, frames: Int)?
    var lastBGMName: String?
    var lastBGMStarts = 0
    var sysBarHover: UIWidgetID?
    /// Bar kontrol bawah: meluncur masuk saat pointer di dasar layar (seperti bar simpan kanan); tombol 3 (kunci) menahannya [permintaan pengguna].
    @Published public var toolbarSlide = 0.0
    /// Panel pengaturan cepat Cintai Aku dengan Serius S (`QuickPanelUI`): 0 = tersembunyi (di luar tepi kiri), 1 = terbuka penuh.
    @Published public var quickSlide = 0.0
    var quickHover: QuickPanelUI.Item?
    var quickDrag: Int?
    @Published public var toolbarLocked = false
    /// Bar mode auto/skip (kanan-bawah): kunci hanya tampilan; seret penggeser kecepatan.
    @Published public var modeBarLocked = true
    var modeBarDrag = false
    var toolbarHover: Int?
    /// Tombol menu `0xab` yang sedang ditunjuk/disentuh (digambar membesar dan memutih); dihitung dari `pointer`.
    var menuHoverShown: Int?
    var menuHoverLayer: Int? {
        guard engine.status == .waitingMenu, !screenOpen, let p = pointer else { return nil }
        for l in engine.scene.images.values.filter(\.isButton).sorted(by: { $0.layer > $1.layer }) {
            if let r = SceneRenderer.buttonBounds(l, assets: engine.assets), r.contains(p) { return l.layer }
        }
        return nil
    }
    /// Dipanggil sekali saat skrip mencapai `.quit` (UI menutup aplikasi).
    public var onQuit: (() -> Void)?
    /// Perintah jendela (panic, layar penuh) yang dikerjakan lapisan platform.
    public var onPlatform: ((PlatformCommand) -> Void)?
    /// Mode panik (`PanicMode.bmp` = Notepad palsu, F1 bawaan): permainan dijeda, suara dibisukan, tombol/klik apa pun kembali [V aset; tombol keluar = DUGAAN].
    @Published public internal(set) var panicActive = false
    var panicWasMuted = false
    var heldSkip = Set<InputSource>()
    /// Jendela aktif? Diisi lapisan platform. Opsi Config 84 "Keep game running when window is inactive" (mati = permainan dijeda saat tak aktif) dan 85 "Keep playing sounds…" (mati = suara dibisukan) [V label; bawaan mati = D].
    public var appActive = true { didSet { applyActivity() } }
    var inactiveMuted = false
    /// Game loop exe (`FUN_0041bbf0`): tak aktif → tidur kecuali (`DAT_00632944` ≠ 0 dan mode layar ≠ layar penuh `DAT_00632958` ≠ 0) [V kode; pemetaan 84 → `DAT_00632944`, 85 → `DAT_00632948` dari `FUN_0041b6d0`].
    var inactivePaused: Bool { !appActive && ((settings.options["84"] ?? 0) == 0 || (settings.options["68"] ?? 70) == 68) }
    func applyActivity() {
        let wantMute = !appActive && (settings.options["85"] ?? 0) == 0
        if wantMute, !inactiveMuted { inactiveMuted = true; inactiveWasMuted = muted; muted = true }
        else if !wantMute, inactiveMuted { inactiveMuted = false; muted = inactiveWasMuted }
    }
    var inactiveWasMuted = false
    var lastIconPhase = -1
    var cursorCache: [Int: CGImage] = [:]
    /// Fade yang dipakai render: tanpa animasi (tes/CLI) jendela yang terbuka selalu 1.
    var windowFadeForRender: Double { windowAnimationEnabled ? windowFade : 1 }
    /// Fade buka/tutup jendela pesan (opsi 94 "window animation speed": `(0x20 − nilai)` frame, minimal 1; `CMessageWindow_ctor` `0x468730`, linear = D). Hanya aktif bila tampilan menyalakannya (tes tetap deterministik).
    public var windowAnimationEnabled = false { didSet { engine.waitsForWindowOpen = windowAnimationEnabled } }
    var windowFade = 0.0
    var ghostSimple = false
    var windowFadeFrames: Double { Double(max(1, 32 - settings.windowSpeed)) }
    /// Satu langkah fade; true bila berubah.
    func stepWindowFade(frames n: Int) -> Bool {
        let open = engine.scene.windowOpen            // panel membuka begitu `0x157` dijalankan (teks menyusul setelah panel terbuka penuh)
        if open { ghostSimple = engine.scene.windowStyle != 0 }
        let target = open ? 1.0 : 0.0
        let next: Double
        if !windowAnimationEnabled { next = target }
        else if target > windowFade { next = min(1, windowFade + Double(n) / windowFadeFrames) }
        else if target < windowFade { next = max(0, windowFade - Double(n) / windowFadeFrames) }
        else { next = windowFade }
        defer { windowFade = next }
        return next != windowFade
    }
    /// Alfa ikon tunggu: naik 0x20/0x100 per frame saat menunggu klik dengan teks penuh, turun saat tidak (`CModeIcon` `FUN_0045ee80`).
    var iconAlpha = 0.0
    var iconPhase: Int { (engine.frameCount / 4) % 10 }
    var modifierHeld: (control: Bool, shift: Bool) = (false, false)
    public internal(set) var lastScreenshot: URL?
    var quitNotified = false
    /// Pengaturan (layar Konfigurasi). Perubahan diterapkan ke mesin dan disimpan ke `config.json`.
    @Published public var settings = PlayerSettings() { didSet { engine.apply(settings); GameUI.updateMenuBG(settings, assets: engine.assets); applyActivity(); if oldValue.options["68"] != settings.options["68"], !loadingSettings { onPlatform?(.screenMode(fullscreen: wantsFullscreen)) }; if showToolbar != settings.showToolbar { showToolbar = settings.showToolbar }; persistSettings() } }
    @Published public var saveSlot = 1
    @Published public var notice = ""
    /// Bar simpan di tepi kanan, menu Muat/Simpan penuh dan jendela konfirmasi (fase 10; `PlayerModel+Screens.swift`).
    @Published public var saveBar = SaveBarState()
    @Published public var menu: SaveMenuState?
    @Published public var dialog: ConfirmDialog?
    /// Pesan informasi kiri-bawah ("Saved into slot %d" dll., `CInfoMessage`); hilang sendiri.
    @Published public internal(set) var infoText: String?
    var infoFrames = 0
    public internal(set) var pointer: CGPoint?
    /// Komposit adegan tanpa lapisan UI (dasar thumbnail dan latar menu).
    var sceneFrame: CGImage?
    var newestSlot: Int?
    /// Folder simpanan dan bendera "sudah dibaca" (format sendiri, bukan format game asli). Default: Application Support/CintaiAkuReader.
    public var dataDirectory: URL = PlayerModel.defaultDirectory { didSet { loadReadKeys(); loadSettings(); loadFlags(); store = SaveStore(directory: dataDirectory) } }
    public private(set) var store: SaveStore
    /// Diisi aplikasi (macOS: NSPasteboard; iPad: UIPasteboard) supaya inti tidak memakai API platform.
    public var copyToClipboard: (String) -> Void = { _ in }
    /// Diisi UI untuk meminta teks (ubah nama slot): (judul, nilai awal, hasil — nil bila batal).
    public var requestText: ((String, String, @escaping (String?) -> Void) -> Void)?

    private let realAudio: AudioSink
    static var defaultDirectory: URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("CintaiAkuReader", isDirectory: true)
    }

    public init(assets: GameAssets, audio: AudioSink = NullAudio(), movie: MoviePlayer? = nil, random: any RandomSource = LCGRandom(seed: UInt32(truncatingIfNeeded: Int(Date().timeIntervalSince1970)))) {
        realAudio = audio
        // Cintai Aku dengan Serius S memakai folder data sendiri supaya bendera galeri/simpanan tidak bercampur dengan game pertama
        let dir = assets.isMajikoiS ? PlayerModel.defaultDirectory.deletingLastPathComponent().appendingPathComponent("CintaiAkuSReader", isDirectory: true) : PlayerModel.defaultDirectory
        dataDirectory = dir
        store = SaveStore(directory: dir)
        configControls = ConfigLayout.controls(assets)
        galleryData = GalleryData(assets: assets)
        engine = PlayerEngine(assets: assets, audio: audio, random: random)
        engine.trackChoiceCheckpoints = true
        engine.realtime = true
        engine.movie = movie
        engine.onReadKeysChanged = { [weak self] keys in self?.persistReadKeys(keys) }
        loadReadKeys()
        loadFlags()
        engine.onFlagsChanged = { [weak self] t in self?.persistFlags(t) }
        loadSettings()
        // Cintai Aku dengan Serius S: bar kontrol tidak boleh tersimpan mati — satu-satunya sakelar adalah panel debug dan aplikasi S biasa tak punya cara menyalakannya lagi (laporan pemain: "gabisa akses bar kontrol")
        if assets.isMajikoiS, !settings.showToolbar { loadingSettings = true; settings.showToolbar = true; loadingSettings = false }
        if assets.isMajikoiS {
            NotificationCenter.default.addObserver(forName: Self.importOriginalSaveNotification, object: nil, queue: .main) { [weak self] n in
                guard let self, let folder = n.userInfo?["folder"] as? URL else { return }
                MainActor.assumeIsolated {
                    do { let r = try self.importOriginalSave(from: folder); self.showInfo("Original save imported: \(r)") }
                    catch { self.showInfo("Import failed: \(error)") }
                }
            }
        }
        gamepad = GamepadInput(model: self)
        refresh()
    }

    private var settingsURL: URL { dataDirectory.appendingPathComponent("config.json") }
    var loadingSettings = false
    private func loadSettings() {
        // folder data tanpa config.json (mis. folder baru) = pengaturan bawaan, bukan sisa folder sebelumnya (tes tidak lagi terpengaruh konfigurasi asli pengguna)
        let base = PlayerSettings.defaults(for: engine.assets)
        guard let d = try? Data(contentsOf: settingsURL), var st = try? JSONDecoder().decode(PlayerSettings.self, from: d) else { loadingSettings = true; settings = base; loadingSettings = false; return }
        // Cintai Aku dengan Serius S: konfigurasi lama menyimpan bawaan lama (jendela 16); sekali saja diganti bawaan S bila belum pernah diubah pemain
        if engine.assets.isMajikoiS, st.options["sdef1"] == nil { if st.windowSpeed == 16 { st.windowSpeed = base.windowSpeed }; st.options["sdef1"] = 1 }
        // Cintai Aku dengan Serius S: semua nilai awal Config kini dari system.dat (`sdef2`); sekali saja — kunci yang belum pernah diubah diisi, volume yang masih 16 (nilai awal lama) diganti
        if engine.assets.isMajikoiS, st.options["sdef2"] == nil {
            for (k, v) in base.options where st.options[k] == nil { st.options[k] = v }
            if st.masterVolume == 16 { st.masterVolume = base.masterVolume }
            if st.bgmVolume == 16 { st.bgmVolume = base.bgmVolume }
            if st.seVolume == 16 { st.seVolume = base.seVolume }
            if st.voiceVolume == 16 { st.voiceVolume = base.voiceVolume }
            if st.systemVolume == 16 { st.systemVolume = base.systemVolume }
            st.options["sdef2"] = 1
        }
        loadingSettings = true; settings = st; loadingSettings = false
    }
    private func persistSettings() {
        guard !loadingSettings else { return }
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(settings).write(to: settingsURL, options: .atomic)
    }

    /// Tabel flag global (galeri: CG/BGM/event yang sudah dilihat) — `flags.json`.
    private var flagsURL: URL { dataDirectory.appendingPathComponent("flags.json") }
    private func loadFlags() {
        if let d = try? Data(contentsOf: flagsURL), let t = try? JSONDecoder().decode([Int: [Int32: Int32]].self, from: d) { engine.setFlagTables(t) } else { engine.setFlagTables([:]) }
    }
    private func persistFlags(_ t: [Int: [Int32: Int32]]) {
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(t).write(to: flagsURL, options: .atomic)
    }

    private var readURL: URL { dataDirectory.appendingPathComponent("read.json") }
    private func loadReadKeys() {
        if let d = try? Data(contentsOf: readURL), let a = try? JSONDecoder().decode([String].self, from: d) { engine.setReadKeys(Set(a)) }
    }
    private func persistReadKeys(_ keys: Set<String>) {
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(keys.sorted()).write(to: readURL, options: .atomic)
    }

    public static let importOriginalSaveNotification = Notification.Name("MajikoiImportOriginalSave")

    /// Impor berkas simpanan asli Cintai Aku dengan Serius S (`Config.dat` = flag permanen/galeri, `Script.dat` = teks sudah dibaca) dari `folder`; digabung dengan data yang ada. Mengembalikan ringkasan.
    @discardableResult
    public func importOriginalSave(from folder: URL) throws -> String {
        let assets = engine.assets
        guard assets.isMajikoiS else { throw CintaiAkuReaderError.corruptData("hanya untuk Cintai Aku dengan Serius S") }
        var parts: [String] = []
        if let d = try? Data(contentsOf: folder.appendingPathComponent("Config.dat")) {
            let cfg = try OriginalSaveImport.parseConfig(d)
            var t = engine.flagTables
            for (k, v) in cfg.tables { t[k, default: [:]].merge(v) { _, new in new } }
            engine.setFlagTables(t)
            parts.append("\(cfg.tables.values.map(\.count).reduce(0, +)) flag")
        }
        if let d = try? Data(contentsOf: folder.appendingPathComponent("Script.dat")) {
            let byLower = Dictionary(engine.assets.library.list().map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
            var keys = Set<String>()
            for (name, flags) in try OriginalSaveImport.parseScriptDat(d) {
                let canon = byLower[name.lowercased()] ?? name.lowercased()
                for (i, f) in flags.enumerated() where f != 0 { keys.insert("\(canon)#\(i)") }
            }
            engine.setReadKeys(engine.readKeysSnapshot.union(keys)); persistReadKeys(engine.readKeysSnapshot)
            parts.append("\(keys.count) teks terbaca")
        }
        // Save%03d.dat: tiap slot dimainkan ulang pada mesin terpisah sampai label simpanannya, lalu ditulis ke slot yang sama di format kita (slot 100 = simpanan cepat asli: dilewati)
        var slots = 0, failed: [Int] = []
        for n in 1...(SaveStore.normalCount + SaveStore.autoCount) where n != 100 {
            guard let d = try? Data(contentsOf: folder.appendingPathComponent(String(format: "Save%03d.dat", n))), let sv = try? OriginalSaveImport.parseSave(d) else { continue }
            let e = PlayerEngine(assets: assets, audio: NullAudio(), random: LCGRandom(seed: 1))
            e.setFlagTables(engine.flagTables); e.setReadKeys(engine.readKeysSnapshot)
            var ok = false
            for entry in Int32(0)...3 where !ok { ok = e.replayToLabel(script: sv.script, entry: entry, label: sv.label, choices: sv.choices) }
            guard ok, let save = (e.status == .waitingChoice ? (e.choiceAutoSave ?? e.makeSave(force: true)) : e.makeSave()) else { failed.append(n); continue }      // di menu pilihan: keadaan sebelum menu
            let shot = SceneRenderer.composite(e.scene, assets: assets, options: .init(waitIcon: false, toolbar: false)).flatMap { SaveStore.makeThumbnail(from: $0) }
            let title = String((sv.metaString("メッセージ") ?? "").replacingOccurrences(of: "\n", with: " ").prefix(60))
            try? store.write(n, save: save, meta: SaveMeta(date: sv.date ?? Date(), title: title), thumbnail: shot)
            slots += 1
        }
        if slots > 0 || !failed.isEmpty { parts.append("\(slots) slot" + (failed.isEmpty ? "" : " (gagal: \(failed.map(String.init).joined(separator: ",")))")) }
        refresh()
        return parts.isEmpty ? "tidak ada Config.dat/Script.dat/Save*.dat" : parts.joined(separator: ", ")
    }

    /// Simpan ke slot `saveSlot` (kontrol debug di bawah kanvas; sama dengan menyimpan dari menu tanpa konfirmasi).
    public func saveToSlot() { saveNow(saveSlot) }

    /// Layar sistem yang sedang terbuka (`0x3` muat, `0x4` konfigurasi, `0x5…0x8` galeri belum ada isinya). `0x3` ditampilkan sebagai menu Muat di kanvas (`menu`).
    public var activeScreen: SystemScreen? { nil }       // semua layar sistem (Muat/Config/galeri) kini digambar di kanvas: `menu`, `config`, `gallery`
    public func closeScreen() {
        if dialog != nil { dialog = nil } else if menu != nil { closeMenu(); return } else if config != nil { closeConfig(); return } else if gallery != nil { closeGallery(); return } else { engine.closeScreen() }
        refresh()
    }

    /// Daftar slot simpanan 1…`slotCount` (ada/tidak dan waktu simpan) — dipertahankan untuk kompatibilitas; menu Muat/Simpan memakai `store`.
    public static let slotCount = 10
    public func slotInfos() -> [(slot: Int, date: Date?)] { (1...Self.slotCount).map { ($0, store.meta($0)?.date) } }

    public func loadFromSlot(_ slot: Int) { saveSlot = slot; loadFromSlot() }
    public func loadFromSlot() { loadNow(saveSlot) }

    /// Tombol bar kontrol (`button.dat` 3…13): 5 ulang suara, 7 backlog, 8 auto, 9 skip, 11 menu simpan, 12 menu muat, 13 konfigurasi, 4 tutup bar; sisanya belum berfungsi (inert).
    public func toolbarButton(_ id: Int) {
        switch id {
        case 3: toolbarLocked.toggle(); refresh()
        case 4: messageHidden = true; refresh()
        case 5: engine.replayVoice()
        case 6: if !engine.choiceHistory.isEmpty { requestConfirm(kind: 8, detail: "", action: .previousChoice) { previousChoice() } } else { showInfo("No previous choice") }
        case 7: showBacklog = true
        case 10: requestConfirm(kind: 7, detail: "", action: .nextChoice) { nextChoice() }
        case 13: openConfig()
        case 8: autoMode.toggle()
        case 9: skipMode.toggle()
        case 11: openMenu(.save)
        case 12: openMenu(.load)
        default: notice = "Tombol bar kontrol \(id) belum berfungsi"
        }
    }

    /// Sumber jumlah frame game per `tick()`: bawaan 1 (deterministik untuk tes); UI memakai jam dinding (`WallClockFrames`) supaya penggambaran yang lambat tidak memperlambat permainan.
    public var frameSource: FrameSource = FixedFrames(1)
    var perfLastTick: CFAbsoluteTime = 0

    /// Satu langkah jam game (dipanggil 60×/detik oleh UI). Menggambar ulang bila `scene` ditulis (revisi berubah) atau status berubah.
    public func tick() {
        if PerfLog.enabled {
            let t = CFAbsoluteTimeGetCurrent()
            if perfLastTick > 0, (t - perfLastTick) * 1000 > 40 { PerfLog.log(String(format: "tick gap %.0f ms (config=%@)", (t - perfLastTick) * 1000, config != nil ? "yes" : "no")) }
            perfLastTick = t
        }
        let before = engine.status, rev = engine.sceneRevision
        let n = frameSource.next()
        let paused = menu != nil || dialog != nil || backlog != nil || panicActive || inactivePaused        // menu simpan/muat dan dialog menghentikan permainan
        if n > 0, !paused { engine.advance(frames: n); if skipMode, !engine.skipMode { skipMode = false } }
        if engine.status == .quit, !quitNotified { quitNotified = true; onQuit?() }
        if case .waitingMovie = engine.status, engine.movie?.isFinished ?? true { engine.finishMovie(); refresh() }
        let uiChanged = n > 0 ? (stepUI(frames: n) || { if case .waitingMovie = engine.status { return true } else { return false } }()) : false
        // gambar ulang bila adegan berubah (efek, huruf mesin ketik, langkah baru dalam penantian), status berganti, atau UI bergerak
        var iconTick = stepWindowFade(frames: n)
        let wantIcon = engine.status == .waitingClick && engine.scene.message?.isFullyShown == true && !messageHidden
        let ia = wantIcon ? min(1, iconAlpha + Double(n) / 8) : max(0, iconAlpha - Double(n) / 8)
        if ia != iconAlpha { iconAlpha = ia; iconTick = true }
        if engine.status == .waitingClick, engine.scene.message?.isFullyShown == true, iconPhase != lastIconPhase { lastIconPhase = iconPhase; iconTick = true }      // ikon tunggu beranimasi
        let motionLoops = n > 0 && engine.scene.images.values.contains { $0.loopMotion }        // animasi gerakan berputar (pilih karakter) menggambar ulang tiap tik
        if engine.sceneRevision != rev || engine.status != before || uiChanged || iconTick || motionLoops { refresh() }
    }

    /// "Jalankan sampai CALL n": klik otomatis dan efek dipercepat; berhenti tepat sesudah CALL ke-n selesai.
    public func runUntilCall() {
        guard let n = Int(runToCall), n > 0 else { return }
        if engine.status == .ready { engine.boot(run: false) }
        engine.runUntilCall(n)
        refresh()
    }

    /// Salin log CALL (terbaru di bawah) ke papan klip.
    public func copyLog() {
        let lines = engine.log.map { "#\($0.index) [\($0.script)] \($0.description)" }
        copyToClipboard(lines.joined(separator: "\n"))
    }

    func refresh() {
        if case .waitingMovie = engine.status {                       // video: lapisan penuh 800×600 (skala menjaga rasio; sumber 800×600)
            frame = engine.movie?.currentFrame ?? frame; revision += 1; return
        }
        if panicActive, let img = engine.assets.image("PanicMode.bmp") { frame = img; revision += 1; return }
        let perfT0 = PerfLog.now()
        syncScreens()
        let overlayScreen = menu != nil || config != nil || gallery != nil || lab != nil || launcher != nil
        var frameOptions = SceneRenderer.Options(message: !overlayScreen && !messageHidden, waitIcon: iconAlpha > 0, toolbar: toolbarSlide > 0 && !overlayScreen && !messageHidden, simpleWindow: settings.simpleWindowEnabled, lines: settings.messageLines, toolbarOffset: (1 - toolbarSlide) * 30, toolbarLocked: toolbarLocked, fontColors: fontColorsFromSettings(), windowAlpha: Double(settings.windowOpacity) / 32, glyphStyle: settings.glyphStyle, iconPhase: iconPhase, messageRead: engine.messageIsRead && engine.scene.message != nil, fontChoice: settings.fontChoice, iconAlpha: iconAlpha, windowFade: windowFadeForRender, ghostWindow: !(engine.scene.windowOpen && engine.scene.message != nil) && windowFade > 0, ghostSimple: ghostSimple)
        frameOptions.hoverLayer = menuHoverLayer
        frameOptions.veil = engine.profile == .majikoiS && engine.currentScriptName.lowercased() == "system.bin" && engine.scene.images.values.contains { $0.file.lowercased() == "birthday_base1.png" }
        frameOptions.frameCount = engine.frameCount
        sceneFrame = SceneRenderer.composite(engine.scene, assets: engine.assets, options: frameOptions)
        let perfT1 = PerfLog.now()
        frame = composeUI(over: sceneFrame)
        revision += 1
        if PerfLog.enabled {
            let total = PerfLog.ms(since: perfT0), ui = PerfLog.ms(since: perfT1)
            if total > 10 { PerfLog.log(String(format: "refresh %.1f ms (scene %.1f, ui %.1f) config=%@ tab=%d scroll=%.0f", total, total - ui, ui, config != nil ? "yes" : "no", config?.tab ?? -1, config?.scroll ?? -1)) }
        }
    }

    /// Warna teks per kelompok dari Config (penggeser 200+4k…202+4k; bawaan `FontColor.dat`).
    func fontColorsFromSettings() -> [Int: [Int]] {
        var out: [Int: [Int]] = [:]
        for g in 0..<11 { out[g] = (0..<3).map { ConfigStore.slider(settings, 200 + 4 * g + $0, assets: engine.assets) } }
        return out
    }

    /// Keluar: hentikan video dan semua suara (BGM, suara, SE) pada keluaran asli maupun yang sedang dipakai mesin.
    public func shutdown() {
        engine.movie?.stop()
        realAudio.stopAll()
        if engine.audio !== realAudio { engine.audio.stopAll() }
    }

    public func boot() {
        if engine.profile == .majikoiS { bootSTitle(); return }
        engine.boot(); engine.runAutoClickingNever(); refresh()
    }
    public func click() { guard !engine.inputLocked else { return }; engine.click(); refresh() }      // `0x27`: klik-maju terkunci (FUN_00426ff0)
    public func choose(_ slot: Int) {
        engine.choose(slot)
        if settings.disableAutoAfterChoice { autoMode = false }            // opsi 131 "Disable auto mode after choices"
        if settings.disableSkipAfterChoice { skipMode = false }            // opsi 134 "Disable skip after choices"
        refresh()
    }
    public func chooseLayer(_ layer: Int) { engine.chooseLayer(layer); refresh() }
    public func cancelMenu() { engine.cancelMenu(); refresh() }
    public func stepCall() { engine.stepCall(); refresh() }
    public func exitGame() { engine.requestExit(); engine.resume(); refresh() }
    public func forceBranch(_ v: Int32) { engine.forceBranch(v); refresh() }
    public func setManualValue() {
        guard let f = Int(manualFunction, radix: 16), let v = Int32(manualValue) else { return }
        engine.debug.manualValues[f] = v; revision += 1
    }
    public func clearManualValues() { engine.debug.manualValues = [:]; revision += 1 }
}

extension PlayerEngine {
    /// Tidak mengklik otomatis (dipakai UI agar pengguna yang menekan klik).
    func runAutoClickingNever() {}
}


/// Berapa frame game (60 fps) yang harus dijalankan pada `tick()` ini.
public protocol FrameSource { mutating func next() -> Int }

public struct FixedFrames: FrameSource {
    var n: Int
    public init(_ n: Int) { self.n = n }
    public mutating func next() -> Int { n }
}

/// Jam dinding: frame = selisih waktu × 60, sisa pecahan diakumulasi; batas `maxCatchUp` frame per tick supaya jeda panjang (jendela tersembunyi, debugger) tidak melompat jauh.
/// Dengan ini gerak latar/transisi berjalan dalam waktu nyata walaupun satu penggambaran lebih lama dari 1/60 detik (laporan "terlalu slomo").
public struct WallClockFrames: FrameSource {
    public var now: () -> Double
    public var maxCatchUp: Int
    private var last: Double?
    private var carry = 0.0
    public init(maxCatchUp: Int = 10, now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) { self.now = now; self.maxCatchUp = maxCatchUp }
    public mutating func next() -> Int {
        let t = now()
        defer { last = t }
        guard let l = last else { return 1 }
        carry += max(0, t - l) * 60
        let n = Int(carry + 1e-6)          // toleransi pembulatan (1/60 detik tepat)
        carry = max(0, carry - Double(n))
        if n > maxCatchUp { carry = 0; return maxCatchUp }
        return n
    }
}
