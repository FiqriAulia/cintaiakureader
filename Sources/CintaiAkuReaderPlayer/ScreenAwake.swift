import Foundation
#if canImport(UIKit) && !canImport(AppKit)
import UIKit
#endif

/// Layar tidak boleh mati sendiri selama game berjalan (membaca dengan AUTO tanpa menyentuh layar). iPad: `UIApplication.isIdleTimerDisabled`;
/// platform lain: tidak melakukan apa-apa. `apply` bisa diganti (tes memasang perekam).
public enum ScreenAwake {
    public static var apply: (Bool) -> Void = { on in
        #if canImport(UIKit) && !canImport(AppKit)
        UIApplication.shared.isIdleTimerDisabled = on
        #endif
    }
    public private(set) static var isKeepingAwake = false

    public static func keepAwake(_ on: Bool) {
        guard on != isKeepingAwake else { return }
        isKeepingAwake = on
        apply(on)
    }
}
