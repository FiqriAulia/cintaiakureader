import Foundation

/// Pemeriksaan folder game sebelum dibuka (platform-netral; dipakai pemilih folder aplikasi macOS dan kelak iPad).
/// Player membaca `.pac` langsung (tanpa ekstraksi, tanpa GARbro); `Majikoi.exe` tidak pernah dibuka.
public struct GameFolderCheck: Equatable {
    /// Tanpa ini game tidak bisa dimulai (tabel, skrip, gambar inti): arsip dibuka dan `system.dat` dibaca.
    public static let required = ["Script.pac", "System.pac", "Config.pac", "Stand.pac", "Face.pac", "Visual.pac"]
    /// Tanpa ini game tetap jalan tetapi ada yang senyap/kosong.
    public static let recommended = ["Bgm.pac", "Se.pac", "Thumbnail.pac", "Voice.pac", "Voice2.pac", "Voice3.pac", "Voice4.pac"]
    /// Majikoi S: satu arsip suara (`Voice.pac`), ditambah `Effect.pac` (video efek `.nmv`) yang tidak ada di game pertama.
    public static let recommendedS = ["Bgm.pac", "Se.pac", "Thumbnail.pac", "Voice.pac", "Effect.pac"]

    public var folder: URL
    public var missingRequired: [String]
    public var missingRecommended: [String]
    /// Folder `Movie/` berisi `.mpg` atau `.mp4` (video pembuka/penutup; `.mp4` = hasil konversi untuk iPad); tanpa itu video dilewati.
    public var hasMovies: Bool
    public var fontPresent: Bool
    /// Folder Majikoi S (NeXAS generasi kedua): ditandai `Effect.pac` (game pertama tidak punya). Pemeriksaan murah, tanpa membuka arsip.
    public var isMajikoiS: Bool

    public var canStart: Bool { missingRequired.isEmpty }

    public init(folder: URL) {
        self.folder = folder
        let fm = FileManager.default
        func has(_ n: String) -> Bool {
            // tak peka huruf (volume macOS bisa peka huruf)
            guard let items = try? fm.contentsOfDirectory(atPath: folder.path) else { return false }
            return items.contains { $0.caseInsensitiveCompare(n) == .orderedSame }
        }
        missingRequired = Self.required.filter { !has($0) }
        isMajikoiS = has("Effect.pac")
        missingRecommended = (isMajikoiS ? Self.recommendedS : Self.recommended).filter { !has($0) }
        var isDir: ObjCBool = false
        let movie = folder.appendingPathComponent("Movie")
        hasMovies = fm.fileExists(atPath: movie.path, isDirectory: &isDir) && isDir.boolValue
            && ((try? fm.contentsOfDirectory(atPath: movie.path))?.contains { $0.lowercased().hasSuffix(".mpg") || $0.lowercased().hasSuffix(".mp4") } ?? false)
        fontPresent = has("MotoyaLMaruM.ttf")
    }

    /// Ringkasan untuk layar pemilih folder: kosong bila lengkap, selain itu peringatan atau alasan tak bisa mulai.
    public var message: String {
        if canStart {
            var warn: [String] = []
            if !missingRecommended.isEmpty { warn.append("Tidak ada: " + missingRecommended.joined(separator: ", ") + " (bagian itu akan senyap/kosong).") }
            if !hasMovies { warn.append("Folder Movie/ tidak berisi video (video dilewati).") }
            if !fontPresent, !isMajikoiS { warn.append("MotoyaLMaruM.ttf tidak ada (memakai font cadangan).") }
            return warn.joined(separator: "\n")
        }
        return "Folder ini bukan folder game yang lengkap. Berkas yang hilang: " + missingRequired.joined(separator: ", ") + "."
    }
}
