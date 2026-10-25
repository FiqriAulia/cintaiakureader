import Foundation
import AVFoundation
import AudioToolbox

/// Keluaran audio. Data dimuat malas lewat `load` (BGM bisa beberapa MB); tidak ada yang ditulis ke disk.
public protocol AudioSink: AnyObject {
    func playBGM(name: String, load: () -> Data?)
    func stopBGM()
    func playSE(name: String, volume: Float, load: () -> Data?)
    func playVoice(name: String, load: () -> Data?)
    func stopVoice()
    /// Penguatan 0…1 untuk BGM yang sedang/akan diputar dan untuk suara; dihitung mesin dari rumus exe (`AudioMix`, §24). Bawaan: tidak melakukan apa pun.
    func setBGMGain(_ g: Float)
    func setVoiceGain(_ g: Float)
    /// Pengali 0…1 untuk SEMUA SE yang sedang/akan berbunyi (opsi Config 159 "Reduce SFX volume when voice is playing", turun ke 0,5 selama suara karakter); bawaan: tidak melakukan apa pun.
    func setSEDuck(_ g: Float)
    /// SE bersaluran (`0x175`): suara baru di saluran yang sama menggantikan yang lama (`FUN_0044aa00`: objek lama `vtable+0x2c` sebelum dibuat yang baru) [V].
    func playSEChannel(_ channel: Int, name: String, volume: Float, load: () -> Data?)
    /// Hentikan SE di saluran (`0x177` = `FUN_0044ac80`: objek suara saluran dihancurkan; saluran < 0 = semua saluran) [V]. Bawaan: tidak melakukan apa pun.
    func stopSEChannel(_ channel: Int)
    /// Hentikan semua SE tanpa saluran (`playSE` / `0x174`): `0x17b(−1)` = `FUN_004208a0` menghancurkan setiap objek SE berkanal < 0 [V]. Bawaan: tidak melakukan apa pun.
    func stopSE()
    /// Apakah SE masih berbunyi: `channel` < 0 = SE mana pun (tanpa saluran maupun bersaluran), selain itu saluran itu. Dipakai `0x17c` (tunggu SE selesai, state 0x1000). Bawaan: tidak berbunyi.
    func isSEPlaying(_ channel: Int) -> Bool
    /// BGM sekali putar (antrean musik galeri) dan penanda "sudah selesai"; bawaan di ekstensi: berulang / tak pernah selesai.
    func playBGMOnce(name: String, load: () -> Data?)
    var bgmFinished: Bool { get }
    /// Bisukan semua suara yang sedang berbunyi (mute pengguna, mode panik, jendela tak aktif); bawaan tak melakukan apa pun.
    func setSilenced(_ on: Bool)
    /// Hentikan SEMUA suara (BGM, suara karakter, SE, saluran SE) — dipakai saat keluar/jendela ditutup.
    func stopAll()
}

public extension AudioSink {
    func setSilenced(_ on: Bool) {}
    func stopAll() { stopBGM(); stopVoice() }
    /// BGM sekali putar (antrean musik galeri: lagu berhenti sendiri lalu butir berikut) dan penanda "sudah selesai"; bawaan: berulang / tak pernah selesai.
    func playBGMOnce(name: String, load: () -> Data?) { playBGM(name: name, load: load) }
    var bgmFinished: Bool { false }
    func setBGMGain(_ g: Float) {}
    func setVoiceGain(_ g: Float) {}
    func setSEDuck(_ g: Float) {}
    func playSEChannel(_ channel: Int, name: String, volume: Float, load: () -> Data?) { playSE(name: name, volume: volume, load: load) }
    func stopSEChannel(_ channel: Int) {}
    func stopSE() {}
    func isSEPlaying(_ channel: Int) -> Bool { false }
}

/// Tidak memutar apa pun (default untuk tes dan mode tanpa suara).
public final class NullAudio: AudioSink {
    public init() {}
    public func playBGM(name: String, load: () -> Data?) {}
    public func stopBGM() {}
    public func playSE(name: String, volume: Float, load: () -> Data?) {}
    public func playVoice(name: String, load: () -> Data?) {}
    public func stopVoice() {}
}

