import XCTest
import AVFoundation
@testable import CintaiAkuReaderPlayer

/// Dekoder Vorbis Swift (satu-satunya jalan di iOS, tempat AudioToolbox tidak membaca OGG) dibandingkan dengan AudioToolbox di macOS sebagai pembanding.
final class VorbisDecoderTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    /// PCM Int16 dari WAV 44-byte buatan kita.
    static func pcm(_ wav: Data) -> [Int16] {
        wav.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
    }

    /// Geser (frame) terkecil agar `ours[i + geser] == ref[i]` dalam ±1 LSB di seluruh bagian yang tumpang tindih; nil bila tak ada.
    /// AudioToolbox memotong beberapa frame (bs0/2) di awal aliran dibanding aturan libvorbis; selebihnya harus identik.
    static func alignment(ours: [Int16], ref: [Int16], channels: Int) -> Int? {
        for shift in [0, 64, 128, 192, 256, 512, 1024] {
            let n = min(ours.count - shift * channels, ref.count)
            guard n > 1000 else { continue }
            var ok = true
            for i in 0..<n where abs(Int(ours[i + shift * channels]) - Int(ref[i])) > 1 { ok = false; break }
            if ok { return shift }
        }
        return nil
    }

    func testMatchesAudioToolboxSampleForSample() throws {
        for n in ["00250001.ogg", "SE013.ogg", "SystemVoice1102.ogg", "SystemVoice0201.ogg"] {
            let d = try XCTUnwrap(a.data(n), n)
            let ours = try XCTUnwrap(VorbisDecoder.decode(d), "dekoder gagal: \(n)")
            guard let ref = OggPlayback.wavViaAudioToolbox(d) else { throw XCTSkip("AudioToolbox di platform ini tidak membaca OGG (iOS); pembanding hanya di macOS") }
            XCTAssertEqual(ours.samples.count, Self.pcm(ref).count, "jumlah sampel \(n)")
            XCTAssertEqual(ours.channels, 2); XCTAssertEqual(ours.sampleRate, 44100)
            let shift = Self.alignment(ours: ours.samples, ref: Self.pcm(ref), channels: ours.channels)
            XCTAssertNotNil(shift, "tidak identik dengan AudioToolbox: \(n)")
            XCTAssertLessThanOrEqual(shift ?? 0, 256, n)
        }
    }

    func testMonoAndLongBGMAlsoMatch() throws {
        // BGM panjang (blok panjang dominan) dan semua kanal: bandingkan 20 detik pertama
        let d = try XCTUnwrap(a.data("BGM99.ogg"))
        let ours = try XCTUnwrap(VorbisDecoder.decode(d))
        guard let refWav = OggPlayback.wavViaAudioToolbox(d) else { throw XCTSkip("pembanding hanya di macOS") }
        let ref = Self.pcm(refWav)
        let cut = min(ours.samples.count, ref.count, 44100 * 2 * 20)
        XCTAssertNotNil(Self.alignment(ours: Array(ours.samples.prefix(cut + 2048)), ref: Array(ref.prefix(cut)), channels: ours.channels))
        if let sec = OggDuration.seconds(d) { XCTAssertEqual(Double(ours.frames) / Double(ours.sampleRate), sec, accuracy: 0.01) }
    }

    func testWavFallbackProducesValidPlayableFile() throws {
        let d = try XCTUnwrap(a.data("SystemVoice1102.ogg"))
        let w = try XCTUnwrap(OggPlayback.wavViaVorbisDecoder(d))
        XCTAssertEqual(String(decoding: w.prefix(4), as: UTF8.self), "RIFF"); XCTAssertEqual(String(decoding: w[8..<16], as: UTF8.self), "WAVEfmt ")
        let p = try AVAudioPlayer(data: w); XCTAssertTrue(p.prepareToPlay())                 // hanya disiapkan, TIDAK diputar (tes tidak boleh bersuara)
        XCTAssertEqual(p.duration, OggDuration.seconds(d) ?? 0, accuracy: 0.05)
    }

    func testGarbageEmptyAndTruncatedInputs() throws {
        XCTAssertNil(VorbisDecoder.decode(Data()))
        XCTAssertNil(VorbisDecoder.decode(Data(repeating: 7, count: 4000)))
        let d = try XCTUnwrap(a.data("SystemVoice1102.ogg"))
        XCTAssertNil(VorbisDecoder.decode(d.prefix(100)))                                   // tanpa header lengkap
        let full = try XCTUnwrap(VorbisDecoder.decode(d))
        let half = try XCTUnwrap(VorbisDecoder.decode(d.prefix(d.count / 2)))               // terpotong: sebanyak yang bisa, tanpa crash
        XCTAssertLessThan(half.samples.count, full.samples.count); XCTAssertGreaterThan(half.samples.count, 1000)
        var broken = d; for i in stride(from: 6000, to: min(broken.count, 9000), by: 7) { broken[i] ^= 0x5A }
        _ = VorbisDecoder.decode(broken)                                                      // data rusak: boleh gagal atau berisik, tidak boleh crash
    }

    func testOggPacketParsingFindsThreeHeadersAndGranules() throws {
        let d = try XCTUnwrap(a.data("00250001.ogg"))
        let pk = try XCTUnwrap(VorbisDecoder.OggPackets.parse(d))
        XCTAssertEqual(pk.packets[0][0], 1); XCTAssertEqual(pk.packets[1][0], 3); XCTAssertEqual(pk.packets[2][0], 5)
        XCTAssertEqual(pk.packets.count, pk.packetGranules.count)
        XCTAssertEqual(pk.packetGranules.last, pk.finalGranule)
        XCTAssertEqual(Double(pk.finalGranule ?? 0) / 44100, OggDuration.seconds(d) ?? -1, accuracy: 1e-6)
        XCTAssertEqual(pk.packetGranules.prefix(3).filter { $0 >= 0 }.count, 3)             // halaman header bergranule 0
    }
}

