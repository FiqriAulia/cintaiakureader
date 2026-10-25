import Foundation

/// Dekoder Ogg Vorbis I murni Swift (tanpa pustaka luar, tanpa AudioToolbox), platform-netral.
/// Alasan: AudioToolbox di iOS TIDAK membaca OGG Vorbis (tes `OggPlaybackTests` gagal di simulator iPad: semua BGM/suara/SE senyap), sedangkan macOS membacanya.
/// Cakupan: satu aliran logis, lantai (floor) tipe 1, residu tipe 0/1/2, pemetaan tipe 0 dengan coupling, blok pendek/panjang. Floor tipe 0 (encoder kuno) → nil.
/// Rumus mengikuti spesifikasi Vorbis I; ketelitian diperiksa terhadap AudioToolbox di macOS (`VorbisDecoderTests`).
public enum VorbisDecoder {
    public struct Result: Equatable {
        /// PCM 16-bit interleaved.
        public var samples: [Int16]
        public var channels: Int
        public var sampleRate: Int
        public var frames: Int { channels > 0 ? samples.count / channels : 0 }
    }

    /// nil bila bukan Ogg Vorbis yang didukung / rusak parah. Aliran terpotong menghasilkan sebanyak yang bisa didekode.
    public static func decode(_ ogg: Data) -> Result? {
        guard let pk = OggPackets.parse(ogg), pk.packets.count >= 4 else { return nil }
        guard let setup = Setup.parse(identification: pk.packets[0], setup: pk.packets[2]) else { return nil }
        var dec = Decoder(setup: setup)
        let est = pk.finalGranule.map { Int($0) * setup.channels } ?? 0
        var out = [Int16](); out.reserveCapacity(max(0, min(est, 1 << 28)))
        var seenGranule = false
        for i in 3..<pk.packets.count {
            dec.decodePacket(pk.packets[i], into: &out)
            // aturan libvorbis: pada halaman audio pertama yang punya granule (dan bukan halaman terakhir), sampel yang sudah didekode melebihi granule itu dibuang dari AWAL
            if !seenGranule, pk.packetGranules[i] >= 0 {
                seenGranule = true
                let extra = headTrim(decodedFrames: out.count / setup.channels, granule: Int(pk.packetGranules[i]), isLastPacket: i == pk.packets.count - 1)
                if extra > 0 { out.removeFirst(min(out.count, extra * setup.channels)) }
            }
        }
        if let g = pk.finalGranule, g >= 0, Int(g) * setup.channels < out.count { out.removeLast(out.count - Int(g) * setup.channels) }
        guard !out.isEmpty else { return nil }
        return Result(samples: out, channels: setup.channels, sampleRate: setup.sampleRate)
    }

    /// Aturan libvorbis: pada halaman audio pertama yang punya granule position, bila sampel yang sudah didekode melebihi granule itu, selisihnya dibuang dari AWAL
    /// (kecuali halaman itu juga halaman terakhir: di sana yang dipotong akhirnya).
    static func headTrim(decodedFrames: Int, granule: Int, isLastPacket: Bool) -> Int {
        guard !isLastPacket, granule >= 0 else { return 0 }
        return max(0, decodedFrames - granule)
    }

    // MARK: Ogg

    struct OggPackets {
        var packets: [[UInt8]] = []
        var finalGranule: Int64?
        /// Granule halaman untuk paket yang menutup halaman itu (−1 untuk paket lain), sejajar dengan `packets`.
        var packetGranules: [Int64] = []

        static func parse(_ d: Data) -> OggPackets? {
            let b = [UInt8](d)
            var res = OggPackets(), cur = [UInt8](), pos = 0, serial: UInt32?
            while pos + 27 <= b.count {
                guard b[pos] == 0x4F, b[pos + 1] == 0x67, b[pos + 2] == 0x67, b[pos + 3] == 0x53 else { break }
                let nseg = Int(b[pos + 26])
                guard pos + 27 + nseg <= b.count else { break }
                var granule: UInt64 = 0
                for k in 0..<8 { granule |= UInt64(b[pos + 6 + k]) << (8 * UInt64(k)) }
                let ser = UInt32(b[pos + 14]) | UInt32(b[pos + 15]) << 8 | UInt32(b[pos + 16]) << 16 | UInt32(b[pos + 17]) << 24
                var body = pos + 27 + nseg, completed = false
                var size = 0; for s in 0..<nseg { size += Int(b[pos + 27 + s]) }
                if serial == nil { serial = ser }
                if ser == serial {
                    for s in 0..<nseg {
                        let l = Int(b[pos + 27 + s]); let end = min(b.count, body + l)
                        if body < end { cur.append(contentsOf: b[body..<end]) }
                        body += l
                        if l < 255 { res.packets.append(cur); res.packetGranules.append(-1); cur = []; completed = true }
                    }
                    if completed, granule != UInt64.max { res.finalGranule = Int64(bitPattern: granule); res.packetGranules[res.packetGranules.count - 1] = Int64(bitPattern: granule) }
                }
                pos = pos + 27 + nseg + size
            }
            return res.packets.isEmpty ? nil : res
        }
    }

