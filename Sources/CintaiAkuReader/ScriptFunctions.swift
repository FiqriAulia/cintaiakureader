import Foundation

/// Tingkat keyakinan untuk nama fungsi (docs/script-format.md §8).
public enum Confidence: String {
    case verified = "terverifikasi"   // argumen terselesaikan ke aset/entri nyata di semua script; efek = nama kandidat
    case strong = "dugaan-kuat"       // pola data sangat konsisten, belum dicocokkan dengan aset/perilaku
    case weak = "dugaan"              // konsisten tapi bukti tipis
}

public struct FunctionInfo {
    public let function: Int
    public let name: String
    public let args: [String]
    public let confidence: Confidence
}

/// NAMA KANDIDAT hasil inferensi dari data script (fase 2c). Bukan nama asli engine.
public enum ScriptFunctions {
    public static func info(_ f: Int) -> FunctionInfo? { table[f] }

    private static func i(_ f: Int, _ n: String, _ a: [String], _ c: Confidence) -> (Int, FunctionInfo) {
        (f, FunctionInfo(function: f, name: n, args: a, confidence: c))
    }

    static let table: [Int: FunctionInfo] = Dictionary(uniqueKeysWithValues: [
        i(0x159, "message", ["speakerId(char.dat)", "spriteId(stand.dat)", "name$", "text$"], .verified),
        i(0x157, "messageWindowBegin", ["mode", "_"], .strong),
        i(0x158, "messageWindowEnd", ["_"], .strong),
        i(0x15a, "textOnly", ["text$"], .weak),
        i(0xa8, "addChoice", ["index", "label$", "_"], .strong),
        i(0x16a, "gotoScript", ["script$", "entryId", "_"], .verified),
        i(0x16b, "callEntry(16b)", ["entryId", "_"], .verified),
        i(0x16c, "callEntry", ["entryId", "_"], .verified),
        i(0x16e, "callEntry(16e)", ["entryId", "_"], .verified),
        i(0x16d, "callEffect", ["script$", "entryId", "_"], .verified),
        i(0x174, "playSE", ["se$", "volume", "_", "_", "_"], .verified),
        i(0x175, "playSE(channel)", ["channel", "se$", "volume", "_", "_", "_"], .verified),
        i(0xe, "playMovie", ["file$"], .verified),
        i(0x44, "showImageFile", ["layer", "file$", "x", "y", "_", "_", "scaleX", "scaleY", "alpha"], .verified),
        i(0x45, "showAnimationFile", ["layer", "file$", "_", "_", "_", "_"], .verified),
        i(0x180, "playBGM", ["bgmIndex(bgm.dat)", "fade", "volume", "_", "_", "_", "_"], .verified),
        i(0x182, "stopBGM", ["fade", "_"], .strong),
        i(0xae, "setBackground", ["visualIndex(visual.dat)", "_", "scaleX", "scaleY", "alpha"], .verified),
        i(0x120, "showSprite", ["layer", "spriteId(stand.dat)", "position", "fadeFrames", "_", "_", "scaleX", "scaleY", "alpha"], .verified),
        i(0x21, "setCaption", ["text$"], .weak),
        i(0xf, "wait", ["time", "_"], .weak),
        i(0x122, "hideSprite", ["layer(-1=semua)", "mode", "fadeFrames", "_"], .weak),
        i(0x127, "moveLayer", ["layer", "frames", "dx", "dy", "_", "_"], .weak),
        i(0xc0, "transitionAfterBackground", ["frames", "_"], .weak),
        i(0x168, "markEventSeen", ["eventIndex(event.dat)", "1", "1"], .strong),
        i(0xe2, "fadeIn", ["frames", "mode", "_"], .weak),
        i(0xe3, "fadeOut", ["frames", "mode", "_"], .weak),
    ].map { $0 })
}
