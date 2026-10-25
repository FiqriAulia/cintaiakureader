import Foundation

/// Durasi berkas Ogg Vorbis tanpa dekoder: laju sampel dari paket identifikasi (halaman pertama) dan granule halaman terakhir. Murni (tanpa API platform);
/// dipakai AUTO untuk menunggu suara selesai (di game desktop asli AUTO menunggu suara; klip asli ±14 % lebih lambat dari AUTO tanpa tunggu suara).
public enum OggDuration {
    /// Detik, atau nil bila bukan Ogg Vorbis yang sah / granule belum diketahui.
    public static func seconds(_ d: Data) -> Double? {
        let b = [UInt8](d)
        guard b.count > 58, b[0] == 0x4F, b[1] == 0x67, b[2] == 0x67, b[3] == 0x53 else { return nil }        // "OggS"
        let nseg = Int(b[26]); let start = 27 + nseg
        // paket identifikasi: 0x01 "vorbis", versi (4), kanal (1), laju sampel (4)
        guard start + 16 <= b.count, b[start] == 0x01, Array(b[(start + 1)..<(start + 7)]) == Array("vorbis".utf8) else { return nil }
        let o = start + 12
        let rate = UInt32(b[o]) | UInt32(b[o + 1]) << 8 | UInt32(b[o + 2]) << 16 | UInt32(b[o + 3]) << 24
        guard rate > 0 else { return nil }
        // halaman terakhir: "OggS" paling akhir di berkas
        var i = b.count - 27
        while i >= 0 {
            if b[i] == 0x4F, b[i + 1] == 0x67, b[i + 2] == 0x67, b[i + 3] == 0x53 {
                var g: UInt64 = 0
                for k in 0..<8 { g |= UInt64(b[i + 6 + k]) << (8 * UInt64(k)) }
                if g == UInt64.max { return nil }
                return Double(g) / Double(rate)
            }
            i -= 1
        }
        return nil
    }
}