    // MARK: pembaca bit (LSB dulu); membaca melewati akhir paket mengembalikan 0 dan `eop` menjadi true

    struct BitReader {
        let p: UnsafePointer<UInt8>
        let count: Int
        var pos = 0
        init(_ p: UnsafePointer<UInt8>, _ count: Int) { self.p = p; self.count = count }
        var eop: Bool { pos > count * 8 }
        @inline(__always) func peek(_ n: Int) -> UInt32 {
            if n == 0 { return 0 }
            let byte = pos >> 3, bit = UInt64(pos & 7)
            var v: UInt64 = 0
            if byte + 5 <= count {
                v = UInt64(p[byte]) | UInt64(p[byte + 1]) << 8 | UInt64(p[byte + 2]) << 16 | UInt64(p[byte + 3]) << 24 | UInt64(p[byte + 4]) << 32
            } else {
                for i in 0..<5 where byte + i < count { v |= UInt64(p[byte + i]) << UInt64(8 * i) }
            }
            return UInt32(truncatingIfNeeded: (v >> bit) & ((1 << UInt64(n)) - 1))
        }
        @inline(__always) mutating func read(_ n: Int) -> UInt32 { let v = peek(n); pos += n; return v }
        @inline(__always) mutating func flag() -> Bool { read(1) == 1 }
    }

    static func ilog(_ x: Int) -> Int { var n = 0, v = x; while v > 0 { n += 1; v >>= 1 }; return n }

    static func float32Unpack(_ x: UInt32) -> Float {
        let mant = Double(x & 0x1fffff), sign = x & 0x80000000 != 0, exp = Int((x & 0x7fe00000) >> 21)
        let v = (sign ? -mant : mant) * pow(2.0, Double(exp - 788))
        return Float(v)
    }

    // MARK: codebook

    final class Codebook {
        var dimensions = 0, entries = 0, maxLen = 0
        var lengths: [UInt8] = []
        static let fastBits = 10
        var fast: [Int32] = []                      // indeks = bit aliran (LSB dulu); nilai = entry << 6 | panjang; -1 = tidak ada
        var slow: [UInt64: Int32] = [:]             // (panjang << 32 | kode) → entry, untuk kode > fastBits
        var vq: [Float] = []                        // entries × dimensions bila ada lookup

        /// Pohon kode: entri diberi simpul terkiri yang masih bebas pada kedalaman panjangnya (spesifikasi 3.2.1). nil bila pohon kelebihan isi.
        static func assignCodes(lengths: [UInt8]) -> [UInt32]? {
            let entries = lengths.count
            var left = [Int32](), right = [Int32](), touched = [Bool](), full = [Bool]()
            func newNode() -> Int32 { left.append(-1); right.append(-1); touched.append(false); full.append(false); return Int32(left.count - 1) }
            _ = newNode()
            func insert(_ node: Int32, _ depth: Int, _ target: Int, _ code: UInt32) -> UInt32? {
                let n = Int(node)
                if full[n] { return nil }
                if depth == target {
                    if touched[n] { return nil }
                    touched[n] = true; full[n] = true; return code
                }
                for dir in 0..<2 {
                    var child = dir == 0 ? left[n] : right[n]
                    if child < 0 { child = newNode(); if dir == 0 { left[n] = child } else { right[n] = child } }
                    if let c = insert(child, depth + 1, target, code << 1 | UInt32(dir)) {
                        touched[n] = true
                        let l = left[n], r = right[n]
                        full[n] = l >= 0 && r >= 0 && full[Int(l)] && full[Int(r)]
                        return c
                    }
                }
                return nil
            }
            var codes = [UInt32](repeating: 0, count: entries)
            for e in 0..<entries {
                let L = Int(lengths[e]); if L == 0 { continue }
                guard let c = insert(0, 0, L, 0) else { return nil }
                codes[e] = c
            }
            return codes
        }

