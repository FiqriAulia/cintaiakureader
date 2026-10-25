import SwiftUI
import CintaiAkuReaderPlayer
#if canImport(AppKit)
import AppKit
#endif

/// Aplikasi macOS. Folder game: argumen pertama, atau env `CINTAIAKUREADER_GAME_DIR` (cara pengembangan, panel debug menyala), atau folder yang dipilih pengguna
/// (diingat di UserDefaults; pemilih muncul bila belum ada/tidak lengkap; menu Berkas ▸ Pilih Folder Game…).
@main
struct CintaiAkuReaderPlayerApp: App {
    #if canImport(AppKit)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    #endif
    @AppStorage("gameFolderPath") private var savedPath = ""
    @AppStorage("showDebugPanel") private var showDebug = false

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

    static func chooseFolder(startingAt: String) -> String? {
        #if canImport(AppKit)
        let p = NSOpenPanel()
        p.title = "Pilih folder game"; p.message = "Pilih folder yang berisi Script.pac, System.pac, dan arsip game lainnya."
        p.prompt = "Pilih"; p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = false
        if !startingAt.isEmpty { p.directoryURL = URL(fileURLWithPath: startingAt) }
        return p.runModal() == .OK ? p.url?.path : nil
        #else
        return nil
        #endif
    }

    var body: some Scene {
        WindowGroup("Cintai Aku dengan Serius") {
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
            if check.canStart {
                PlayerRoot(folder: folder, showDebug: showDebug, autoBoot: true, copy: CintaiAkuReaderPlayerApp.copy)
                    .id(folder.path)
                    .onAppear { warn(check) }
            } else {
                picker(reason: check.message + "\n\n" + folder.path)
            }
        } else {
            picker(reason: "Pilih folder game yang berisi arsip .pac (Script.pac, System.pac, Stand.pac, …). Arsip dibaca langsung; tidak perlu diekstrak.")
        }
    }

    private func picker(reason: String) -> some View {
        VStack(spacing: 16) {
            Text("Cintai Aku dengan Serius").font(.largeTitle.bold())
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
