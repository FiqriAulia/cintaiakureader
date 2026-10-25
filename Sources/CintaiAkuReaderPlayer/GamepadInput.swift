import Foundation
import GameController

/// Pengendali permainan (gamepad MFi/Xbox/PlayStation, macOS dan iPad) → "kode tombol" ≥ `InputMap.padCodeBase` yang dipetakan kolom Config 165…167 (A/B/C Button "button");
/// jalurnya sama dengan keyboard (`PlayerModel.keyDown/keyUp`), jadi fungsi tiap tombol (klik, tutup jendela, auto, skip) ikut pengaturan Config [V: label button.dat; urutan tombol DUGAAN].
@MainActor public final class GamepadInput {
    /// Urutan = `InputMap.padNames`.
    static func buttons(of pad: GCExtendedGamepad) -> [GCControllerButtonInput] {
        [pad.buttonA, pad.buttonB, pad.buttonX, pad.buttonY, pad.leftShoulder, pad.rightShoulder, pad.leftTrigger, pad.rightTrigger]
    }
    private weak var model: PlayerModel?
    private var observers: [NSObjectProtocol] = []

    public init(model: PlayerModel) {
        self.model = model
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] n in
            guard let c = n.object as? GCController else { return }
            MainActor.assumeIsolated { self?.attach(c) }
        })
        for c in GCController.controllers() { attach(c) }
    }
    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    private func attach(_ c: GCController) {
        guard let pad = c.extendedGamepad else { return }
        for (i, b) in Self.buttons(of: pad).enumerated() {
            let code = InputMap.padCodeBase + i
            b.pressedChangedHandler = { [weak self] _, _, pressed in
                MainActor.assumeIsolated {
                    guard let m = self?.model else { return }
                    if pressed { _ = m.keyDown(code) } else { m.keyUp(code) }
                }
            }
        }
    }
}
