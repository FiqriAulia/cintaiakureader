import SwiftUI
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import CoreGraphics

/// Layar player: kanvas 800×600 aspect-fit (klik = maju), banner fungsi belum didukung, dan panel debug.
public struct PlayerView: View {
    @ObservedObject var model: PlayerModel
    @State private var renameRequest: RenameRequest?
    @State private var renameText = ""
    /// `showDebug`: panel debug, banner, tombol bantu dan chip status (alat pengembangan). Mode main (false) = hanya kanvas 800×600 aspect-fit.
    private let showDebug: Bool
    public init(model: PlayerModel, showDebug: Bool = true) { self.model = model; self.showDebug = showDebug }

    struct RenameRequest { var title: String; var done: (String?) -> Void }

    public var body: some View {
        Group {
            if showDebug {
                HStack(spacing: 0) {
                    VStack(spacing: 6) {
                        banners
                        canvas
                        controls
                    }
                    .padding(8)
                    Divider()
                    debugPanel.frame(width: 360)
                }
                .frame(minWidth: 1180, minHeight: 700)
            } else {
                // di luar kanvas 4:3 (layar penuh / iPad / jendela diubah ukurannya) selalu hitam, termasuk safe area
                canvas.frame(minWidth: 640, maxWidth: .infinity, minHeight: 480, maxHeight: .infinity).background(Color.black.ignoresSafeArea())
                    #if os(iOS)
                    .ignoresSafeArea()      // iPad: tanpa ini kanvas berhenti di atas area aman indikator home (±20 pt) ⇒ ada bar hitam hanya di bawah
                    .overlay { edgeZones.ignoresSafeArea() }
                    #endif
            }
        }
        .onAppear {
            model.frameSource = WallClockFrames()
            model.windowAnimationEnabled = true
            model.requestText = { title, initial, done in renameText = initial; renameRequest = RenameRequest(title: title, done: done) }
        }
        .alert("Ubah nama simpanan \(renameRequest?.title ?? "")", isPresented: Binding(get: { renameRequest != nil }, set: { if !$0 { renameRequest = nil } })) {
            TextField("Nama", text: $renameText)
            Button("OK") { renameRequest?.done(renameText); renameRequest = nil }
            Button("Batal", role: .cancel) { renameRequest?.done(nil); renameRequest = nil }
        }
        .onReceive(Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()) { _ in model.tick() }
        .onAppear { ScreenAwake.keepAwake(true) }
        .onDisappear { ScreenAwake.keepAwake(false) }
        #if canImport(AppKit)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in model.appActive = false }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.appActive = true }
        #elseif canImport(UIKit)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in model.appActive = false }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in model.appActive = true }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        #endif
    }

    // MARK: kanvas