final class VorbisPiecesTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testHuffmanAssignmentMatchesTheSpecExample() throws {
        // spesifikasi Vorbis I §3.2.1: panjang 2,4,4,4,4,2,3,3
        let c = try XCTUnwrap(VorbisDecoder.Codebook.assignCodes(lengths: [2, 4, 4, 4, 4, 2, 3, 3]))
        XCTAssertEqual(c, [0b00, 0b0100, 0b0101, 0b0110, 0b0111, 0b10, 0b110, 0b111])
    }
    func testHuffmanOverpopulatedTreeIsRejectedAndSingleEntryAllowed() {
        XCTAssertNil(VorbisDecoder.Codebook.assignCodes(lengths: [1, 1, 1]))
        XCTAssertEqual(VorbisDecoder.Codebook.assignCodes(lengths: [1]), [0])
        XCTAssertEqual(VorbisDecoder.Codebook.assignCodes(lengths: [0, 3, 0, 3]), [0, 0b000, 0, 0b001])         // entri tak terpakai dilewati
    }
    func testBitReaderIsLeastSignificantBitFirstAndPastTheEndReadsZero() {
        let bytes: [UInt8] = [0b1011_0001, 0xFF]
        bytes.withUnsafeBufferPointer { b in
            var r = VorbisDecoder.BitReader(b.baseAddress!, b.count)
            XCTAssertEqual(r.read(1), 1); XCTAssertEqual(r.read(3), 0); XCTAssertEqual(r.read(4), 0b1011)
            XCTAssertEqual(r.read(8), 0xFF); XCTAssertFalse(r.eop)
            XCTAssertEqual(r.read(5), 0); XCTAssertTrue(r.eop)
        }
        [UInt8]([0x78, 0x56, 0x34, 0x12, 0xEF]).withUnsafeBufferPointer { b in
            var r = VorbisDecoder.BitReader(b.baseAddress!, b.count)
            XCTAssertEqual(r.read(32), 0x1234_5678)
            XCTAssertEqual(r.read(4), 0xF)
        }
    }
    func testVorbisFloatUnpackAndIlog() {
        XCTAssertEqual(VorbisDecoder.float32Unpack(788 << 21 | 1), 1.0)
        XCTAssertEqual(VorbisDecoder.float32Unpack(0x8000_0000 | 788 << 21 | 3), -3.0)
        XCTAssertEqual(VorbisDecoder.float32Unpack(787 << 21 | 1), 0.5)
        XCTAssertEqual([0, 1, 2, 3, 4, 255, 256].map { VorbisDecoder.ilog($0) }, [0, 1, 2, 2, 3, 8, 9])
    }
    func testFloorTableIsMonotonicWithKnownEnds() {
        let t = VorbisDecoder.dBTable
        XCTAssertEqual(t.count, 256); XCTAssertEqual(t[255], 1, accuracy: 1e-6); XCTAssertEqual(t[0], 1.0649863e-7, accuracy: 1e-12)
        XCTAssertEqual(t[1], 1.1341951e-07, accuracy: 1e-12)          // nilai tabel libvorbis
        for i in 1..<256 { XCTAssertGreaterThan(t[i], t[i - 1]) }
    }
    func testHeadTrimFollowsLibvorbisRule() {
        XCTAssertEqual(VorbisDecoder.headTrim(decodedFrames: 19008, granule: 19008, isLastPacket: false), 0)
        XCTAssertEqual(VorbisDecoder.headTrim(decodedFrames: 19200, granule: 19008, isLastPacket: false), 192)
        XCTAssertEqual(VorbisDecoder.headTrim(decodedFrames: 18000, granule: 19008, isLastPacket: false), 0)           // kurang: tak ada pemotongan
        XCTAssertEqual(VorbisDecoder.headTrim(decodedFrames: 19200, granule: 19008, isLastPacket: true), 0)            // halaman terakhir: akhir yang dipotong
        XCTAssertEqual(VorbisDecoder.headTrim(decodedFrames: 100, granule: -1, isLastPacket: false), 0)
    }
}

