import Foundation
import CoreGraphics
import ImageIO

/// Metadata sebuah slot (format sendiri; sidecar `*.meta.json`). Judul = awal teks pesan saat disimpan (untuk daftar), `comment` = nama dari "ubah nama".
public struct SaveMeta: Codable, Equatable {
    public var date: Date
    public var title: String
    public var comment: String
    public var locked: Bool
    public init(date: Date, title: String = "", comment: String = "", locked: Bool = false) { self.date = date; self.title = title; self.comment = comment; self.locked = locked }
}

/// Penyimpanan slot (format sendiri; bukan `Save\Save%03d.dat` game asli). Slot 1…100 biasa dan 101…110 otomatis — jumlah dari exe:
/// 10 objek `CSaveMenu` terlihat per halaman, "loncat ke slot 1/25/50/75" dan nomor sampai 100 (`FUN_00460ca0` menangani ≥ 100 dengan tiga angka) [V], 10 angka "otomatis" (`Interface.spm` 54…63) [V].
/// Berkas: `save_N.json` (isi simpanan; tetap kompatibel dengan simpanan lama), `save_N.meta.json`, `save_N.png` (thumbnail 133×100 = `system.dat` kolom 38/39 [V]); otomatis: `auto_N`.
public final class SaveStore {
    public static let normalCount = 100, autoCount = 10, thumbnailSize = (width: 133, height: 100)
    public static func isAuto(_ slot: Int) -> Bool { slot > normalCount }
    public static func isValid(_ slot: Int) -> Bool { slot >= 1 && slot <= normalCount + autoCount }

    public let directory: URL
    private var metas: [Int: SaveMeta] = [:]
    private var thumbs: [Int: CGImage] = [:]

    public init(directory: URL) { self.directory = directory; reload() }

    func base(_ slot: Int) -> String { slot > Self.normalCount ? "auto_\(slot - Self.normalCount)" : "save_\(slot)" }
    func url(_ slot: Int, _ ext: String) -> URL { directory.appendingPathComponent(base(slot) + ext) }

    /// Baca ulang daftar dari folder. Simpanan lama tanpa metadata dianggap terisi (tanggal = waktu ubah berkas, judul kosong).
    public func reload() {
        metas = [:]; thumbs = [:]
        for slot in 1...(Self.normalCount + Self.autoCount) {
            let json = url(slot, ".json")
            guard FileManager.default.fileExists(atPath: json.path) else { continue }
            if let d = try? Data(contentsOf: url(slot, ".meta.json")), let m = try? Self.decoder.decode(SaveMeta.self, from: d) { metas[slot] = m }
            else {
                let date = (try? FileManager.default.attributesOfItem(atPath: json.path)[.modificationDate]) as? Date ?? Date()
                metas[slot] = SaveMeta(date: date)
            }
        }
    }

    static var encoder: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
    static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }

    public func meta(_ slot: Int) -> SaveMeta? { metas[slot] }
    public func isOccupied(_ slot: Int) -> Bool { metas[slot] != nil }
    public var occupiedSlots: [Int] { metas.keys.sorted() }
    /// Slot normal yang paling baru disimpan (untuk ikon NEW; ikon NEW slot otomatis dihitung terpisah).
    public func newestSlot(auto: Bool) -> Int? {
        metas.filter { Self.isAuto($0.key) == auto }.max { $0.value.date < $1.value.date }?.key
    }

    public func read(_ slot: Int) throws -> PlayerEngine.SaveFile {
        try JSONDecoder().decode(PlayerEngine.SaveFile.self, from: Data(contentsOf: url(slot, ".json")))
    }

    public func write(_ slot: Int, save: PlayerEngine.SaveFile, meta: SaveMeta, thumbnail: CGImage?) throws {
        guard Self.isValid(slot) else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(save).write(to: url(slot, ".json"), options: .atomic)
        try Self.encoder.encode(meta).write(to: url(slot, ".meta.json"), options: .atomic)
        if let t = thumbnail, let d = Self.png(t) { try d.write(to: url(slot, ".png"), options: .atomic); thumbs[slot] = t }
        else { try? FileManager.default.removeItem(at: url(slot, ".png")); thumbs[slot] = nil }
        metas[slot] = meta
    }

    public func thumbnail(_ slot: Int) -> CGImage? {
        if let t = thumbs[slot] { return t }
        guard isOccupied(slot), let src = CGImageSourceCreateWithURL(url(slot, ".png") as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        thumbs[slot] = img
        return img
    }

    public func delete(_ slot: Int) {
        for e in [".json", ".meta.json", ".png"] { try? FileManager.default.removeItem(at: url(slot, e)) }
        metas[slot] = nil; thumbs[slot] = nil
    }

    /// Pindahkan isi `from` ke `to` (menimpa tujuan; kunci ikut pindah). false bila asal kosong atau nomor tak sah.
    @discardableResult
    public func move(from: Int, to: Int) -> Bool {
        guard Self.isValid(from), Self.isValid(to), from != to, isOccupied(from) else { return false }
        delete(to)
        for e in [".json", ".meta.json", ".png"] { try? FileManager.default.moveItem(at: url(from, e), to: url(to, e)) }
        metas[to] = metas[from]; thumbs[to] = thumbs[from]
        metas[from] = nil; thumbs[from] = nil
        return true
    }

    public func setComment(_ slot: Int, _ text: String) {
        guard var m = metas[slot] else { return }
        m.comment = text; metas[slot] = m
        try? Self.encoder.encode(m).write(to: url(slot, ".meta.json"), options: .atomic)
    }

    public func setLocked(_ slot: Int, _ on: Bool) {
        guard var m = metas[slot] else { return }
        m.locked = on; metas[slot] = m
        try? Self.encoder.encode(m).write(to: url(slot, ".meta.json"), options: .atomic)
    }

    /// Teks tanggal seperti exe: `%d/%02d/%02d %02d:%02d:%02d` (`FUN_004611a0`) [V].
    public static func dateText(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)
        return String(format: "%d/%02d/%02d %02d:%02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    /// Skala `img` ke thumbnail 133×100.
    public static func makeThumbnail(from img: CGImage) -> CGImage? {
        let (w, h) = thumbnailSize
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.interpolationQuality = .high
        g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return g.makeImage()
    }

    static func png(_ img: CGImage) -> Data? {
        let data = NSMutableData()
        guard let d = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(d, img, nil)
        return CGImageDestinationFinalize(d) ? data as Data : nil
    }
}