        static func parse(_ r: inout BitReader) -> Codebook? {
            guard r.read(24) == 0x564342 else { return nil }
            let cb = Codebook()
            cb.dimensions = Int(r.read(16)); cb.entries = Int(r.read(24))
            guard cb.dimensions > 0, cb.entries > 0 else { return nil }
            cb.lengths = [UInt8](repeating: 0, count: cb.entries)
            let ordered = r.flag()
            if !ordered {
                let sparse = r.flag()
                for i in 0..<cb.entries {
                    if sparse { cb.lengths[i] = r.flag() ? UInt8(r.read(5) + 1) : 0 } else { cb.lengths[i] = UInt8(r.read(5) + 1) }
                }
            } else {
                var cur = 0, len = Int(r.read(5)) + 1
                while cur < cb.entries {
                    let n = Int(r.read(ilog(cb.entries - cur)))
                    guard cur + n <= cb.entries, len <= 32 else { return nil }
                    for i in cur..<(cur + n) { cb.lengths[i] = UInt8(len) }
                    cur += n; len += 1
                }
            }
            if r.eop { return nil }
            cb.maxLen = Int(cb.lengths.max() ?? 0)
            guard cb.maxLen > 0, let codes = assignCodes(lengths: cb.lengths) else { return nil }
            // tabel cepat + tabel lambat
            let fb = fastBits
            cb.fast = [Int32](repeating: -1, count: 1 << fb)
            for e in 0..<cb.entries {
                let L = Int(cb.lengths[e]); if L == 0 { continue }
                if L <= fb {
                    var rev: UInt32 = 0; for k in 0..<L { rev |= ((codes[e] >> UInt32(k)) & 1) << UInt32(L - 1 - k) }
                    var idx = Int(rev); let step = 1 << L
                    while idx < (1 << fb) { cb.fast[idx] = Int32(e << 6 | L); idx += step }
                } else { cb.slow[UInt64(L) << 32 | UInt64(codes[e])] = Int32(e) }
            }
            // lookup vektor
            let lookupType = Int(r.read(4))
            if lookupType == 1 || lookupType == 2 {
                let minV = float32Unpack(r.read(32)), delta = float32Unpack(r.read(32))
                let bits = Int(r.read(4)) + 1; let seq = r.flag()
                var values = 0
                if lookupType == 1 {
                    var v = 0; while true { var pw = 1; var ok = true; for _ in 0..<cb.dimensions { pw = pw &* (v + 1); if pw > cb.entries { ok = false; break } }; if !ok { break }; v += 1 }
                    values = v
                } else { values = cb.entries * cb.dimensions }
                guard values > 0, values < 1 << 24 else { return nil }
                var mult = [Float](repeating: 0, count: values)
                for i in 0..<values { mult[i] = Float(r.read(bits)) }
                if r.eop { return nil }
                cb.vq = [Float](repeating: 0, count: cb.entries * cb.dimensions)
                for e in 0..<cb.entries {
                    var last: Float = 0, div = 1
                    for d in 0..<cb.dimensions {
                        let off = lookupType == 1 ? (e / div) % values : e * cb.dimensions + d
                        let v = mult[off] * delta + minV + last
                        cb.vq[e * cb.dimensions + d] = v
                        if seq { last = v }
                        if lookupType == 1 { div *= values }
                    }
                }
            } else if lookupType != 0 { return nil }
            return cb
        }

        /// Entry berikutnya, atau −1 bila kode tidak sah.
        @inline(__always) func decode(_ r: inout BitReader) -> Int {
            let e = fast[Int(r.peek(Self.fastBits))]
            if e >= 0 { r.pos += Int(e & 63); return Int(e >> 6) }
            var code: UInt64 = 0, l = 0
            var p = r
            while l < maxLen {
                code = code << 1 | UInt64(p.read(1)); l += 1
                if l > Self.fastBits, let v = slow[UInt64(l) << 32 | code] { r.pos = p.pos; return Int(v) }
            }
            return -1
        }
    }

    // MARK: floor 1

    struct Floor1 {
        var partitionClass: [Int] = []
        var classDim: [Int] = [], classSub: [Int] = [], classMaster: [Int] = []
        var subBooks: [[Int]] = []
        var multiplier = 0, rangeBits = 0
        var x: [Int] = [], sorted: [Int] = [], lowN: [Int] = [], highN: [Int] = []
        var range: Int { [256, 128, 86, 64][multiplier - 1] }