/// Mencatat permintaan audio (tes). `load` tidak dipanggil kecuali `loadData` true, untuk memeriksa bahwa aset nyata ada.
public final class RecordingAudio: AudioSink {
    public enum Event: Equatable { case bgm(String), stopBGM, se(String, Float), voice(String), stopVoice, stopSEChannel(Int), stopSE }
    public private(set) var events: [Event] = []
    public private(set) var missing: [String] = []
    /// Tes: nilai `bgmFinished` yang dilaporkan, dan nama BGM yang diputar sekali (bukan berulang).
    public var finished = false
    public private(set) var silencedFlag = false
    public func setSilenced(_ on: Bool) { silencedFlag = on }
    public private(set) var stoppedAll = 0
    public func stopAll() { stoppedAll += 1; events.append(.stopBGM); events.append(.stopVoice) }
    public private(set) var onceBGM: [String] = []
    public var bgmFinished: Bool { finished }
    public func playBGMOnce(name: String, load: () -> Data?) { onceBGM.append(name); playBGM(name: name, load: load) }
    /// Riwayat penguatan (terpisah dari `events` agar uji lama tetap utuh).
    public private(set) var bgmGains: [Float] = [], voiceGains: [Float] = [], seDucks: [Float] = []
    public private(set) var seChannels: [(channel: Int, name: String)] = []
    public var loadData = false
    public init(loadData: Bool = false) { self.loadData = loadData }
    private func check(_ name: String, _ load: () -> Data?) {
        if loadData, load() == nil { missing.append(name) }
    }
    public func playBGM(name: String, load: () -> Data?) { events.append(.bgm(name)); check(name, load) }
    public func stopBGM() { events.append(.stopBGM) }
    public func playSE(name: String, volume: Float, load: () -> Data?) { events.append(.se(name, volume)); check(name, load) }
    public func playVoice(name: String, load: () -> Data?) { events.append(.voice(name)); check(name, load) }
    public func stopVoice() { events.append(.stopVoice) }
    public func stopSEChannel(_ channel: Int) { events.append(.stopSEChannel(channel)) }
    public func stopSE() { events.append(.stopSE) }
    /// Tes: saluran yang dianggap masih berbunyi (−1 = SE tanpa saluran).
    public var playingSE: Set<Int> = []
    public func isSEPlaying(_ channel: Int) -> Bool { channel < 0 ? !playingSE.isEmpty : playingSE.contains(channel) }
    public func playSEChannel(_ channel: Int, name: String, volume: Float, load: () -> Data?) { seChannels.append((channel, name)); playSE(name: name, volume: volume, load: load) }
    public func setBGMGain(_ g: Float) { bgmGains.append(g) }
    public func setVoiceGain(_ g: Float) { voiceGains.append(g) }
    public func setSEDuck(_ g: Float) { seDucks.append(g) }
}