final class IMDCTTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testFastTransformMatchesDirectFormula() {
        for n in [64, 128, 256, 2048] {
            let m = n / 2
            var x = [Float](repeating: 0, count: m)
            var seed: UInt32 = 12345
            for i in 0..<m { seed = seed &* 1664525 &+ 1013904223; x[i] = Float(Int(seed >> 16) % 2001 - 1000) / 1000 }
            var fast = [Float](repeating: 0, count: n)
            let t = VorbisDecoder.IMDCT(n: n)
            x.withUnsafeBufferPointer { xp in fast.withUnsafeMutableBufferPointer { fp in t.inverse(xp.baseAddress!, fp.baseAddress!) } }
            var worst: Double = 0
            for i in 0..<n {
                var sum = 0.0
                for k in 0..<m { sum += Double(x[k]) * cos(Double.pi / Double(m) * (Double(i) + 0.5 + Double(m) / 2) * (Double(k) + 0.5)) }
                worst = max(worst, abs(sum - Double(fast[i])))
            }
            XCTAssertLessThan(worst, 1e-3 * Double(m).squareRoot(), "n=\(n)")
        }
    }
}

/// Tahap sintesis (jendela + IMDCT + overlap-add) harus merekonstruksi sinyal asli dari MDCT maju buatan sendiri (TDAC), untuk semua kombinasi blok pendek/panjang.
final class VorbisSynthesisTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testPerfectReconstructionForMixedBlockSizes() throws {
        for pat in [[true, true, true, true, true], [false, false, false, false, false], [true, false, true, true], [false, true, true, false, false, true, false, true, true, false, true, true, true]] {
            XCTAssertLessThan(try reconstructionError(pat), 0.0005, "pola \(pat)")
        }
    }

    func reconstructionError(_ pattern: [Bool]) throws -> Double {
        let bs0 = 256, bs1 = 2048
        var setup = VorbisDecoder.Setup(); setup.channels = 1; setup.sampleRate = 44100; setup.bs0 = bs0; setup.bs1 = bs1
        var dec = VorbisDecoder.Decoder(setup: setup)
        var centers = [Int](); var c = 0
        for (i, f) in pattern.enumerated() { let n = f ? bs1 : bs0; if i > 0 { let pn = pattern[i - 1] ? bs1 : bs0; c += pn / 4 + n / 4 }; centers.append(c) }
        let total = centers.last! + bs1
        var seed: UInt32 = 99
        let sig: [Float] = (0..<total).map { _ in seed = seed &* 1664525 &+ 1013904223; return Float(Int(seed >> 16) % 2001 - 1000) / 4000 }
        var out = [Int16]()
        for (i, f) in pattern.enumerated() {
            let n = f ? bs1 : bs0, m = n / 2
            let prevLong = i > 0 ? pattern[i - 1] : false, nextLong = i + 1 < pattern.count ? pattern[i + 1] : false
            let w = dec.window(blockflag: f, prev: prevLong, next: nextLong)
            let start = centers[i] - n / 2
            var x = [Float](repeating: 0, count: n)
            for k in 0..<n { let idx = start + k; x[k] = idx >= 0 && idx < total ? sig[idx] * w[k] : 0 }
            var spec = [Float](repeating: 0, count: m)
            for k in 0..<m { var sum = 0.0; for t in 0..<n { sum += Double(x[t]) * cos(Double.pi / Double(m) * (Double(t) + 0.5 + Double(m) / 2) * (Double(k) + 0.5)) }; spec[k] = Float(sum * 2 / Double(m)) }
            var y = [Float](repeating: 0, count: n)
            let tr = VorbisDecoder.IMDCT(n: n)
            spec.withUnsafeBufferPointer { sp in y.withUnsafeMutableBufferPointer { yp in tr.inverse(sp.baseAddress!, yp.baseAddress!) } }
            for k in 0..<n { y[k] *= w[k] }
            dec.overlapAdd(cur: y, n: n, channels: 1, into: &out)
        }
        var worst = 0.0
        for i in 0..<out.count { let idx = centers[0] + i; if idx < total { worst = max(worst, abs(Double(out[i]) / 32768 - Double(sig[idx]))) } }
        XCTAssertGreaterThan(out.count, 400)
        return worst
    }
}

