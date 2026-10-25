import Foundation

/// Fungsi yang bisa dipasang ke klik kanan/tengah, tombol B/C, ctrl, shift (`button.dat` 176–199: enam kelompok × empat pilihan, urutan label
/// "close the window / trigger auto mode / skip already read text / skip all text" [V string]).
public enum InputAction: Int, Equatable, CaseIterable { case closeWindow, autoMode, skipRead, skipAll }

/// Peran sebuah tombol keyboard (kolom KEY CONFIG: A/B/C = `button.dat` 161–163, pintasan 169–175 [V label]).
public enum KeyRole: Equatable {
    case a, b, c
    case panic, highSpeed, screenshot, fullscreen, saveMenu, loadMenu, configMenu
}

/// Sumber penekanan yang bisa menahan skip.
public enum InputSource: Hashable { case mouse(PointerButton), key(Int), control, shift }

/// Perintah yang hanya bisa dikerjakan lapisan platform (jendela).
public enum PlatformCommand: Equatable { case screenMode(fullscreen: Bool) }

/// Pemetaan masukan (platform-netral): nilai disimpan di `PlayerSettings.options` menurut id `button.dat`.
/// Kode tombol = kode virtual macOS (`NSEvent.keyCode`); lapisan iPad kelak menerjemahkan ke kode yang sama.
public enum InputMap {
    /// id kolom tombol → peran; bawaan = Z, X, C, F1…F7 (tampilan asli, `16-config-tombol`/klip) [V].
    static let keyRoles: [(id: Int, role: KeyRole, code: Int)] = [
        (161, .a, 6), (162, .b, 7), (163, .c, 8),
        (169, .panic, 122), (170, .highSpeed, 120), (171, .screenshot, 99), (172, .fullscreen, 118), (173, .saveMenu, 96), (174, .loadMenu, 97), (175, .configMenu, 98),
    ]
    /// Kelompok radio fungsi: klik kanan 176, tengah 180, tombol B 184, tombol C 188, ctrl 192, shift 196; bawaan 176/181/184/189/194/199 (`ConfigStore.radioDefaults`).
    public static let rightClickGroup = 176, middleClickGroup = 180, bButtonGroup = 184, cButtonGroup = 188, controlGroup = 192, shiftGroup = 196

    /// Tombol gamepad dipakai sebagai "kode tombol" ≥ 1000 (urutan `GamepadInput.buttonCodes`): kolom Config 165…167 (A/B/C Button "button" = joystick, bukan keyboard) menyimpan kode ini.
    public static let padCodeBase = 1000
    public static func isPadCode(_ code: Int) -> Bool { code >= padCodeBase }
    /// Kolom Config yang menunggu tombol gamepad (165…167); lainnya menunggu keyboard.
    public static func isPadField(_ id: Int) -> Bool { (165...167).contains(id) }
    static let padNames = ["Pad A", "Pad B", "Pad X", "Pad Y", "Pad L1", "Pad R1", "Pad L2", "Pad R2"]

    /// Kolom tombol gamepad (A/B/C Button "button"): bawaan Pad A/B/X.
    static let padRoles: [(id: Int, role: KeyRole, code: Int)] = [(165, .a, padCodeBase), (166, .b, padCodeBase + 1), (167, .c, padCodeBase + 2)]

    public static func keyCode(_ s: PlayerSettings, id: Int) -> Int {
        s.options[String(id)] ?? (keyRoles + padRoles).first { $0.id == id }?.code ?? -1
    }
    public static func isRebindable(_ id: Int) -> Bool { (keyRoles + padRoles).contains { $0.id == id } }
    public static func role(_ s: PlayerSettings, code: Int) -> KeyRole? { (keyRoles + padRoles).first { keyCode(s, id: $0.id) == code }?.role }

    public static func action(_ s: PlayerSettings, group: Int) -> InputAction {
        let sel = s.options[String(group)] ?? ConfigStore.radioDefaults[group] ?? group
        return InputAction(rawValue: min(3, max(0, sel - group))) ?? .closeWindow
    }

    /// Tetapkan tombol; bila peran lain sudah memakai kode itu, kedua peran bertukar kode (tidak ada dua peran pada satu tombol).
    public static func assign(_ s: inout PlayerSettings, id: Int, code: Int) {
        let old = keyCode(s, id: id)
        for r in keyRoles where r.id != id && keyCode(s, id: r.id) == code { s.options[String(r.id)] = old }
        s.options[String(id)] = code
    }

    /// Nama tombol untuk kolom Config.
    public static func name(code: Int) -> String {
        if isPadCode(code) { return padNames.indices.contains(code - padCodeBase) ? padNames[code - padCodeBase] : "Pad \(code - padCodeBase)" }
        switch code {
        case -1: return "—"
        case 36: return "Return"; case 48: return "Tab"; case 49: return "Space"; case 51: return "Delete"; case 53: return "Esc"
        case 123: return "←"; case 124: return "→"; case 125: return "↓"; case 126: return "↑"
        default: break
        }
        if let f = fKeys.firstIndex(of: code) { return "F\(f + 1)" }
        return letters[code] ?? "Key \(code)"
    }
    static let fKeys = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    static let letters: [Int: String] = [
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H", 34: "I", 38: "J", 40: "K", 37: "L", 46: "M", 45: "N", 31: "O", 35: "P", 12: "Q", 15: "R", 1: "S", 17: "T",
        32: "U", 9: "V", 13: "W", 7: "X", 16: "Y", 6: "Z", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
    ]
}