/// AVAudioPlayer dari `Data`. OGG Vorbis terbaca native di macOS 26.7 (diuji di sesi ini); di iOS BELUM diuji.
public final class AVAudioOutput: AudioSink {
    private var bgm: AVAudioPlayer?
    private var voice: AVAudioPlayer?
    private var effects: [AVAudioPlayer] = []
    private var bgmGain: Float = 1, voiceGain: Float = 1
    private var channels: [Int: AVAudioPlayer] = [:]
    public private(set) var failures: [String] = []
    public init() {
        #if os(iOS)
        // iPad: tanpa kategori playback suara mati saat tombol senyap/di-mute dan tidak bercampur dengan benar; voice+BGM+SE harus berjalan bersamaan
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    private func make(_ name: String, _ load: () -> Data?) -> AVAudioPlayer? {
        guard let d = load() else { failures.append("tidak ada: \(name)"); return nil }
        guard let p = OggPlayback.player(from: d) else { failures.append("gagal dekode: \(name)"); return nil }
        return p
    }

    public var bgmFinished: Bool { bgm.map { !$0.isPlaying } ?? false }        // BGM yang masih didekode di latar belakang = belum selesai (nil ⇒ false)
    /// Tes: paksa jalur dekode perangkat lunak (seperti iOS) walau AVAudioPlayer bisa membaca OGG langsung.
    var forceSoftwareDecoding = false
    var bgmIsLoaded: Bool { bgm != nil }
    var bgmLoopCount: Int? { bgm?.numberOfLoops }
    private var bgmToken = 0
    public func playBGMOnce(name: String, load: () -> Data?) { playBGM(name: name, load: load, loops: 0) }
    public func playBGM(name: String, load: () -> Data?) {
        playBGM(name: name, load: load, loops: -1)   // BGM berulang: titik ulang awal = kolom 3 bgm.dat = 0 di 58/58 baris (§24) [K]
    }
    private func playBGM(name: String, load: () -> Data?, loops: Int) {
        bgm?.stop(); bgm = nil
        bgmToken += 1; let token = bgmToken
        guard let d = load() else { failures.append("tidak ada: \(name)"); return }
        if !forceSoftwareDecoding, let p = OggPlayback.quickPlayer(from: d) { startBGM(p, loops: loops); return }
        // dekode perangkat lunak (iOS): di latar belakang supaya tampilan tidak macet; hasil dibuang bila BGM diganti/dihentikan selama menunggu
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let p = OggPlayback.decodedPlayer(from: d)
            DispatchQueue.main.async {
                guard let self, self.bgmToken == token else { return }
                if let p { self.startBGM(p, loops: loops) } else { self.failures.append("gagal dekode: \(name)") }
            }
        }
    }
    private func startBGM(_ p: AVAudioPlayer, loops: Int) {
        bgm = p; p.numberOfLoops = loops; p.volume = silenced ? 0 : bgmGain; p.play()
    }
    public func stopBGM() { bgmToken += 1; bgm?.stop(); bgm = nil }
    public func playSE(name: String, volume: Float, load: () -> Data?) {
        effects.removeAll { !$0.isPlaying }
        if let p = make(name, load) { seBase[ObjectIdentifier(p)] = volume; p.volume = silenced ? 0 : volume * seDuck; p.play(); effects.append(p) }
    }
    public func playVoice(name: String, load: () -> Data?) {
        voice?.stop()
        voice = make(name, load)
        voice?.volume = silenced ? 0 : voiceGain
        voice?.play()
    }
    public func stopVoice() { voice?.stop(); voice = nil }
    public func playSEChannel(_ channel: Int, name: String, volume: Float, load: () -> Data?) {
        channels[channel]?.stop()
        channels[channel] = nil
        if let p = make(name, load) { seBase[ObjectIdentifier(p)] = volume; p.volume = silenced ? 0 : volume * seDuck; p.play(); channels[channel] = p }
    }
    public func stopSEChannel(_ channel: Int) {
        if channel < 0 { for p in channels.values { p.stop() }; channels.removeAll() }
        else { channels[channel]?.stop(); channels[channel] = nil }
    }
    public func stopSE() { for p in effects { p.stop() }; effects.removeAll() }
    public func isSEPlaying(_ channel: Int) -> Bool {
        if channel < 0 { return effects.contains { $0.isPlaying } || channels.values.contains { $0.isPlaying } }
        return channels[channel]?.isPlaying ?? false
    }
    public func stopAll() {
        bgmToken += 1; bgm?.stop(); bgm = nil; voice?.stop(); voice = nil
        for p in effects { p.stop() }; effects.removeAll()
        for p in channels.values { p.stop() }; channels.removeAll()
    }
    private var silenced = false
    /// Volume dasar tiap SE (tanpa pengali penurunan) dan pengali penurunan saat ini (`setSEDuck`).
    private var seBase: [ObjectIdentifier: Float] = [:]
    private var seDuck: Float = 1
    private func applySEVolumes() {
        seBase = seBase.filter { k, _ in effects.contains { ObjectIdentifier($0) == k } || channels.values.contains { ObjectIdentifier($0) == k } }
        for p in effects { p.volume = silenced ? 0 : (seBase[ObjectIdentifier(p)] ?? 1) * seDuck }
        for p in channels.values { p.volume = silenced ? 0 : (seBase[ObjectIdentifier(p)] ?? 1) * seDuck }
    }
    public func setSilenced(_ on: Bool) {
        silenced = on
        bgm?.volume = on ? 0 : bgmGain; voice?.volume = on ? 0 : voiceGain
        applySEVolumes()
    }
    public func setSEDuck(_ g: Float) { seDuck = g; applySEVolumes() }
    public func setBGMGain(_ g: Float) { bgmGain = g; bgm?.volume = silenced ? 0 : g }
    public func setVoiceGain(_ g: Float) { voiceGain = g; voice?.volume = silenced ? 0 : g }
}

