import SwiftUI
import UniformTypeIdentifiers
import CintaiAkuReaderPlayer

/// Merek aplikasi: target `CintaiAkuS` (project.yml) mendefinisikan `MAJIKOI_S` dan memakai berkas ini juga; yang berbeda hanya nama dan syarat folder (Cintai Aku dengan Serius S = ada `Effect.pac`).
enum Brand {
    #if MAJIKOI_S
    static let name = "Cintai Aku dengan Serius S", isS = true
    static let folderHint = "Salin folder game Cintai Aku dengan Serius S (berisi Script.pac, System.pac, Effect.pac, …)"
    #else
    static let name = "Cintai Aku dengan Serius", isS = false
    static let folderHint = "Salin folder game (berisi Script.pac, System.pac, Stand.pac, …)"
    #endif
    /// Folder cukup untuk memulai dan sesuai game aplikasi ini.
    static func accepts(_ c: GameFolderCheck) -> Bool { c.canStart && (!isS || c.isMajikoiS) }
    static func rejection(_ c: GameFolderCheck) -> String { c.canStart && isS && !c.isMajikoiS ? "Folder ini bukan Cintai Aku dengan Serius S (tidak ada Effect.pac)." : c.message }
}

/// Cangkang aplikasi iPad. Folder game dicari berurutan: env `CINTAIAKUREADER_GAME_DIR` (simulator/pengembangan), folder Dokumen aplikasi (Files ▸ Di iPad Ini ▸ Cintai Aku dengan Serius),
/// lalu folder yang dipilih lewat pemilih Files (diingat sebagai bookmark; arsip dibaca di tempat, tidak disalin).
@main
struct CintaiAkuApp: App {
    @StateObject private var launcher = Launcher()
    var body: some Scene {
        WindowGroup {
            LauncherView(launcher: launcher)
                .preferredColorScheme(.dark)
        }
    }
}

final class Launcher: ObservableObject {
    @Published var folder: URL?
    @Published var message = ""
    @Published var playing = false
    private var scoped: URL?
    private let bookmarkKey = "gameFolderBookmark"

    init() { rescan(); if folder != nil { playing = true } }

    /// Cari ulang (setelah pengguna menyalin file lewat Files).
    func rescan() {
        stopScope()
        if let p = ProcessInfo.processInfo.environment["CINTAIAKUREADER_GAME_DIR"], !p.isEmpty {
            let u = URL(fileURLWithPath: p)
            if Brand.accepts(GameFolderCheck(folder: u)) { folder = u; message = ""; return }
        }
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first, let f = GameFolderLocator.candidates(in: docs).first(where: { Brand.accepts(GameFolderCheck(folder: $0)) }) {
            folder = f; message = ""; return
        }
        if let data = UserDefaults.standard.data(forKey: bookmarkKey) {
            var stale = false
            if let u = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
                if u.startAccessingSecurityScopedResource() { scoped = u }
                let c = GameFolderCheck(folder: u)
                if Brand.accepts(c) { folder = u; message = ""; return }
                message = Brand.rejection(c)
            }
        }
        folder = nil
    }

    /// Folder dari pemilih Files (akses bersifat security-scoped; dipertahankan selama aplikasi berjalan).
    func adopt(_ url: URL) {
        stopScope()
        guard url.startAccessingSecurityScopedResource() else { message = "iPadOS menolak akses ke folder itu."; return }
        scoped = url
        let c = GameFolderCheck(folder: url)
        guard Brand.accepts(c) else { message = Brand.rejection(c) + "\n\n" + url.lastPathComponent; folder = nil; return }
        if let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) { UserDefaults.standard.set(data, forKey: bookmarkKey) }
        folder = url; message = ""; playing = true
    }

    /// "Quit" game = tutup aplikasi (permintaan pemakai). iOS tidak punya API resmi untuk itu: kembali ke layar utama dulu, lalu proses diakhiri.
    /// Wajib mengakhiri proses, bukan kembali ke peluncur: memuat ulang arsip (±7 GB di-mmap) sementara yang lama belum lepas melebihi batas pemetaan iPadOS ("Cannot allocate memory").
    static func closeApp() {
        UIApplication.shared.perform(Selector(("suspend")))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { exit(0) }
    }

    private func stopScope() { scoped?.stopAccessingSecurityScopedResource(); scoped = nil }
}

struct LauncherView: View {
    @ObservedObject var launcher: Launcher
    @State private var picking = false

    var body: some View {
        Group {
            if let folder = launcher.folder, launcher.playing {
                PlayerRoot(folder: folder, showDebug: false, autoBoot: true, onQuit: { Launcher.closeApp() })
                    .id(folder.path)
            } else {
                menu
            }
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear(perform: Self.lockLandscape)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { r in
            if case .success(let u) = r { launcher.adopt(u) }
        }
    }

    /// Game 4:3 hanya dimainkan landscape; Info.plist sudah membatasi, ini memastikan layar berputar bila perangkat sedang tegak.
    static func lockLandscape() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape)) { _ in }
    }

    private var menu: some View {
        VStack(spacing: 18) {
            Text(Brand.name).font(.largeTitle.bold())
            if launcher.folder != nil {
                Text("Game siap.").foregroundStyle(.secondary)
                Button("Mulai") { launcher.playing = true }.buttonStyle(.borderedProminent).controlSize(.large)
            } else {
                Text("Folder game belum ditemukan.\n\n\(Brand.folderHint) ke aplikasi Files ▸ Di iPad Ini ▸ \(Brand.name), lalu tekan “Cari lagi”. Atau pilih folder game langsung dari Files. Arsip dibaca di tempat; tidak perlu diekstrak.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 560)
                if !launcher.message.isEmpty { Text(launcher.message).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center).frame(maxWidth: 560) }
                HStack {
                    Button("Cari lagi") { launcher.rescan(); if launcher.folder != nil { launcher.playing = true } }.buttonStyle(.bordered)
                    Button("Pilih Folder Game…") { picking = true }.buttonStyle(.borderedProminent)
                }.controlSize(.large)
            }
            if launcher.folder != nil { Button("Pilih folder lain…") { picking = true }.buttonStyle(.bordered) }
        }
        .padding(40).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
