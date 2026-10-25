import SwiftUI
import CoreGraphics

/// Penangkap masukan penunjuk untuk kanvas 800×600: gerak, klik kiri/kanan/tengah, roda, Escape. Inti (`PlayerModel`) tidak memakai API platform;
/// hanya lapisan tipis ini yang berbeda per platform (iPad kelak: sentuhan → `pointerDown(.left)`).
struct PointerCatcher: View {
    var onMove: (CGPoint?) -> Void
    var onDown: (CGPoint, PointerButton) -> Void
    var onUp: () -> Void
    var onScroll: (Double) -> Void
    var onKeyDown: (Int, Bool) -> Bool
    var onKeyUp: (Int) -> Void
    var onModifiers: (Bool, Bool) -> Void
    /// Kursor game (nil = kursor sistem); lapisan iPad mengabaikannya.
    var cursor: CGImage?
    /// iPad: sentuhan jari tunggal yang dipakai sebelum jadi klik (mis. memunculkan bar kontrol); true = dipakai, tanpa klik.
    var onTouch: (CGPoint) -> Bool = { _ in false }

    var body: some View {
        #if canImport(AppKit)
        CatcherRepresentable(onMove: onMove, onDown: onDown, onUp: onUp, onScroll: onScroll, onKeyDown: onKeyDown, onKeyUp: onKeyUp, onModifiers: onModifiers, cursor: cursor)
        #elseif canImport(UIKit)
        TouchRepresentable(onMove: onMove, onDown: onDown, onUp: onUp, onScroll: onScroll, onKeyDown: onKeyDown, onKeyUp: onKeyUp, onModifiers: onModifiers, onTouch: onTouch)
        #else
        Color.clear.contentShape(Rectangle()).onTapGesture { }
        #endif
    }
}

#if canImport(AppKit)
import AppKit

private struct CatcherRepresentable: NSViewRepresentable {
    var onMove: (CGPoint?) -> Void
    var onDown: (CGPoint, PointerButton) -> Void
    var onUp: () -> Void
    var onScroll: (Double) -> Void
    var onKeyDown: (Int, Bool) -> Bool
    var onKeyUp: (Int) -> Void
    var onModifiers: (Bool, Bool) -> Void
    var cursor: CGImage?

    func makeNSView(context: Context) -> CatcherView {
        let v = CatcherView(); v.apply(self); return v
    }
    func updateNSView(_ v: CatcherView, context: Context) { v.apply(self) }

    final class CatcherView: NSView {
        var onMove: (CGPoint?) -> Void = { _ in }
        var onDown: (CGPoint, PointerButton) -> Void = { _, _ in }
        var onUp: () -> Void = {}
        var onScroll: (Double) -> Void = { _ in }
        var onKeyDown: (Int, Bool) -> Bool = { _, _ in false }
        var onKeyUp: (Int) -> Void = { _ in }
        var onModifiers: (Bool, Bool) -> Void = { _, _ in }
        private var area: NSTrackingArea?
        private var cursor: NSCursor?
        private var cursorSource: CGImage?

        func apply(_ r: CatcherRepresentable) { onMove = r.onMove; onDown = r.onDown; onUp = r.onUp; onScroll = r.onScroll; onKeyDown = r.onKeyDown; onKeyUp = r.onKeyUp; onModifiers = r.onModifiers
            if r.cursor !== cursorSource {
                cursorSource = r.cursor
                cursor = r.cursor.map { NSCursor(image: NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)), hotSpot: NSPoint(x: 1, y: 1)) }
                window?.invalidateCursorRects(for: self)
            }
        }
        override func resetCursorRects() { if let c = cursor { addCursorRect(bounds, cursor: c) } }
        override var acceptsFirstResponder: Bool { true }
        override var isFlipped: Bool { true }
        override func viewDidMoveToWindow() { window?.makeFirstResponder(self) }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let a = area { removeTrackingArea(a) }
            let a = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
            addTrackingArea(a); area = a
        }
        /// Koordinat kanvas 800×600: tampilan ini diisi `aspectRatio(.fit)` sehingga skala = lebar/800.
        private func canvas(_ e: NSEvent) -> CGPoint {
            let p = convert(e.locationInWindow, from: nil)
            let k = bounds.width / 800
            return CGPoint(x: p.x / k, y: p.y / k)
        }
        override func mouseMoved(with e: NSEvent) { onMove(canvas(e)) }
        override func mouseDragged(with e: NSEvent) { onMove(canvas(e)) }
        override func mouseUp(with e: NSEvent) { onUp() }
        override func mouseExited(with e: NSEvent) { onMove(nil) }
        override func mouseDown(with e: NSEvent) { window?.makeFirstResponder(self); onDown(canvas(e), .left) }
        override func rightMouseDown(with e: NSEvent) { onDown(canvas(e), .right) }
        override func otherMouseDown(with e: NSEvent) { onDown(canvas(e), .middle) }
        override func scrollWheel(with e: NSEvent) {
            let dy = e.scrollingDeltaY
            if abs(dy) > 0.5 { onScroll(dy < 0 ? 1 : -1) }       // gulir ke bawah = turun (slot berikut)
        }
        override func keyDown(with e: NSEvent) { if !onKeyDown(Int(e.keyCode), e.isARepeat) { super.keyDown(with: e) } }
        override func keyUp(with e: NSEvent) { onKeyUp(Int(e.keyCode)) }
        override func flagsChanged(with e: NSEvent) { onModifiers(e.modifierFlags.contains(.control), e.modifierFlags.contains(.shift)) }
    }
}
#endif