/// `AVAudioPlayer(data:)` di macOS gagal menyiapkan (`prepareToPlay` = false, `play()` = false) berkas OGG Vorbis PENDEK — semua suara karakter, suara sistem dan SE — padahal BGM panjang berhasil
/// (laporan "suara voice actor belum masuk", "suara awal tidak ada"; `AVAudioFile` membacanya normal). Jalan keluar: bila pemutar langsung gagal, dekode sendiri lewat AudioToolbox (`ExtAudioFile` dari memori,
/// tanpa menulis ke disk) menjadi WAV PCM 16-bit lalu putar lewat `AVAudioPlayer`.
public enum OggPlayback {
    public static func player(from d: Data) -> AVAudioPlayer? { quickPlayer(from: d) ?? decodedPlayer(from: d) }

    /// Jalur cepat: AVAudioPlayer langsung dari berkas (macOS untuk BGM; iOS tidak membaca OGG ⇒ nil).
    public static func quickPlayer(from d: Data) -> AVAudioPlayer? {
        if let p = try? AVAudioPlayer(data: d), p.prepareToPlay() { return p }
        return nil
    }

    /// Jalur dekode (AudioToolbox lalu `VorbisDecoder`) ke WAV dalam memori; lambat untuk berkas panjang (±1 dtk per lagu 3 menit di Release) ⇒ jangan di thread utama untuk BGM.
    public static func decodedPlayer(from d: Data) -> AVAudioPlayer? {
        guard let w = wav(fromOgg: d), let p = try? AVAudioPlayer(data: w), p.prepareToPlay() else { return nil }
        return p
    }

    final class MemSource { let data: Data; init(_ d: Data) { data = d } }

    /// OGG Vorbis (atau format lain yang dikenal AudioToolbox) → berkas WAV PCM 16-bit dalam memori; nil bila gagal.
    public static func wav(fromOgg ogg: Data) -> Data? { wavViaAudioToolbox(ogg) ?? wavViaVorbisDecoder(ogg) }

    /// Jalan cadangan murni Swift (`VorbisDecoder`); satu-satunya jalan di iOS, tempat AudioToolbox tidak membaca OGG.
    public static func wavViaVorbisDecoder(_ ogg: Data) -> Data? {
        guard let r = VorbisDecoder.decode(ogg) else { return nil }
        let pcm = r.samples.withUnsafeBytes { Data($0) }           // Int16 little-endian (arm64/x86_64)
        return riffWAV(pcm: pcm, channels: UInt32(r.channels), rate: UInt32(r.sampleRate))
    }

    static func riffWAV(pcm: Data, channels ch: UInt32, rate: UInt32) -> Data {
        func le32(_ v: UInt32) -> [UInt8] { [UInt8(v & 255), UInt8(v >> 8 & 255), UInt8(v >> 16 & 255), UInt8(v >> 24 & 255)] }
        func le16(_ v: UInt16) -> [UInt8] { [UInt8(v & 255), UInt8(v >> 8)] }
        var w = Data("RIFF".utf8); w.append(contentsOf: le32(UInt32(36 + pcm.count))); w.append(Data("WAVEfmt ".utf8)); w.append(contentsOf: le32(16))
        w.append(contentsOf: le16(1)); w.append(contentsOf: le16(UInt16(ch))); w.append(contentsOf: le32(rate)); w.append(contentsOf: le32(rate * 2 * ch))
        w.append(contentsOf: le16(UInt16(2 * ch))); w.append(contentsOf: le16(16)); w.append(Data("data".utf8)); w.append(contentsOf: le32(UInt32(pcm.count))); w.append(pcm)
        return w
    }

