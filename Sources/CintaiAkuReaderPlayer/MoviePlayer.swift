import Foundation
import CoreGraphics
import AVFoundation
import CoreImage
import QuartzCore

/// Pemutar video untuk fungsi `0xe` (`.mpg` di `Movie/`: MPEG-1 system stream 800×600, 30 fps, audio MPEG; hanya header yang diperiksa, `MovieProbe`). Inti hanya bicara lewat protokol ini
/// supaya tidak bergantung platform; implementasi AVFoundation di bawah (macOS 26 memutar berkas ini secara native: `isPlayable`, trek video + suara, bingkai 800×600 terbaca).
public protocol MoviePlayer: AnyObject {
    /// Mulai memutar `url` dengan penguatan 0…1 (rumus exe: `MoviePlayer.gain`).
    func play(url: URL, gain: Float)
    func setGain(_ g: Float)
    func stop()
    var isFinished: Bool { get }
    /// Bingkai terbaru (nil sebelum bingkai pertama).
    var currentFrame: CGImage? { get }
}

public enum MovieMix {
    /// Volume video di `CMovie` ctor (`FUN_0041f590`): `v = ((BGM × a1) / 32 × master) / 32`, diteruskan ke DirectShow sebagai `v × 256 / 100` (256 = penuh); `a1` = argumen kedua `0xe` (100) [V kode, K skala].
    /// Pada bawaan (16, 16, 100) → 25/100 = 0,25.
    public static func gain(bgmVolume: Int, masterVolume: Int, a1: Int) -> Float {
        let v = ((bgmVolume * a1) / 32 * masterVolume) / 32
        return Float(min(100, max(0, v))) / 100
    }
}

/// Mencatat permintaan (tes).
public final class RecordingMovie: MoviePlayer {
    public private(set) var plays: [(url: URL, gain: Float)] = []
    public private(set) var stops = 0
    public var finished = false
    public var frame: CGImage?
    public init() {}
    public func play(url: URL, gain: Float) { plays.append((url, gain)); finished = false }
    public func setGain(_ g: Float) {}
    public func stop() { stops += 1; finished = true }
    public var isFinished: Bool { finished }
    public var currentFrame: CGImage? { frame }
}

/// AVFoundation: `AVPlayer` + `AVPlayerItemVideoOutput` → `CGImage` (dikomposit di kanvas 800×600 oleh model).
public final class AVMoviePlayer: MoviePlayer {
    private var player: AVPlayer?
    private var item: AVPlayerItem?
    private var output: AVPlayerItemVideoOutput?
    private var last: CGImage?
    private var ended = true
    private var observers: [NSObjectProtocol] = []
    private let ci = CIContext()

    public init() {}
    deinit { stop() }

    public func play(url: URL, gain: Float) {
        stop()
        let it = AVPlayerItem(url: url)
        let out = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        it.add(out)
        let p = AVPlayer(playerItem: it)
        p.volume = gain
        let nc = NotificationCenter.default
        observers = [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification].map { name in
            nc.addObserver(forName: name, object: it, queue: .main) { [weak self] _ in self?.ended = true }
        }
        item = it; output = out; player = p; last = nil; ended = false
        p.play()
    }

    public func setGain(_ g: Float) { player?.volume = g }

    public func stop() {
        player?.pause()
        observers.forEach(NotificationCenter.default.removeObserver); observers = []
        player = nil; item = nil; output = nil; ended = true
    }

    public var isFinished: Bool {
        if ended { return true }
        if item?.status == .failed { return true }                     // berkas tak bisa diputar → lewati
        return false
    }

    public var currentFrame: CGImage? {
        guard let out = output else { return last }
        let t = out.itemTime(forHostTime: CACurrentMediaTime())
        if out.hasNewPixelBuffer(forItemTime: t), let pb = out.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil) {
            last = ci.createCGImage(CIImage(cvPixelBuffer: pb), from: CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb)))
        }
        return last
    }
}