#if canImport(UIKit) && !canImport(AppKit)
import UIKit

/// Lapisan iPad: sentuhan 1 jari = klik kiri (tahan/geser = tarik, mis. slider); ketukan 2 jari = klik kanan, 3 jari = klik tengah; geser 2 jari = gulir;
/// mouse/trackpad: gerak, tombol kiri/kanan/tengah, gulir; keyboard fisik (kode HID → kode macOS lewat `HIDKeyMap`).
private struct TouchRepresentable: UIViewRepresentable {
    var onMove: (CGPoint?) -> Void
    var onDown: (CGPoint, PointerButton) -> Void
    var onUp: () -> Void
    var onScroll: (Double) -> Void
    var onKeyDown: (Int, Bool) -> Bool
    var onKeyUp: (Int) -> Void
    var onModifiers: (Bool, Bool) -> Void
    var onTouch: (CGPoint) -> Bool

    func makeUIView(context: Context) -> TouchView { let v = TouchView(); v.apply(self); return v }
    func updateUIView(_ v: TouchView, context: Context) { v.apply(self) }

    final class TouchView: UIView {
        var cb: TouchRepresentable?
        func apply(_ r: TouchRepresentable) { cb = r }

        /// Jeda sebelum klik kiri sentuhan dikirim: jari kedua yang datang dalam jeda ini membatalkannya (ketukan 2/3 jari tidak boleh ikut mengklik kiri).
        private static let holdDelay: TimeInterval = 0.07
        private var fingers: [UITouch] = []
        private var fingerPeak = 0
        private var pending: DispatchWorkItem?
        private var leftDown = false
        private var consumed = false
        private var scroll = TouchScroll()
        private var lastMid: CGFloat?
        private var control = false, shift = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true; backgroundColor = .clear
            let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:))); addGestureRecognizer(hover)
            let pan = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
            pan.allowedTouchTypes = []; pan.allowedScrollTypesMask = .all; addGestureRecognizer(pan)
        }
        required init?(coder: NSCoder) { fatalError() }

        override var canBecomeFirstResponder: Bool { true }
        override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { becomeFirstResponder() } }

        /// Koordinat kanvas 800×600 (tampilan ini diisi `aspectRatio(.fit)` ⇒ skala = lebar/800).
        private func canvas(_ t: UITouch) -> CGPoint { canvas(t.location(in: self)) }
        private func canvas(_ p: CGPoint) -> CGPoint { let k = bounds.width / 800; return CGPoint(x: p.x / k, y: p.y / k) }

        // MARK: sentuhan dan penunjuk

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            becomeFirstResponder()
            for t in touches {
                if t.type == .indirectPointer {                     // mouse/trackpad
                    let p = canvas(t); cb?.onMove(p); cb?.onDown(p, PointerButton.fromButtonMask(Int(event?.buttonMask.rawValue ?? 1)))
                    continue
                }
                fingers.append(t)
            }
            guard !fingers.isEmpty else { return }
            fingerPeak = max(fingerPeak, fingers.count)
            if fingers.count == 1, let t = fingers.first {
                let p = canvas(t)
                if cb?.onTouch(p) == true { consumed = true; return }
                let w = DispatchWorkItem { [weak self] in self?.pending = nil; self?.sendLeftDown(p) }
                pending = w; DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdDelay, execute: w)
            } else if !leftDown { pending?.cancel(); pending = nil }
            if fingers.count == 2 { scroll = TouchScroll(); lastMid = nil }
        }

        private func sendLeftDown(_ p: CGPoint) { leftDown = true; cb?.onMove(p); cb?.onDown(p, .left) }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches where t.type == .indirectPointer { cb?.onMove(canvas(t)) }
            if leftDown, let t = fingers.first, touches.contains(t) { cb?.onMove(canvas(t)); return }
            if fingers.count == 2, !leftDown {
                let mid = (fingers[0].location(in: self).y + fingers[1].location(in: self).y) / 2
                if let last = lastMid { for d in scroll.add(dy: Double(mid - last)) { cb?.onScroll(d) } }
                lastMid = mid
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, cancelled: false) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, cancelled: true) }

        private func finish(_ touches: Set<UITouch>, cancelled: Bool) {
            for t in touches where t.type == .indirectPointer { cb?.onUp() }
            let ended = fingers.filter { touches.contains($0) }
            guard !ended.isEmpty else { return }
            let lastPoint = canvas(ended[0])
            fingers.removeAll { touches.contains($0) }
            guard fingers.isEmpty else { return }
            pending?.cancel(); pending = nil
            if consumed { consumed = false }
            else if leftDown { cb?.onUp() }
            else if !cancelled, !scroll.didScroll {                  // ketukan: 1 jari (lebih cepat dari jeda) = kiri, 2 jari = kanan, 3 jari = tengah
                cb?.onMove(lastPoint); cb?.onDown(lastPoint, .forFingerCount(fingerPeak)); cb?.onUp()
            }
            // jari diangkat: pointer dilepas (sorotan hover hilang), kecuali di pita dasar supaya bar kontrol yang baru muncul tetap terbuka untuk ketukan berikutnya
            if !PlayerModel.touchKeepsPointer(lastPoint) { cb?.onMove(nil) }
            leftDown = false; fingerPeak = 0; scroll = TouchScroll(); lastMid = nil
        }

        @objc private func hovered(_ g: UIHoverGestureRecognizer) {
            switch g.state {
            case .began, .changed: cb?.onMove(canvas(g.location(in: self)))
            default: cb?.onMove(nil)
            }
        }

        @objc private func scrolled(_ g: UIPanGestureRecognizer) {
            guard g.state == .changed else { return }
            let dy = g.translation(in: self).y; g.setTranslation(.zero, in: self)
            if abs(dy) > 0.5 { cb?.onScroll(dy < 0 ? 1 : -1) }
        }

        // MARK: keyboard fisik

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            var rest = presses
            for p in presses {
                guard let k = p.key else { continue }
                let u = k.keyCode.rawValue
                if HIDKeyMap.controlUsages.contains(u) || HIDKeyMap.shiftUsages.contains(u) { updateModifiers(u, down: true); rest.remove(p); continue }
                if let code = HIDKeyMap.macKeyCode(forHIDUsage: u), cb?.onKeyDown(code, false) == true { rest.remove(p) }
            }
            if !rest.isEmpty { super.pressesBegan(rest, with: event) }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) { releasePresses(presses, with: event, super: true) }
        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { releasePresses(presses, with: event, super: true) }

        private func releasePresses(_ presses: Set<UIPress>, with event: UIPressesEvent?, super callSuper: Bool) {
            var rest = presses
            for p in presses {
                guard let k = p.key else { continue }
                let u = k.keyCode.rawValue
                if HIDKeyMap.controlUsages.contains(u) || HIDKeyMap.shiftUsages.contains(u) { updateModifiers(u, down: false); rest.remove(p); continue }
                if let code = HIDKeyMap.macKeyCode(forHIDUsage: u) { cb?.onKeyUp(code); rest.remove(p) }
            }
            if callSuper, !rest.isEmpty { super.pressesEnded(rest, with: event) }
        }

        private func updateModifiers(_ usage: Int, down: Bool) {
            if HIDKeyMap.controlUsages.contains(usage) { control = down } else { shift = down }
            cb?.onModifiers(control, shift)
        }
    }
}
#endif