    /// OGG lewat AudioToolbox (macOS saja yang mengenal Vorbis).
    public static func wavViaAudioToolbox(_ ogg: Data) -> Data? {
        let src = MemSource(ogg)
        var fid: AudioFileID?
        let st = AudioFileOpenWithCallbacks(Unmanaged.passUnretained(src).toOpaque(),
            { c, pos, n, buf, actual in
                let s = Unmanaged<MemSource>.fromOpaque(c).takeUnretainedValue()
                let start = Int(pos)
                guard start < s.data.count else { actual.pointee = 0; return 0 }
                let cnt = min(Int(n), s.data.count - start)
                s.data.withUnsafeBytes { raw in buf.copyMemory(from: raw.baseAddress!.advanced(by: start), byteCount: cnt) }
                actual.pointee = UInt32(cnt); return 0
            },
            nil, { c in Int64(Unmanaged<MemSource>.fromOpaque(c).takeUnretainedValue().data.count) }, nil, 0, &fid)
        guard st == 0, let file = fid else { return nil }
        defer { AudioFileClose(file) }
        var ext: ExtAudioFileRef?
        guard ExtAudioFileWrapAudioFileID(file, false, &ext) == 0, let x = ext else { return nil }
        defer { ExtAudioFileDispose(x) }
        var fmt = AudioStreamBasicDescription(); var sz = UInt32(MemoryLayout.size(ofValue: fmt))
        guard ExtAudioFileGetProperty(x, kExtAudioFileProperty_FileDataFormat, &sz, &fmt) == 0, fmt.mChannelsPerFrame > 0, fmt.mSampleRate > 0 else { return nil }
        let ch = fmt.mChannelsPerFrame, rate = fmt.mSampleRate
        var cf = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                             mBytesPerPacket: 2 * ch, mFramesPerPacket: 1, mBytesPerFrame: 2 * ch, mChannelsPerFrame: ch, mBitsPerChannel: 16, mReserved: 0)
        guard ExtAudioFileSetProperty(x, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout.size(ofValue: cf)), &cf) == 0 else { return nil }
        var pcm = Data()
        let chunk = 8192
        var buffer = [UInt8](repeating: 0, count: chunk * Int(2 * ch))
        while true {
            var frames = UInt32(chunk)
            let r = buffer.withUnsafeMutableBytes { raw -> OSStatus in
                var abl = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: ch, mDataByteSize: UInt32(raw.count), mData: raw.baseAddress))
                return ExtAudioFileRead(x, &frames, &abl)
            }
            if r != 0 || frames == 0 { break }
            pcm.append(buffer, count: Int(frames) * Int(2 * ch))
        }
        guard !pcm.isEmpty else { return nil }
        return riffWAV(pcm: pcm, channels: ch, rate: UInt32(rate))
    }
}

/// Rumus volume exe (docs/script-format.md §24). Semua bilangan bulat seperti di kode; hasil akhir = penguatan amplitudo 0…1.
/// `FUN_0041acb0`: sentibel = 2000·log10(A), `A = (m × v) / 65536`; `m = (cfgUtama << 8) / 32` (`FUN_004379b0`); `A ≤ 0` → bisu (−10000); DirectSound membatasi ≤ 0 dB → penguatan = min(1, A) [V].
public enum AudioMix {
    public static func masterTerm(_ cfg: Int) -> Int { (cfg << 8) / 32 }

    public static func gain(masterConfig: Int, v: Int) -> Double {
        let p = masterTerm(masterConfig) * v
        return p <= 0 ? 0 : min(1, Double(p) / 65536)
    }

    /// BGM (`FUN_0041ce60`): `v = ((((vol% << 8)/100) × cfgBGM / 32) × fade256 >> 8) × trackVol / 100`; `trackVol` = kolom 3 `bgm.dat` (30 di 58/58 baris).
    public static func bgmTerm(volumePercent: Int, cfg: Int, fade256: Int, track: Int) -> Int {
        let t1 = ((volumePercent << 8) / 100) * cfg
        let t2 = (t1 / 32) * fade256
        return ((t2 >> 8) * track) / 100
    }

    /// SE (`FUN_00420690`): `v = (((vol% << 8)/100 × cfgSE / 32) × fade256) >> 8`.
    public static func seTerm(volumePercent: Int, cfg: Int, fade256: Int = 256) -> Int {
        let t1 = ((volumePercent << 8) / 100) * cfg
        return ((t1 / 32) * fade256) >> 8
    }

    /// Suara karakter (`FUN_00425130`): `v = ((vol% << 8)/100 × cfgSuara) >> 5`.
    public static func voiceTerm(volumePercent: Int = 100, cfg: Int) -> Int { (((volumePercent << 8) / 100) * cfg) >> 5 }
}
