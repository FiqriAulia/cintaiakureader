import Foundation

/// Baris `stand.dat`; nomor baris = id sprite yang dipakai script (0x120, 0x159).
public struct StandEntry {
    public let group: Int32      // kolom 0 (arti belum diketahui)
    public let spriteName: String   // tanpa ekstensi; berkasnya "<spriteName>.png" di Stand.pac
    public let faceFile: String     // berkas di Face.pac
    public let spmFile: String      // berkas di Stand.pac
    public let variant: Int32       // indeks bagian di dalam .spm
}

public struct VisualEntry {
    public let fill: [Int32]       // 8 bilangan: 255,255,255,0,0,100,100,100 (arti belum diketahui)
    public let file: String        // berkas di Visual.pac
    public let overlay: String     // berkas kedua (kosong bila tidak ada)
    public let extra: [Int32]
}

/// Baris `standpos.dat` (12 byte di exe: `DAT_0064b60c`). Indeks baris = nomor layer sprite (`0x120.a0`): posisi dasar jangkar sprite
/// (docs/script-format.md §14.1). `flag` (0/1) belum diketahui.
public struct StandPosEntry: Equatable {
    public let x: Int32, y: Int32, flag: Int32
    public init(x: Int32, y: Int32, flag: Int32) { self.x = x; self.y = y; self.flag = flag }
}

public struct BgmEntry { public let id: String; public let title: String; public let a: Int32; public let b: Int32 }

public struct CharEntry {
    public let name: String
    public let columns: [Int32]    // kolom 1.. ; kolom 3.. = id sprite awal tiap seri kostum (-1 = tidak ada)
    public var firstSpriteIds: [Int32] { columns.dropFirst(2).filter { $0 >= 0 } }
}

/// Tabel id -> berkas dari Config.pac. Murni pemetaan data; tidak mengubah perilaku pembaca arsip.
public struct AssetTables {
    public let stand: [StandEntry]
    public let visual: [VisualEntry]
    public let bgm: [BgmEntry]
    public let characters: [CharEntry]
    public let standPos: [StandPosEntry]

    public init(library: CintaiAkuReaderLibrary) throws {
        func table(_ n: String) throws -> DatTable { try DatTable(data: try library.read(n)) }
        let s = try table("stand.dat")
        stand = s.rows.map { r in
            StandEntry(group: r[0].intValue ?? 0, spriteName: r[1].stringValue ?? "", faceFile: r[2].stringValue ?? "",
                       spmFile: r[3].stringValue ?? "", variant: r[4].intValue ?? 0)
        }
        let v = try table("visual.dat")
        visual = v.rows.map { r in
            VisualEntry(fill: r[0..<8].compactMap(\.intValue), file: r[8].stringValue ?? "", overlay: r[9].stringValue ?? "",
                        extra: r[10...].compactMap(\.intValue))
        }
        let b = try table("bgm.dat")
        bgm = b.rows.map { r in BgmEntry(id: r[0].stringValue ?? "", title: r[1].stringValue ?? "", a: r[2].intValue ?? 0, b: r[3].intValue ?? 0) }
        let c = try table("char.dat")
        let sp = try table("standpos.dat")
        standPos = sp.rows.map { StandPosEntry(x: $0[0].intValue ?? 0, y: $0[1].intValue ?? 0, flag: $0[2].intValue ?? 0) }
        characters = c.rows.map { r in CharEntry(name: r[0].stringValue ?? "", columns: r[1...].compactMap(\.intValue)) }
    }
}

public struct ResolvedSprite {
    public let id: Int
    public let entry: StandEntry
    public let png: CintaiAkuReaderLibrary.Located?
    public let spm: CintaiAkuReaderLibrary.Located?
    public let face: CintaiAkuReaderLibrary.Located?
}

public struct AssetResolver {
    public let tables: AssetTables
    public let library: CintaiAkuReaderLibrary
    public init(tables: AssetTables, library: CintaiAkuReaderLibrary) { self.tables = tables; self.library = library }

    public func sprite(_ id: Int) -> ResolvedSprite? {
        guard id >= 0, id < tables.stand.count else { return nil }
        let e = tables.stand[id]
        return ResolvedSprite(id: id, entry: e, png: library.locate(e.spriteName + ".png"),
                              spm: library.locate(e.spmFile), face: library.locate(e.faceFile))
    }
    public func background(_ index: Int) -> (entry: VisualEntry, file: CintaiAkuReaderLibrary.Located?, overlay: CintaiAkuReaderLibrary.Located?)? {
        guard index >= 0, index < tables.visual.count else { return nil }
        let e = tables.visual[index]
        return (e, library.locate(e.file), e.overlay.isEmpty ? nil : library.locate(e.overlay))
    }
    public func bgm(_ index: Int) -> (entry: BgmEntry, file: CintaiAkuReaderLibrary.Located?)? {
        guard index >= 0, index < tables.bgm.count else { return nil }
        let e = tables.bgm[index]
        return (e, library.locate(e.id + ".ogg"))
    }
}