        static func parse(_ r: inout BitReader, books: Int) -> Floor1? {
            var f = Floor1()
            let parts = Int(r.read(5))
            var maxClass = -1
            for _ in 0..<parts { let c = Int(r.read(4)); f.partitionClass.append(c); maxClass = max(maxClass, c) }
            if maxClass >= 0 {
                for _ in 0...maxClass {
                    f.classDim.append(Int(r.read(3)) + 1)
                    let sub = Int(r.read(2)); f.classSub.append(sub)
                    f.classMaster.append(sub != 0 ? Int(r.read(8)) : 0)
                    if sub != 0, f.classMaster.last! >= books { return nil }
                    var sb = [Int]()
                    for _ in 0..<(1 << sub) { let b = Int(r.read(8)) - 1; if b >= books { return nil }; sb.append(b) }
                    f.subBooks.append(sb)
                }
            }
            f.multiplier = Int(r.read(2)) + 1; f.rangeBits = Int(r.read(4))
            f.x = [0, 1 << f.rangeBits]
            for c in f.partitionClass { for _ in 0..<f.classDim[c] { f.x.append(Int(r.read(f.rangeBits))) } }
            if r.eop || f.x.count > 65 { return nil }
            let n = f.x.count
            f.sorted = (0..<n).sorted { f.x[$0] != f.x[$1] ? f.x[$0] < f.x[$1] : $0 < $1 }
            if Set(f.x).count != n { return nil }
            f.lowN = [Int](repeating: 0, count: n); f.highN = [Int](repeating: 1, count: n)
            if n > 2 {
                for i in 2..<n {
                    var lo = -1, hi = -1
                    for j in 0..<i {
                        if f.x[j] < f.x[i], lo < 0 || f.x[j] > f.x[lo] { lo = j }
                        if f.x[j] > f.x[i], hi < 0 || f.x[j] < f.x[hi] { hi = j }
                    }
                    if lo < 0 || hi < 0 { return nil }
                    f.lowN[i] = lo; f.highN[i] = hi
                }
            }
            return f
        }
    }

    /// floor1_inverse_dB_table: geometrik 1.0649863e-07 … 1.0 (256 nilai) [dicocokkan dengan keluaran AudioToolbox di tes].
    static let dBTable: [Float] = {
        let c = log(1.0 / 1.0649863e-7) / 255
        return (0..<256).map { Float(exp(-Double(255 - $0) * c)) }
    }()

    // MARK: residu, pemetaan, mode

    struct Residue { var type = 0, begin = 0, end = 0, psize = 0, classes = 0, classbook = 0; var books: [[Int]] = [] }
    struct Mapping { var submaps = 1; var coupling: [(mag: Int, ang: Int)] = []; var mux: [Int] = []; var floor: [Int] = []; var residue: [Int] = [] }
    struct Mode { var blockflag = false; var mapping = 0 }

    struct Setup {
        var channels = 0, sampleRate = 0, bs0 = 0, bs1 = 0
        var books: [Codebook] = [], floors: [Floor1] = [], residues: [Residue] = [], mappings: [Mapping] = [], modes: [Mode] = []