final class VorbisSpeedTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Hanya melaporkan kecepatan (angka berarti di build Release: `swift test -c release -Xswiftc -enable-testing`).
    func testReportDecodeSpeed() throws {
        let a = PlayerTestEnv.assets
        for n in ["BGM99.ogg", "BGM01.ogg", "00250001.ogg"] {
            guard let d = a.data(n) else { continue }
            let t0 = Date()
            let r = try XCTUnwrap(VorbisDecoder.decode(d))
            let dt = Date().timeIntervalSince(t0)
            let sec = Double(r.frames) / Double(r.sampleRate)
            print("[SPEED] \(n): \(String(format: "%.1f", sec)) detik audio didekode dalam \(String(format: "%.2f", dt)) detik (\(String(format: "%.0f", sec / max(dt, 1e-9)))× waktu nyata), berkas \(d.count / 1024) KB")
        }
    }
}

/// BGM lewat dekode perangkat lunak (iOS) berjalan di latar belakang; tes tetap senyap (`setSilenced`).
@MainActor final class BackgroundBGMDecodeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func waitUntil(_ timeout: TimeInterval = 120, _ cond: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while !cond() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        return cond()
    }
    func testSoftwareDecodedBGMStartsLaterWithoutBlocking() {
        let out = AVAudioOutput(); out.setSilenced(true); out.forceSoftwareDecoding = true
        let t0 = Date()
        out.playBGM(name: "BGM99.ogg") { [a] in a.data("BGM99.ogg") }
        XCTAssertLessThan(Date().timeIntervalSince(t0), 0.5)                               // kembali segera, dekode belum selesai
        XCTAssertFalse(out.bgmIsLoaded); XCTAssertFalse(out.bgmFinished)
        XCTAssertTrue(waitUntil { out.bgmIsLoaded }); XCTAssertTrue(out.failures.isEmpty, "\(out.failures)")
        out.stopAll()
    }
    func testStoppingOrReplacingWhileDecodingDiscardsTheLateResult() {
        let out = AVAudioOutput(); out.setSilenced(true); out.forceSoftwareDecoding = true
        out.playBGM(name: "BGM99.ogg") { [a] in a.data("BGM99.ogg") }
        out.stopBGM()
        RunLoop.main.run(until: Date().addingTimeInterval(3))                               // beri waktu dekode selesai
        XCTAssertFalse(out.bgmIsLoaded, "hasil terlambat tidak boleh memulai lagu yang sudah dihentikan")
        out.playBGM(name: "BGM99.ogg") { [a] in a.data("BGM99.ogg") }
        out.playBGM(name: "BGM01.ogg") { [a] in a.data("BGM01.ogg") }                        // ganti lagu saat yang pertama masih didekode
        XCTAssertTrue(waitUntil { out.bgmIsLoaded })
        RunLoop.main.run(until: Date().addingTimeInterval(3))
        XCTAssertTrue(out.failures.isEmpty); out.stopAll()
    }
    func testPlayBGMOnceDoesNotLoopOnTheDecodedPath() {
        let out = AVAudioOutput(); out.setSilenced(true); out.forceSoftwareDecoding = true
        out.playBGMOnce(name: "BGM99.ogg") { [a] in a.data("BGM99.ogg") }
        XCTAssertTrue(waitUntil { out.bgmIsLoaded })
        XCTAssertEqual(out.bgmLoopCount, 0); out.stopAll()
        let loop = AVAudioOutput(); loop.setSilenced(true); loop.forceSoftwareDecoding = true
        loop.playBGM(name: "BGM99.ogg") { [a] in a.data("BGM99.ogg") }
        XCTAssertTrue(waitUntil { loop.bgmIsLoaded }); XCTAssertEqual(loop.bgmLoopCount, -1); loop.stopAll()
    }
}
