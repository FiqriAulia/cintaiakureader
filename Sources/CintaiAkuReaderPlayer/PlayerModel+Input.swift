import Foundation
import CoreGraphics

/// Masukan keyboard dan tombol tambahan (fase 11 butir B): A/B/C, pintasan F1…F7, klik kanan/tengah, ctrl/shift menurut `InputMap`.
extension PlayerModel {
    func beginPanic() {
        guard !panicActive else { return }
        panicWasMuted = muted; muted = true; panicActive = true; autoMode = false; skipMode = false; refresh()
    }
    func endPanic() {
        guard panicActive else { return }
        panicActive = false; muted = panicWasMuted; refresh()
    }

    /// Klik kanan/tengah selama permainan (tanpa layar sistem yang menanganinya): jalankan fungsi yang dipilih di Config.
    func mouseAction(_ button: PointerButton) -> Bool {
        guard !screenOpen, button != .left else { return false }
        let group = button == .right ? InputMap.rightClickGroup : InputMap.middleClickGroup
        press(InputMap.action(settings, group: group), source: .mouse(button)); return true
    }

    /// Satu penekanan (`FUN_004270f0`: pada tepi tekan semua fungsi berlaku, selama ditahan hanya fungsi skip [bit 4/8]): tutup jendela / alihkan auto = sekali per tekan;
    /// skip read / skip all = menyala selama sumbernya ditahan dan padam saat dilepas [V kode; cara "tutup jendela" menampilkan lagi = D].
    func press(_ a: InputAction, source: InputSource) {
        if messageHidden { messageHidden = false; refresh(); return }
        switch a {
        case .closeWindow: messageHidden = true
        case .autoMode: autoMode.toggle()
        case .skipRead, .skipAll:
            engine.skipUnread = a == .skipAll; skipMode = true; heldSkip.insert(source); engine.skipHeld = true
        }
        refresh()
    }

    func release(source: InputSource) {
        guard heldSkip.remove(source) != nil, heldSkip.isEmpty else { return }
        engine.skipHeld = false; skipMode = false; refresh()
    }

    /// Tombol keyboard ditekan. `true` bila dipakai (supaya lapisan platform tidak meneruskannya).
    public func keyDown(_ code: Int, isRepeat: Bool = false) -> Bool {
        if panicActive { if !isRepeat { endPanic() }; return true }
        engine.cancelReadSkip()
        if var c = config, let id = c.capturingKey {
            if InputMap.isPadField(id) != InputMap.isPadCode(code) { if code == 53 { c.capturingKey = nil; config = c; refresh() }; return true }       // kolom gamepad hanya menerima tombol gamepad, kolom keyboard hanya keyboard
            if code != 53 { var st = settings; InputMap.assign(&st, id: id, code: code); settings = st }
            c.capturingKey = nil; config = c; refresh(); return true
        }
        if code == 53 { escape(); return true }
        guard let role = InputMap.role(settings, code: code) else { return false }
        if isRepeat { return true }
        switch role {
        case .panic: beginPanic()
        case .fullscreen: var st = settings; st.options["68"] = wantsFullscreen ? 70 : 69; settings = st      // F4: bolak-balik layar penuh ↔ jendela; Config ikut berubah
        case .highSpeed: press(.skipAll, source: .key(code))
        case .screenshot: takeScreenshot()
        case .saveMenu: if !screenOpen, engine.uiEnabled { openMenu(.save) }
        case .loadMenu: if !screenOpen, engine.uiEnabled { openMenu(.load) }
        case .configMenu: if !screenOpen, engine.uiEnabled { openConfig() }
        case .a: if case .waitingMovie = engine.status { escape() } else if !screenOpen { click() }
        case .b: if screenOpen { escape() } else { press(InputMap.action(settings, group: InputMap.bButtonGroup), source: .key(code)) }
        case .c: if !screenOpen { press(InputMap.action(settings, group: InputMap.cButtonGroup), source: .key(code)) }
        }
        return true
    }

    public func keyUp(_ code: Int) { release(source: .key(code)) }

    /// Ctrl/shift: tepi tekan menjalankan fungsinya (skip = selama ditahan, lainnya sekali), tepi lepas mengakhiri skip.
    public func modifiersChanged(control: Bool, shift: Bool) {
        for (held, group, was, src) in [(control, InputMap.controlGroup, modifierHeld.control, InputSource.control), (shift, InputMap.shiftGroup, modifierHeld.shift, InputSource.shift)] where held != was {
            if held { if !screenOpen { press(InputMap.action(settings, group: group), source: src) } } else { release(source: src) }
        }
        modifierHeld = (control, shift)
    }

    /// Simpan bingkai adegan saat ini ke `<data>/screenshots/` (PNG 800×600).
    @discardableResult
    public func takeScreenshot() -> URL? {
        guard let f = frame, let png = SaveStore.png(f) else { return nil }
        let dir = dataDirectory.appendingPathComponent("screenshots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fmt = DateFormatter(); fmt.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let url = dir.appendingPathComponent("majikoi-\(fmt.string(from: Date())).png")
        do { try png.write(to: url) } catch { return nil }
        showInfo("Screenshot saved"); lastScreenshot = url
        return url
    }
}

extension PlayerModel {
    /// Kursor game menurut opsi Config 71/72/73 ("Use mouse cursor type 1 / type 2 / the system's mouse cursor"; bawaan jenis 1 = DUGAAN): nil = kursor sistem.
    public var cursorImage: CGImage? {
        let type: Int
        switch settings.options["71"] ?? ConfigStore.radioDefaults[71] ?? 71 {
        case 71: type = 1
        case 72: type = 2
        default: return nil
        }
        // objek yang SAMA tiap kali: lapisan tampilan membandingkan identitas gambar; gambar baru tiap `refresh()` (60×/dtk saat AUTO/animasi) membuat kursor dan area pelacak
        // di-reset terus sehingga gerak tetikus tidak terbaca (bar kontrol tak muncul saat AUTO) [laporan pemakai]
        if let c = cursorCache[type] { return c }
        let c = GameUI.cursor(type: type, assets: engine.assets)
        cursorCache[type] = c
        return c
    }

    /// Mode layar menurut opsi Config 68/69/70 (layar penuh / layar penuh rasio tetap / jendela; bawaan jendela).
    var wantsFullscreen: Bool { (settings.options["68"] ?? ConfigStore.radioDefaults[68] ?? 70) != 70 }
}