        static func parse(identification id: [UInt8], setup st: [UInt8]) -> Setup? {
            var s = Setup()
            guard id.count >= 30, id[0] == 1, Array(id[1..<7]) == Array("vorbis".utf8) else { return nil }
            s.channels = Int(id[11])
            s.sampleRate = Int(UInt32(id[12]) | UInt32(id[13]) << 8 | UInt32(id[14]) << 16 | UInt32(id[15]) << 24)
            s.bs0 = 1 << Int(id[28] & 15); s.bs1 = 1 << Int(id[28] >> 4)
            guard s.channels > 0, s.sampleRate > 0, s.bs0 >= 64, s.bs1 >= s.bs0, s.bs1 <= 8192 else { return nil }
            guard st.count > 7, st[0] == 5, Array(st[1..<7]) == Array("vorbis".utf8) else { return nil }
            return st.withUnsafeBufferPointer { buf -> Setup? in
                var r = BitReader(buf.baseAddress!.advanced(by: 7), buf.count - 7)
                let nb = Int(r.read(8)) + 1
                for _ in 0..<nb { guard let cb = Codebook.parse(&r) else { return nil }; s.books.append(cb) }
                for _ in 0..<(Int(r.read(6)) + 1) { if r.read(16) != 0 { return nil } }          // time domain (tak dipakai)
                let nf = Int(r.read(6)) + 1
                for _ in 0..<nf {
                    guard r.read(16) == 1, let f = Floor1.parse(&r, books: nb) else { return nil }   // floor 0 tidak didukung
                    s.floors.append(f)
                }
                let nr = Int(r.read(6)) + 1
                for _ in 0..<nr {
                    var rs = Residue(); rs.type = Int(r.read(16)); guard rs.type <= 2 else { return nil }
                    rs.begin = Int(r.read(24)); rs.end = Int(r.read(24)); rs.psize = Int(r.read(24)) + 1
                    rs.classes = Int(r.read(6)) + 1; rs.classbook = Int(r.read(8))
                    guard rs.classbook < nb else { return nil }
                    var cascade = [Int]()
                    for _ in 0..<rs.classes { let low = Int(r.read(3)); let hi = r.flag() ? Int(r.read(5)) : 0; cascade.append(hi * 8 + low) }
                    for c in 0..<rs.classes {
                        var bk = [Int](repeating: -1, count: 8)
                        for j in 0..<8 where cascade[c] & (1 << j) != 0 { let b = Int(r.read(8)); if b >= nb { return nil }; bk[j] = b }
                        rs.books.append(bk)
                    }
                    s.residues.append(rs)
                }
                let nm = Int(r.read(6)) + 1
                for _ in 0..<nm {
                    guard r.read(16) == 0 else { return nil }
                    var m = Mapping()
                    if r.flag() { m.submaps = Int(r.read(4)) + 1 }
                    if r.flag() {
                        let steps = Int(r.read(8)) + 1; let bits = ilog(s.channels - 1)
                        for _ in 0..<steps {
                            let mag = Int(r.read(bits)), ang = Int(r.read(bits))
                            guard mag != ang, mag < s.channels, ang < s.channels else { return nil }
                            m.coupling.append((mag, ang))
                        }
                    }
                    guard r.read(2) == 0 else { return nil }
                    if m.submaps > 1 { for _ in 0..<s.channels { let v = Int(r.read(4)); guard v < m.submaps else { return nil }; m.mux.append(v) } }
                    else { m.mux = [Int](repeating: 0, count: s.channels) }
                    for _ in 0..<m.submaps {
                        _ = r.read(8)
                        let f = Int(r.read(8)), rr = Int(r.read(8))
                        guard f < s.floors.count, rr < s.residues.count else { return nil }
                        m.floor.append(f); m.residue.append(rr)
                    }
                    s.mappings.append(m)
                }
                let nmo = Int(r.read(6)) + 1
                for _ in 0..<nmo {
                    var mo = Mode(); mo.blockflag = r.flag()
                    guard r.read(16) == 0, r.read(16) == 0 else { return nil }
                    mo.mapping = Int(r.read(8)); guard mo.mapping < s.mappings.count else { return nil }
                    s.modes.append(mo)
                }
                guard r.flag(), !r.eop else { return nil }
                return s
            }
        }
    }

    // MARK: IMDCT (via DCT-IV memakai FFT kompleks N/4 titik)

    final class IMDCT {
        let n: Int                        // panjang jendela
        private let m: Int                // jumlah koefisien = n/2
        private let h: Int                // titik FFT = n/4
        private var twRe: [Float], twIm: [Float], rev: [Int]
        private var preRe: [Float], preIm: [Float]
        private var bufRe: [Float], bufIm: [Float], u: [Float]
        init(n: Int) {
            self.n = n; m = n / 2; h = n / 4
            twRe = (0..<max(1, h / 2)).map { Float(cos(-2 * Double.pi * Double($0) / Double(n / 4))) }
            twIm = (0..<max(1, h / 2)).map { Float(sin(-2 * Double.pi * Double($0) / Double(n / 4))) }
            var bits = 0; while (1 << bits) < n / 4 { bits += 1 }
            rev = (0..<(n / 4)).map { i in var r = 0; for b in 0..<bits where i & (1 << b) != 0 { r |= 1 << (bits - 1 - b) }; return r }
            preRe = (0..<(n / 4)).map { Float(cos(-Double.pi * (Double($0) + 0.125) / Double(n / 2))) }
            preIm = (0..<(n / 4)).map { Float(sin(-Double.pi * (Double($0) + 0.125) / Double(n / 2))) }
            bufRe = [Float](repeating: 0, count: n / 4); bufIm = bufRe; u = [Float](repeating: 0, count: n / 2)
        }

        /// DCT-IV ukuran m: u[k] = Σ x[j]·cos(π/m·(j+½)(k+½)).
        private func dct4(_ x: UnsafePointer<Float>) {
            for j in 0..<h {
                let a = x[2 * j], b = x[m - 1 - 2 * j]
                let r = rev[j]
                bufRe[r] = a * preRe[j] - b * preIm[j]
                bufIm[r] = a * preIm[j] + b * preRe[j]
            }
            var size = 2
            while size <= h {
                let half = size / 2, step = h / size
                var start = 0
                while start < h {
                    for k in 0..<half {
                        let wr = twRe[k * step], wi = twIm[k * step]
                        let i0 = start + k, i1 = i0 + half
                        let tr = bufRe[i1] * wr - bufIm[i1] * wi, ti = bufRe[i1] * wi + bufIm[i1] * wr
                        bufRe[i1] = bufRe[i0] - tr; bufIm[i1] = bufIm[i0] - ti
                        bufRe[i0] += tr; bufIm[i0] += ti
                    }
                    start += size
                }
                size <<= 1
            }
            for k in 0..<h {
                let yr = bufRe[k] * preRe[k] - bufIm[k] * preIm[k]
                let yi = bufRe[k] * preIm[k] + bufIm[k] * preRe[k]
                u[2 * k] = yr; u[m - 1 - 2 * k] = -yi
            }
        }