    #if os(iOS)
    /// Area hitam kiri/kanan di luar kanvas 4:3 (iPad landscape): ketuk kiri = bar kontrol, kanan = bar quicksave; tidak mengenai game.
    private var edgeZones: some View {
        GeometryReader { geo in
            let margin = EdgeZoneLayout.sideMargin(width: geo.size.width, height: geo.size.height)
            if EdgeZoneLayout.isUsable(margin: margin) {
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).frame(width: margin).onTapGesture { model.toggleEdgeBar(.control) }
                    Spacer(minLength: 0).allowsHitTesting(false)
                    Color.clear.contentShape(Rectangle()).frame(width: margin).onTapGesture { model.toggleEdgeBar(.quickSave) }
                }
            }
        }
    }
    #endif

    var canvas: some View {
        ZStack {
            Color.black
            if let f = model.frame {
                Image(decorative: f, scale: 1).resizable().interpolation(.high).aspectRatio(800.0 / 600.0, contentMode: .fit)
            }
            PointerCatcher(onMove: { model.pointerMoved($0) },
                           onDown: { p, b in if !model.pointerDown(p, button: b) { if b == .left { model.click() } else { _ = model.mouseAction(b) } } },
                           onUp: { model.pointerUp() },
                           onScroll: { model.scrollWheel($0) },
                           onKeyDown: { model.keyDown($0, isRepeat: $1) },
                           onKeyUp: { model.keyUp($0) },
                           onModifiers: { model.modifiersChanged(control: $0, shift: $1) },
                           cursor: model.cursorImage,
                           onTouch: { model.revealToolbarForTouch($0) || model.revealSaveBarForTouch($0) || model.revealQuickPanelForTouch($0) })
        }
        .aspectRatio(800.0 / 600.0, contentMode: .fit)
        .overlay(alignment: .topLeading) { if showDebug { statusChip.padding(6) } }
        .overlay { menuOverlay }
    }

    // Layar sistem (Muat/Simpan, Konfigurasi, galeri) digambar di kanvas oleh `PlayerModel` (SaveUI/ConfigUI/GalleryUI); masukan lewat `PointerCatcher`.

    // Bar kontrol: digambar di kanvas (meluncur saat pointer di dasar layar; tombol 3 = kunci); klik ditangani `PlayerModel.pointerDown`.

    // MARK: menu pilihan (0xa9) dan menu layer (0xab)

    /// Tata letak 0xa9 dari kode (CSelectMenuManager ctor): tombol bertumpuk berjarak 50, lebar max(300, panjang·ukuranFont/2 + 20),
    /// terpusat di x=400 dan y=260 (180 bila jendela pesan terbuka). Ukuran font dan gaya tombol DUGAAN.
    private var menuOverlay: some View {
        GeometryReader { geo in
            let k = geo.size.width / 800
            let e = model.engine
            if model.screenOpen {
                EmptyView()
            } else if e.status == .waitingChoice, let m = e.choiceMenu {
                let slots = m.sortedSlots
                let center = e.scene.windowOpen ? 180.0 : 260.0
                ZStack(alignment: .topLeading) {
                    ForEach(Array(slots.enumerated()), id: \.element) { row, slot in
                        let label = m.slots[slot] ?? ""
                        let w = max(300, Int(Double(label.count) * 14 + 20))
                        let y = center + Double(row) * 50 - Double(slots.count * 50 - 50) / 2
                        Button { model.choose(slot) } label: {
                            if let img = SceneRenderer.choiceButtonImage(label: label, width: w, assets: e.assets, chosen: e.isChoiceChosen(label)) {
                                Image(decorative: img, scale: 1).resizable().interpolation(.none)
                            } else { Text(label) }
                        }
                        .buttonStyle(HitAreaStyle())
                        .frame(width: Double(w) * k, height: 47 * k)
                        .position(x: 400 * k, y: (y + 23.5) * k)
                    }
                    if showDebug {
                        Text("0xa9 terverifikasi; aset tombol nyata (selectmenu.png); warna teks dugaan").font(.caption2).foregroundStyle(.yellow)
                            .padding(4).background(.black.opacity(0.5)).position(x: 400 * k, y: 12)
                    }
                }
            } else if e.status == .waitingMenu, e.layerMenu != nil {
                let layers = e.scene.images.values.filter(\.isButton).sorted { $0.layer < $1.layer }
                ZStack(alignment: .topLeading) {
                    ForEach(layers, id: \.layer) { l in
                        if let r = SceneRenderer.buttonBounds(l, assets: e.assets) {
                            Button { model.chooseLayer(l.layer) } label: { Color.white.opacity(0.001) }
                                .buttonStyle(HitAreaStyle())
                                .frame(width: r.width * k, height: r.height * k)
                                .position(x: r.midX * k, y: r.midY * k)
                        }
                    }
                    if showDebug {
                        Text("Menu layer 0xab: tombol digambar dari .spm (geometri terverifikasi; jangkar = dugaan-kuat)").font(.caption2).foregroundStyle(.yellow)
                            .padding(4).background(.black.opacity(0.5)).position(x: 400 * k, y: 12)
                    }
                }
            }
        }
    }

    private var statusChip: some View {
        Text(statusText).font(.caption.monospaced()).padding(.horizontal, 6).padding(.vertical, 3)
            .background(.black.opacity(0.65)).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var noticeText: String { model.notice }

    private var statusText: String {
        switch model.engine.status {
        case .ready: return "siap — tekan Boot"
        case .running: return "berjalan"
        case .waitingClick: return "klik untuk maju"
        case .waitingChoice: return "pilih salah satu (0xa9)"
        case .waitingMenu: return "menu layer (0xab)"
        case .waitingEffect: return "menunggu efek (klik = lewati)"
        case .waitingScreen(let sc): return "layar sistem: \(sc)"
        case .waitingMovie(let n): return "video: \(n) (klik/Esc = lewati)"
        case .stopped: return "BERHENTI"
        case .ended: return "script selesai (END)"
        case .quit: return "keluar (quit)"
        }
    }

    // MARK: banner

    private var banners: some View {
        let e = model.engine, s = e.stats
        return VStack(alignment: .leading, spacing: 3) {
            if case .stopped(let m) = e.status { banner(m, .red) }
            if !s.unsupported.isEmpty {
                banner("Fungsi BELUM didukung: " + hex(s.unsupported), .orange)
            }
            if !model.notice.isEmpty { banner(model.notice, .blue) }
            if e.scene.windowOpen, e.scene.message != nil { banner("Kontrol dasar: kecepatan mesin ketik (2 frame/huruf) dan jeda auto = dugaan; bendera 'sudah dibaca' dan simpanan = format sendiri; efek getar/transisi: keadaan akhir dan waktu terverifikasi, bentuk dugaan", .gray) }
            if e.scene.windowStyle != 0, e.scene.message != nil { banner("Jendela gaya 1 = \"シンプル表示\" (Interface.spm gerakan 1, nama dari data game); wajah tetap tampil; posisi teks = sama dengan jendela normal (dugaan)", .yellow) }
            if !s.cut.isEmpty { banner("Dipotong (cut, tanpa animasi): " + hex(s.cut), .gray) }
            let noops = s.byFunction.filter { PlayerFunctions.support($0.key) == .noop && $0.key != 0x13 && $0.key != 0x14 }
            if !noops.isEmpty { banner("Tanpa efek di player (objek/bendera tak dipakai): " + hex(noops), .gray) }
            if !s.approximated.isEmpty { banner("Dugaan (ditandai): " + hex(s.approximated), .yellow) }
            if s.spritePartsDrawn > 0 { banner("Sprite variant≠0 digambar lewat geometri .spm ×\(s.spritePartsDrawn) (terverifikasi); jangkar sprite di layar = dugaan (standpos.dat belum dibaca)", .yellow) }
            if s.spritePartsSkipped > 0 { banner("Sprite variant≠0 dilewati ×\(s.spritePartsSkipped): .spm hilang/tak valid", .gray) }
            if e.scene.windowOpen, e.scene.message != nil { banner("Garis baris + ikon bunga: aset nyata, posisi/waktu dugaan. Gaya teks (ukuran 26, lebar 11 px), posisi teks dan wajah (260 px di −5,382): dugaan-kuat dari 1 tangkapan layar asli", .yellow) }
            if s.overlaysDrawn > 0 { banner("Overlay latar digambar ×\(s.overlaysDrawn): offset (x,y) = sudut kiri-atas, dugaan-kuat", .yellow) }
            if s.backgroundArgsIgnored > 0 { banner("0xae: argumen a1/a2 ≠ nilai umum diabaikan ×\(s.backgroundArgsIgnored) (cermin/skala belum diterapkan)", .gray) }
            if s.randCalls > 0 { banner("rand (0xc) ×\(s.randCalls): rentang [0,n) terverifikasi (disassembly); benih acak, bukan benih game", .gray) }
            if !s.manualValuesUsed.isEmpty || !e.debug.manualValues.isEmpty {
                banner("MODE DEBUG: nilai manual dipakai " + hex(s.manualValuesUsed) + " — hanya untuk uji", .purple)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func banner(_ t: String, _ c: Color) -> some View {
        Text(t).font(.caption).lineLimit(3).padding(.horizontal, 6).padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading).background(c.opacity(0.28)).clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func hex(_ d: [Int: Int]) -> String {
        d.sorted { $0.value > $1.value }.prefix(14).map { "0x\(String($0.key, radix: 16)) ×\($0.value)" }.joined(separator: "  ")
    }

    // MARK: kontrol

    private var controls: some View {
        HStack {
            Button("Boot") { model.boot() }
            Button("Klik") { model.click() }.disabled(model.engine.status != .waitingClick)
            Button("Step 1 CALL") { model.stepCall() }
            TextField("n", text: $model.runToCall).frame(width: 56)
            Button("Jalankan sampai CALL n") { model.runUntilCall() }
            Button("Salin log") { model.copyLog() }
            Button("Keluar (jalur act_r)") { model.exitGame() }
            Toggle("Senyap", isOn: $model.muted)
            Toggle("Bar kontrol", isOn: $model.showToolbar)
            Toggle("Auto", isOn: $model.autoMode)
            Toggle("Skip", isOn: $model.skipMode)
            Button("Backlog") { model.showBacklog = true }
            Stepper("Slot \(model.saveSlot)", value: $model.saveSlot, in: 1...9)
            Button("Simpan") { model.saveToSlot() }
            Button("Muat") { model.loadFromSlot() }
            Spacer()
            Toggle("Debug", isOn: $model.debugMode)
        }
    }

    // MARK: panel debug

    private var debugPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            let s = model.engine.stats
            Text("CALL \(s.calls) · didukung \(s.supportedCalls) · belum \(s.calls - s.supportedCalls) · pesan \(s.messages)")
                .font(.caption.monospaced())
            if model.debugMode {
                GroupBox("Nilai manual (HANYA uji)") {
                    VStack(alignment: .leading) {
                        HStack {
                            TextField("fungsi hex", text: $model.manualFunction).frame(width: 70)
                            TextField("nilai", text: $model.manualValue).frame(width: 60)
                            Button("Set") { model.setManualValue() }
                            Button("Hapus") { model.clearManualValues() }
                        }
                        if case .stopped = model.engine.status {
                            HStack { Text("Paksa kondisi:"); Button("0 (lompat)") { model.forceBranch(0) }; Button("1 (lanjut)") { model.forceBranch(1) } }
                        }
                        Text("Hasil pilihan 0xa9 belum diketahui jalurnya; nilai manual hanya untuk uji.").font(.caption2)
                    }
                }
            }
            Text("Log CALL (terbaru di atas)").font(.caption.bold())
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(model.engine.log.suffix(300).reversed()), id: \.index) { l in
                        HStack(alignment: .top, spacing: 4) {
                            Text("\(l.index)").font(.caption2.monospaced()).frame(width: 34, alignment: .trailing)
                            Circle().fill(color(l.support)).frame(width: 7, height: 7).padding(.top, 4)
                            Text(l.description).font(.caption2.monospaced()).lineLimit(2)
                        }
                    }
                }
            }
            .id(model.revision)
        }
        .padding(8)
    }

    private func color(_ s: FunctionSupport) -> Color {
        switch s {
        case .verified: return .green
        case .approximated: return .yellow
        case .cut: return .gray
        case .noop: return .blue
        case .unsupported: return .red
        }
    }
}

