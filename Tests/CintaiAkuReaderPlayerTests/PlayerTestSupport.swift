import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

enum PlayerTestEnv {
    static let gameDir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CINTAIAKUREADER_GAME_DIR"]
        ?? "/atur-CINTAIAKUREADER_GAME_DIR")
    /// Folder game ada? Tes yang memakai `assets` dilewati (XCTSkip) bila tidak, supaya `swift test` tanpa game tidak crash.
    static var available: Bool { FileManager.default.fileExists(atPath: gameDir.appendingPathComponent("Script.pac").path) }
    static let assets: GameAssets = try! GameAssets(folder: gameDir)
    static func hex(_ d: [Int: Int]) -> String {
        d.sorted { $0.value > $1.value }.map { "0x\(String($0.key, radix: 16)):\($0.value)" }.joined(separator: " ")
    }
    static func report(_ e: PlayerEngine, label: String) -> String {
        let s = e.stats
        return "[\(label)] status=\(e.status) script=\(e.currentScriptName.isEmpty ? "-" : "(\(e.currentScriptName.count)ch)") calls=\(s.calls) didukung=\(s.supportedCalls) belum=\(s.calls - s.supportedCalls) cut=\(s.cut.values.reduce(0, +)) dugaan=\(s.approximated.values.reduce(0, +)) pesan=\(s.messages) rand=\(s.randCalls) frameMax=\(s.maxFrameDepth)\n  unsupported: \(hex(s.unsupported))\n  unknownReturn: \(hex(s.unknownReturns))\n  cut: \(hex(s.cut))\n  dugaan: \(hex(s.approximated))\n  missingAssets=\(s.missingAssets) overlayDigambar=\(s.overlaysDrawn) argLatarDiabaikan=\(s.backgroundArgsIgnored) tagDiabaikan=\(s.ignoredTags.map { "\($0.key):\($0.value)" }.sorted())"
    }
}

/// Sumber acak palsu: mengembalikan nilai yang diberikan berurutan dan mencatat `n` yang diminta.
final class FixedRandom: RandomSource {
    var values: [Int]; private(set) var asked: [Int] = []
    init(_ v: [Int]) { values = v }
    func next(below n: Int) -> Int { asked.append(n); return values.isEmpty ? 0 : values.removeFirst() }
}

extension PlayerEngine {
    /// Argumen CALL terakhir untuk fungsi `f` (dari log).
    func lastCall(_ f: Int) -> CallLogEntry? { log.last { $0.function == f } }
    var stopMessage: String { if case .stopped(let m) = status { return m } else { return "" } }
}

/// Hasil simulasi UI (jam 60 fps, klik hanya pada pesan yang teksnya lengkap).
struct UISimResult {
    var frames = 0, clicks = 0
    var status: PlayerStatus = .ready
    var overruns: [(function: Int, frames: Int)] = []
    var emptyTextClicks = 0
}

extension PlayerEngine {
    /// Meniru UI: `advance(1)` tiap frame; klik saat pesan lengkap; berhenti pada pilihan/menu/akhir, atau setelah `maxMessages` pesan atau `maxFrames`.
    func simulateUI(maxFrames: Int = 400_000, maxMessages: Int = .max) -> UISimResult {
        var r = UISimResult()
        var waitFrames = 0
        while r.frames < maxFrames, stats.messages < maxMessages || status != .waitingClick {
            advance(frames: 1); r.frames += 1
            switch status {
            case .waitingClick:
                waitFrames = 0
                if let m = scene.message, m.isFullyShown, !m.displayText.isEmpty { click(); r.clicks += 1 }
                else if scene.message == nil || scene.message!.displayText.isEmpty { r.emptyTextClicks += 1; click(); r.clicks += 1 }
            case .waitingEffect:
                waitFrames += 1
                if waitFrames > 3000 {
                    let f = log.last { $0.function >= 0 }?.function ?? -1
                    r.overruns.append((f, waitFrames)); skipEffects(); waitFrames = 0
                }
            default:
                r.status = status; return r
            }
        }
        r.status = status
        return r
    }
}

/// Folder edisi S untuk tes yang memerlukannya (env `CINTAIAKUREADER_GAME_S_DIR`; bila tak ada, tes dilewati oleh pemanggil).
enum STestEnv {
    static let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CINTAIAKUREADER_GAME_S_DIR"]
        ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S").path)
}