        /// `spectrum` (n/2 koefisien) → `out` (n sampel), tanpa jendela dan tanpa skala tambahan.
        func inverse(_ spectrum: UnsafePointer<Float>, _ out: UnsafeMutablePointer<Float>) {
            dct4(spectrum)
            let q = m / 2
            for i in 0..<q { out[i] = u[i + q] }                       // i' = i + m/2 < m
            for i in q..<(q + m) { out[i] = -u[2 * m - 1 - (i + q)] }    // m ≤ i' < 2m
            for i in (q + m)..<n { out[i] = -u[i + q - 2 * m] }          // i' ≥ 2m
        }
    }

    // MARK: dekoder paket

    struct Decoder {
        let s: Setup
        var imdct: [Int: IMDCT] = [:]
        var windows: [Int: [Float]] = [:]
        var pending: [Float] = []         // separuh kanan blok sebelumnya, per kanal berurutan (channels × prevN/2)
        var prevN = 0
        var havePrev = false

        init(setup: Setup) { s = setup }

        mutating func window(blockflag: Bool, prev: Bool, next: Bool) -> [Float] {
            let key = (blockflag ? 4 : 0) | (prev ? 2 : 0) | (next ? 1 : 0)
            if let w = windows[key] { return w }
            let n = blockflag ? s.bs1 : s.bs0, c = n / 2
            var lStart = 0, lEnd = c, lN = n / 2, rStart = c, rEnd = n, rN = n / 2
            if blockflag && !prev { lStart = n / 4 - s.bs0 / 4; lEnd = n / 4 + s.bs0 / 4; lN = s.bs0 / 2 }
            if blockflag && !next { rStart = n * 3 / 4 - s.bs0 / 4; rEnd = n * 3 / 4 + s.bs0 / 4; rN = s.bs0 / 2 }
            var w = [Float](repeating: 0, count: n)
            for i in 0..<n {
                if i < lStart { w[i] = 0 }
                else if i < lEnd { let t = sin((Double(i - lStart) + 0.5) / Double(lN) * Double.pi / 2); w[i] = Float(sin(Double.pi / 2 * t * t)) }
                else if i < rStart { w[i] = 1 }
                else if i < rEnd { let t = sin((Double(i - rStart) + 0.5) / Double(rN) * Double.pi / 2); w[i] = Float(cos(Double.pi / 2 * t * t)) }      // turun = cermin jendela naik (jumlah kuadrat = 1)
                else { w[i] = 0 }
            }
            windows[key] = w; return w
        }

