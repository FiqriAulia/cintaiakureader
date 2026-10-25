import SwiftUI
import CintaiAkuReaderPlayer
#if canImport(AppKit)
import AppKit
#endif

/// Aplikasi macOS Cintai Aku dengan Serius S (terpisah dari Majikoi 1: nama, bundle id, folder pilihan `gameFolderPathS`, folder data `CintaiAkuSReader`). Folder game: argumen pertama, atau env `CINTAIAKUREADER_GAME_DIR` (cara pengembangan, panel debug menyala), atau folder yang dipilih pengguna
/// (diingat di UserDefaults; pemilih muncul bila belum ada/tidak lengkap; menu Berkas ▸ Pilih Folder Game…).
@main
struct CintaiAkuReaderPlayerSApp: App {
    #if canImport(AppKit)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    #endif
    @AppStorage("gameFolderPathS") private var savedPath = ""
    @AppStorage("showDebugPanelS") private var showDebug = false

    /// Folder dari argumen/env (alat pengembang); nil bila tidak diberikan.
    static var overrideFolder: URL? {
        if CommandLine.arguments.count > 1, !CommandLine.arguments[1].hasPrefix("-") { return URL(fileURLWithPath: CommandLine.arguments[1]) }
        if let p = ProcessInfo.processInfo.environment["CINTAIAKUREADER_GAME_DIR"], !p.isEmpty { return URL(fileURLWithPath: p) }
        return nil
    }

    static func copy(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    /// Pilih folder `Save` game Windows (berisi `Config.dat`, `Script.dat`); player memuatnya ke flag galeri dan penanda "sudah dibaca".
    static func importOriginalSave() {
        #if canImport(AppKit)
        let p = NSOpenPanel()
        p.title = "Impor Save Asli"; p.message = "Pilih folder Save game Windows (berisi Config.dat dan Script.dat)."
        p.prompt = "Impor"; p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = false
        if p.runModal() == .OK, let url = p.url { NotificationCenter.default.post(name: PlayerModel.importOriginalSaveNotification, object: nil, userInfo: ["folder": url]) }
        #endif
    }

    static func chooseFolder(startingAt: String) -> String? {
        #if canImport(AppKit)
        let p = NSOpenPanel()
        p.title = "Pilih folder Cintai Aku dengan Serius S"; p.message = "Pilih folder Majikoi! Love Me Seriously! S (berisi Script.pac, System.pac, Effect.pac, …)."
        p.prompt = "Pilih"; p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = false
        if !startingAt.isEmpty { p.directoryURL = URL(fileURLWithPath: startingAt) }
        return p.runModal() == .OK ? p.url?.path : nil
        #else
        return nil
        #endif
    }

    var body: some Scene {
        WindowGroup("Cintai Aku dengan Serius S") {
            LauncherView(folder: Self.overrideFolder ?? (savedPath.isEmpty ? nil : URL(fileURLWithPath: savedPath)),
                         isOverride: Self.overrideFolder != nil, showDebug: Self.overrideFolder != nil || showDebug,
                         choose: { if let p = Self.chooseFolder(startingAt: savedPath) { savedPath = p } })
        }
        #if os(macOS)
        .defaultSize(width: 800, height: 600)
        #endif
        .commands {
            CommandGroup(after: .newItem) {
                Button("Pilih Folder Game…") { if let p = Self.chooseFolder(startingAt: savedPath) { savedPath = p } }.keyboardShortcut("o")
                Button("Impor Save Asli (Config.dat / Script.dat)…") { Self.importOriginalSave() }
            }
            CommandGroup(after: .toolbar) {
                Toggle("Panel Debug", isOn: $showDebug).keyboardShortcut("d", modifiers: [.command, .option])
            }
        }
    }
}

#if canImport(AppKit)
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif

/// Memeriksa folder lalu membuka player, atau menampilkan pemilih folder dengan alasan yang jelas.
struct LauncherView: View {
    let folder: URL?
    let isOverride: Bool
    let showDebug: Bool
    let choose: () -> Void

    var body: some View {
        if let folder {
            let check = GameFolderCheck(folder: folder)
            if check.canStart, !check.isMajikoiS {
                picker(reason: "Folder ini bukan Cintai Aku dengan Serius S (tidak ada Effect.pac). Untuk game pertama pakai aplikasi Majikoi.\n\n" + folder.path)
            } else if check.canStart {
                PlayerRoot(folder: folder, showDebug: showDebug, autoBoot: true, copy: CintaiAkuReaderPlayerSApp.copy)
                    .id(folder.path)
                    .onAppear { warn(check) }
            } else {
                picker(reason: check.message + "\n\n" + folder.path)
            }
        } else {
            picker(reason: "Pilih folder Cintai Aku dengan Serius S (berisi Script.pac, System.pac, Effect.pac, …). Arsip dibaca langsung; tidak perlu diekstrak.")
        }
    }

    private func picker(reason: String) -> some View {
        VStack(spacing: 16) {
            Text("Cintai Aku dengan Serius S").font(.largeTitle.bold())
            Text(reason).multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 520)
            if !isOverride { Button("Pilih Folder Game…", action: choose).keyboardShortcut(.defaultAction).controlSize(.large) }
        }
        .padding(40).frame(minWidth: 640, minHeight: 480)
    }

    private func warn(_ c: GameFolderCheck) {
        #if canImport(AppKit)
        guard !c.message.isEmpty, !isOverride else { return }
        DispatchQueue.main.async {
            let a = NSAlert(); a.messageText = "Folder game belum lengkap"; a.informativeText = c.message + "\n\nGame tetap dibuka."; a.addButton(withTitle: "OK"); a.runModal()
        }
        #endif
    }
}