/// Akar: memuat aset (atau menampilkan galat) lalu `PlayerView`.
public struct PlayerRoot: View {
    @StateObject private var holder = Holder()
    private let folder: URL
    private let copy: (String) -> Void
    private let showDebug: Bool
    private let autoBoot: Bool
    private let onQuit: (() -> Void)?
    /// `autoBoot`: langsung menjalankan game (slot boot 0 = judul) begitu aset termuat; aplikasi macOS selalu menyalakannya, alat pengembang memakai tombol Boot.
    public init(folder: URL, showDebug: Bool = true, autoBoot: Bool = false, copy: @escaping (String) -> Void = { _ in }, onQuit: (() -> Void)? = nil) { self.folder = folder; self.showDebug = showDebug; self.autoBoot = autoBoot; self.copy = copy; self.onQuit = onQuit }

    final class Holder: ObservableObject {
        @Published var model: PlayerModel?
        @Published var error: String?
    }

    /// Membuka aset dan (bila `autoBoot`) langsung menjalankan game dari slot boot 0 — tanpa tombol Boot.
    /// `audio`/`movie`: aplikasi memakai keluaran asli; tes WAJIB memberi `NullAudio` (suara pembuka Minato Soft sempat terdengar tiba-tiba di Mac pemakai saat tes dijalankan).
    public static func makeModel(folder: URL, autoBoot: Bool, audio: AudioSink = AVAudioOutput(), movie: MoviePlayer? = AVMoviePlayer()) throws -> PlayerModel {
        let m = PlayerModel(assets: try GameAssets(folder: folder), audio: audio, movie: movie)
        if autoBoot { m.boot() }
        return m
    }