        /// Kurva lantai (n/2 nilai) atau nil bila kanal tidak memakai lantai di paket ini.
        func floorCurve(_ f: Floor1, _ r: inout BitReader, half: Int) -> [Float]? {
            guard r.flag() else { return nil }
            let range = f.range, rb = ilog(range - 1)
            var y = [Int](repeating: 0, count: f.x.count)
            y[0] = Int(r.read(rb)); y[1] = Int(r.read(rb))
            var off = 2
            for pc in f.partitionClass {
                let cdim = f.classDim[pc], cbits = f.classSub[pc], csub = (1 << cbits) - 1
                var cval = 0
                if cbits > 0 { cval = s.books[f.classMaster[pc]].decode(&r); if cval < 0 { return nil } }
                for _ in 0..<cdim {
                    let book = f.subBooks[pc][cval & csub]; cval >>= cbits
                    if book >= 0 { let v = s.books[book].decode(&r); if v < 0 { return nil }; y[off] = v } else { y[off] = 0 }
                    off += 1
                }
            }
            if r.eop { return nil }
            let n = f.x.count
            var finalY = y, step2 = [Bool](repeating: false, count: n)
            step2[0] = true; step2[1] = true
            func renderPoint(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ x: Int) -> Int {
                let dy = y1 - y0, adx = x1 - x0, ady = abs(dy)
                let off = ady * (x - x0) / adx
                return dy < 0 ? y0 - off : y0 + off
            }
            if n > 2 {
                for i in 2..<n {
                    let lo = f.lowN[i], hi = f.highN[i]
                    let pred = renderPoint(f.x[lo], finalY[lo], f.x[hi], finalY[hi], f.x[i])
                    let val = y[i], highroom = range - pred, lowroom = pred, room = min(highroom, lowroom) * 2
                    if val != 0 {
                        step2[lo] = true; step2[hi] = true; step2[i] = true
                        if val >= room { finalY[i] = highroom > lowroom ? val - lowroom + pred : pred - val + highroom - 1 }
                        else { finalY[i] = val % 2 == 1 ? pred - (val + 1) / 2 : pred + val / 2 }
                    } else { step2[i] = false; finalY[i] = pred }
                }
            }
            var curve = [Float](repeating: 0, count: half)
            let mult = f.multiplier
            var hx = 0, lx = 0, ly = finalY[f.sorted[0]] * mult
            func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) {
                let dy = y1 - y0, adx = x1 - x0, ady = abs(dy)
                guard adx > 0 else { return }
                let base = dy / adx, sy = dy < 0 ? base - 1 : base + 1, rem = ady - abs(base) * adx
                var x = x0, yy = y0, err = 0
                if x < half { curve[x] = dBTable[max(0, min(255, yy))] }
                x += 1
                while x < x1 {
                    err += rem
                    if err >= adx { err -= adx; yy += sy } else { yy += base }
                    if x < half { curve[x] = dBTable[max(0, min(255, yy))] }
                    x += 1
                }
            }
            for k in 1..<n {
                let idx = f.sorted[k]
                if step2[idx] {
                    let hy = finalY[idx] * mult; hx = f.x[idx]
                    line(lx, ly, hx, hy); lx = hx; ly = hy
                }
            }
            if hx < half { let v = dBTable[max(0, min(255, ly))]; for x in hx..<half { curve[x] = v } }
            return curve
        }

        /// Dekode residu satu submap; `vectors` = vektor tiap kanal submap (panjang half) yang ditambahkan.
        func decodeResidue(_ rs: Residue, _ r: inout BitReader, half: Int, vectors: inout [[Float]], skip: [Bool]) {
            let ch = vectors.count
            guard ch > 0 else { return }
            let isTwo = rs.type == 2
            let size = isTwo ? half * ch : half
            if isTwo && skip.allSatisfy({ $0 }) { return }
            if !isTwo && skip.allSatisfy({ $0 }) { return }
            let begin = min(rs.begin, size), end = min(rs.end, size)
            let toRead = end - begin
            guard toRead > 0 else { return }
            let classbook = s.books[rs.classbook]
            let cpc = classbook.dimensions
            let parts = toRead / rs.psize
            guard parts > 0 else { return }
            let nvec = isTwo ? 1 : ch
            var work = isTwo ? [[Float](repeating: 0, count: size)] : vectors
            var classes = [[Int]](repeating: [Int](repeating: 0, count: parts + cpc), count: nvec)
            for pass in 0..<8 {
                var pc = 0
                while pc < parts {
                    if pass == 0 {
                        for j in 0..<nvec where isTwo || !skip[j] {
                            var temp = classbook.decode(&r)
                            if temp < 0 || r.eop { copyBack(isTwo, work, &vectors, half, ch); return }
                            var i = cpc - 1
                            while i >= 0 { classes[j][i + pc] = temp % rs.classes; temp /= rs.classes; i -= 1 }
                        }
                    }
                    var i = 0
                    while i < cpc && pc < parts {
                        for j in 0..<nvec where isTwo || !skip[j] {
                            let vqclass = classes[j][pc]
                            let bk = rs.books[vqclass][pass]
                            if bk >= 0 {
                                let book = s.books[bk]
                                guard !book.vq.isEmpty else { copyBack(isTwo, work, &vectors, half, ch); return }
                                let offset = begin + pc * rs.psize, d = book.dimensions
                                if rs.type == 0 {
                                    let step = rs.psize / d
                                    for ii in 0..<step {
                                        let e = book.decode(&r); if e < 0 || r.eop { copyBack(isTwo, work, &vectors, half, ch); return }
                                        for k in 0..<d { work[j][offset + ii + k * step] += book.vq[e * d + k] }
                                    }
                                } else {
                                    var ii = 0
                                    while ii < rs.psize {
                                        let e = book.decode(&r); if e < 0 || r.eop { copyBack(isTwo, work, &vectors, half, ch); return }
                                        for k in 0..<d where offset + ii + k < size { work[j][offset + ii + k] += book.vq[e * d + k] }
                                        ii += d
                                    }
                                }
                            }
                        }
                        pc += 1; i += 1
                    }
                }
            }
            copyBack(isTwo, work, &vectors, half, ch)
        }

