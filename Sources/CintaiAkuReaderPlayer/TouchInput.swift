import Foundation
import CoreGraphics

/// Logika sentuhan/keyboard iPad yang platform-netral (tanpa UIKit) supaya bisa diuji di macOS; lapisan UIKit ada di `PointerInput.swift`.

public extension PointerButton {
    /// Ketukan n jari: 1 = kiri, 2 = kanan (tutup jendela/menu), 3 = tengah (antrean galeri).
    static func forFingerCount(_ n: Int) -> PointerButton { n >= 3 ? .middle : (n == 2 ? .right : .left) }
    /// `UIEvent.buttonMask` (mouse/trackpad iPad): bit 1 = utama, 2 = sekunder (kanan), 4 = tengah.
    static func fromButtonMask(_ mask: Int) -> PointerButton { mask & 2 != 0 ? .right : (mask & 4 != 0 ? .middle : .left) }
}

/// Menerjemahkan geseran dua jari menjadi langkah gulir (satu langkah tiap `step` poin); arah geser ke atas = gulir turun, seperti roda mouse.
public struct TouchScroll: Equatable {
    public var step: Double
    public private(set) var accumulated = 0.0
    public private(set) var didScroll = false
    public init(step: Double = 28) { self.step = step }
    /// `dy` = perubahan y jari (poin, ke bawah positif); mengembalikan langkah gulir (+1 turun, −1 naik) yang harus dikirim.
    public mutating func add(dy: Double) -> [Double] {
        accumulated += dy
        var out: [Double] = []
        while accumulated <= -step { accumulated += step; out.append(1) }
        while accumulated >= step { accumulated -= step; out.append(-1) }
        if !out.isEmpty { didScroll = true }
        return out
    }
}

/// Kode HID keyboard USB (UIKeyboardHIDUsage) → kode tombol virtual macOS yang dipakai `InputMap`.
public enum HIDKeyMap {
    public static let controlUsages: Set<Int> = [0xE0, 0xE4], shiftUsages: Set<Int> = [0xE1, 0xE5]

    static let letters: [Int] = [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6]     // a…z
    static let digits: [Int] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]                                                             // 1…9, 0
    static let functionKeys: [Int] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]                                       // F1…F12

    public static func macKeyCode(forHIDUsage u: Int) -> Int? {
        switch u {
        case 0x04...0x1D: return letters[u - 0x04]
        case 0x1E...0x27: return digits[u - 0x1E]
        case 0x28: return 36        // Return
        case 0x29: return 53        // Escape
        case 0x2A: return 51        // Delete (backspace)
        case 0x2B: return 48        // Tab
        case 0x2C: return 49        // Space
        case 0x3A...0x45: return functionKeys[u - 0x3A]
        case 0x4F: return 124; case 0x50: return 123; case 0x51: return 125; case 0x52: return 126      // → ← ↓ ↑
        default: return nil
        }
    }
}

/// Area hitam kiri/kanan di luar kanvas 4:3 (iPad landscape) yang dipakai sebagai zona ketuk bar kontrol (kiri) dan bar quicksave (kanan).
public enum EdgeZoneLayout {
    /// Lebar satu sisi hitam bila kanvas 4:3 dimuat aspect-fit di `width × height`.
    public static func sideMargin(width: Double, height: Double) -> Double { max(0, (width - min(width, height * 4 / 3)) / 2) }
    /// Terlalu sempit (< 12 pt) = tidak bisa diketuk dengan jari, jadi zona tidak dipasang (strip tepi di dalam kanvas jadi cadangannya).
    public static func isUsable(margin: Double) -> Bool { margin >= 12 }
}