    /// Jeda sebelum boot di aplikasi: jendela harus sudah tampil (hitam) sebelum suara pembuka (logo Minato Soft) mulai — tanpa ini suaranya "tiba-tiba muncul" sebelum ada gambar.
    public static let bootDelayNanoseconds: UInt64 = 600_000_000

    public var body: some View {
        Group {
            if let m = holder.model { PlayerView(model: m, showDebug: showDebug) }
            else if let e = holder.error { Text("Gagal memuat aset: \(e)").padding() }
            else { ProgressView("Membuka arsip…").tint(showDebug ? nil : .white).foregroundStyle(showDebug ? Color.primary : Color.white) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { if !showDebug { Color.black.ignoresSafeArea() } }
        .task {
            guard holder.model == nil else { return }
            do { let m = try Self.makeModel(folder: folder, autoBoot: false); m.copyToClipboard = copy
                #if canImport(AppKit)
                m.onQuit = { [weak m] in
                    m?.shutdown(); NSApplication.shared.terminate(nil)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { exit(0) }      // jaring pengaman: proses tidak boleh tetap hidup (suara) setelah keluar
                }
                // jendela ditutup / aplikasi berhenti → semua suara dihentikan dan proses selesai
                NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak m] _ in m?.shutdown() }
                NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak m] n in
                    guard (n.object as? NSWindow)?.isVisible == true, (n.object as? NSWindow)?.title == "Cintai Aku dengan Serius" else { return }
                    m?.shutdown(); NSApplication.shared.terminate(nil)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { exit(0) }
                }
                m.onPlatform = { cmd in
                    switch cmd {
                    case .screenMode(let full):
                        if let w = NSApplication.shared.keyWindow, w.styleMask.contains(.fullScreen) != full { w.toggleFullScreen(nil) }
                    }
                }
                #else
                // iOS/iPad: tidak ada jendela yang ditutup; "quit" = hentikan suara lalu kembali ke peluncur lewat `onQuit` (aplikasi tidak boleh menutup dirinya sendiri)
                m.onQuit = { [weak m] in m?.shutdown(); onQuit?() }
                #endif
                if m.wantsFullscreen { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { m.onPlatform?(.screenMode(fullscreen: true)) } }      // mode layar tersimpan
                holder.model = m
                if autoBoot { try? await Task.sleep(nanoseconds: Self.bootDelayNanoseconds); m.boot() } }
            catch { holder.error = "\(error)" }
        }
    }
}



/// Area klik transparan tanpa tanda visual. Dulu ada garis tepi putih saat ditunjuk/disentuh ("kotak putih" di menu utama dan menu pilihan) — video asli tidak memilikinya.
struct HitAreaStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
    }
}