        private func copyBack(_ isTwo: Bool, _ work: [[Float]], _ vectors: inout [[Float]], _ half: Int, _ ch: Int) {
            if isTwo { for i in 0..<half { for c in 0..<ch { vectors[c][i] = work[0][i * ch + c] } } } else { vectors = work }
        }

        /// Menambahkan blok berjendela `cur` (channels × n, per kanal berurutan) ke sisa blok sebelumnya dan menulis PCM yang sudah lengkap
        /// (prevN/4 + n/4 frame: dari pusat jendela sebelumnya sampai pusat jendela ini).
        mutating func overlapAdd(cur: [Float], n: Int, channels ch: Int, into out: inout [Int16]) {
            let half = n / 2
            if havePrev {
                let frames = prevN / 4 + n / 4
                let ph = prevN / 2
                for j in 0..<frames {
                    for c in 0..<ch {
                        var v: Float = j < ph ? pending[c * ph + j] : 0
                        let ci = n / 4 + j - prevN / 4
                        if ci >= 0 && ci < n { v += cur[c * n + ci] }
                        out.append(Int16(max(-32768, min(32767, (v * 32768).rounded()))))
                    }
                }
            }
            var np = [Float](repeating: 0, count: ch * half)
            for c in 0..<ch { for i in 0..<half { np[c * half + i] = cur[c * n + half + i] } }
            pending = np; prevN = n; havePrev = true
        }

        mutating func decodePacket(_ bytes: [UInt8], into out: inout [Int16]) {
            guard !bytes.isEmpty else { return }
            bytes.withUnsafeBufferPointer { buf in
                var r = BitReader(buf.baseAddress!, buf.count)
                guard r.read(1) == 0 else { return }
                let mode = Int(r.read(ilog(s.modes.count - 1)))
                guard mode < s.modes.count else { return }
                let md = s.modes[mode], mp = s.mappings[md.mapping]
                let n = md.blockflag ? s.bs1 : s.bs0, half = n / 2
                var prevFlag = false, nextFlag = false
                if md.blockflag { prevFlag = r.flag(); nextFlag = r.flag() }
                let ch = s.channels
                var floors = [[Float]?](repeating: nil, count: ch)
                var noResidue = [Bool](repeating: true, count: ch)
                for c in 0..<ch {
                    let f = s.floors[mp.floor[mp.mux[c]]]
                    floors[c] = floorCurve(f, &r, half: half)
                    noResidue[c] = floors[c] == nil
                }
                for st in mp.coupling where !noResidue[st.mag] || !noResidue[st.ang] { noResidue[st.mag] = false; noResidue[st.ang] = false }
                var spec = [[Float]](repeating: [Float](repeating: 0, count: half), count: ch)
                for sm in 0..<mp.submaps {
                    var idx = [Int](), skip = [Bool]()
                    for c in 0..<ch where mp.mux[c] == sm { idx.append(c); skip.append(noResidue[c]) }
                    var vecs = idx.map { spec[$0] }
                    decodeResidue(s.residues[mp.residue[sm]], &r, half: half, vectors: &vecs, skip: skip)
                    for (k, c) in idx.enumerated() { spec[c] = vecs[k] }
                }
                for st in mp.coupling.reversed() {
                    for i in 0..<half {
                        let m = spec[st.mag][i], a = spec[st.ang][i]
                        var nm: Float, na: Float
                        if m > 0 { if a > 0 { nm = m; na = m - a } else { na = m; nm = m + a } }
                        else { if a > 0 { nm = m; na = m + a } else { na = m; nm = m - a } }
                        spec[st.mag][i] = nm; spec[st.ang][i] = na
                    }
                }
                let w = window(blockflag: md.blockflag, prev: prevFlag, next: nextFlag)
                let tr: IMDCT
                if let t = imdct[n] { tr = t } else { tr = IMDCT(n: n); imdct[n] = tr }
                var cur = [Float](repeating: 0, count: ch * n)
                var tmp = [Float](repeating: 0, count: n)
                for c in 0..<ch {
                    if let fl = floors[c] {
                        for i in 0..<half { spec[c][i] *= fl[i] }
                        spec[c].withUnsafeBufferPointer { sp in tmp.withUnsafeMutableBufferPointer { tp in tr.inverse(sp.baseAddress!, tp.baseAddress!) } }
                        for i in 0..<n { cur[c * n + i] = tmp[i] * w[i] }
                    }
                }
                overlapAdd(cur: cur, n: n, channels: ch, into: &out)
            }
        }
    }
}
