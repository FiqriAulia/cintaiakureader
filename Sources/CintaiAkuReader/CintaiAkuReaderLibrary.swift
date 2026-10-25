import Foundation

/// Kumpulan beberapa arsip dengan prioritas: arsip yang dibuka belakangan menimpa entri
/// bernama sama dari arsip yang dibuka lebih dulu (arsip dasar -> Update -> Update3 -> ...).
public final class CintaiAkuReaderLibrary {
    public struct Located {
        public let archive: CintaiAkuReaderArchive
        public let entry: PacEntry
    }

    /// Kebijakan nama ganda. `lastWins` = perilaku lama (arsip/entri belakangan menimpa).
    /// `firstWins` = perilaku engine (Majikoi.exe: peta nama `std::map` dengan `insert` yang tidak menimpa, kunci `lstrcmpiA`;
    /// lihat docs/script-format.md §11.9): entri yang didaftarkan lebih dulu menang, juga untuk nama ganda dalam satu arsip.
    public enum DuplicatePolicy { case lastWins, firstWins }
    public let policy: DuplicatePolicy

    public private(set) var archives: [CintaiAkuReaderArchive] = []
    private var table: [String: Located] = [:]
    /// Nama entri yang ditimpa arsip lain: (nama, arsip yang kalah, arsip yang menang).
    public private(set) var overrides: [(name: String, from: String, by: String)] = []

    public init(policy: DuplicatePolicy = .lastWins) { self.policy = policy }

    /// Buka satu arsip dan daftarkan entrinya. Entri bernama sama dari arsip sebelumnya ditimpa.
    @discardableResult
    public func open(path: URL) throws -> CintaiAkuReaderArchive {
        let arc = try CintaiAkuReaderArchive(path: path)
        archives.append(arc)
        for e in arc.entries {
            let key = Self.key(e.name)
            if let old = table[key] {
                if policy == .firstWins {
                    overrides.append((e.name, path.lastPathComponent, old.archive.url.lastPathComponent))
                    continue
                }
                overrides.append((e.name, old.archive.url.lastPathComponent, path.lastPathComponent))
            }
            table[key] = Located(archive: arc, entry: e)
        }
        return arc
    }

    /// Buka semua `.pac` di folder: arsip dasar (urut nama) lebih dulu, lalu patch
    /// `Update.pac`, `Update2.pac`, ... berurutan menurut nomornya.
    @discardableResult
    public static func openFolder(_ folder: URL) throws -> CintaiAkuReaderLibrary {
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "pac" }
        func patchNumber(_ u: URL) -> Int? {
            let stem = u.deletingPathExtension().lastPathComponent.lowercased()
            guard stem.hasPrefix("update") else { return nil }
            let rest = stem.dropFirst("update".count)
            return rest.isEmpty ? 0 : Int(rest)
        }
        let base = files.filter { patchNumber($0) == nil }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let patches = files.compactMap { u in patchNumber(u).map { (u, $0) } }
            .sorted { $0.1 < $1.1 }.map { $0.0 }
        let lib = CintaiAkuReaderLibrary()
        for f in base + patches { try lib.open(path: f) }
        return lib
    }

    /// Urutan arsip dasar yang dikodekan di Majikoi.exe (`FUN_00436d00`): sesudah 8 slot arsip patch dari system.dat [73..80].
    /// `Effect` hanya ada di Majikoi S (tabel arsip exe S memuat Config, Voice, Thumbnail, Visual, Movie, Effect, …; berisi 248 `.nmv`); folder game 1 tak punya `Effect.pac`, jadi tak berubah.
    public static let engineBaseOrder = ["Voice", "Stand", "Face", "Thumbnail", "System", "Script", "Bgm", "Visual", "Movie", "Se", "Config", "Effect"]

    /// Buka folder dengan urutan dan kebijakan engine: arsip patch (nama dari system.dat, mis. `Update`, `Voice2`; urutan antar-patch
    /// diberikan pemanggil karena arah penyalinan 8 slot belum terbukti), lalu `engineBaseOrder`; entri pertama menang.
    public static func openFolderEngineOrder(_ folder: URL, patches: [String] = []) throws -> CintaiAkuReaderLibrary {
        let lib = CintaiAkuReaderLibrary(policy: .firstWins)
        for n in patches + engineBaseOrder {
            let u = folder.appendingPathComponent(n + ".pac")
            if FileManager.default.fileExists(atPath: u.path) { try lib.open(path: u) }
        }
        return lib
    }

    /// Nama semua entri (setelah penimpaan), urut abjad.
    public func list() -> [String] {
        table.values.map { $0.entry.name }.sorted()
    }

    public func locate(_ name: String) -> Located? { table[Self.key(name)] }

    public func read(_ name: String) throws -> Data {
        guard let loc = locate(name) else { throw CintaiAkuReaderError.entryNotFound(name) }
        return try loc.archive.read(loc.entry)
    }

    // Asumsi: nama file game berasal dari Windows, jadi pencocokan tidak membedakan huruf besar/kecil.
    private static func key(_ name: String) -> String { name.lowercased() }
}
