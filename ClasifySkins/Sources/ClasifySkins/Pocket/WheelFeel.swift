import SwiftUI

/// CLA-249: the iPhone wheel's two press taps. `down` is the firm tap when a finger touches the
/// wheel, center included; `lift` is the lighter tap when it lifts, only if the touch stayed a
/// press. The phone app gives these; the Mac has none (nil), so its wheel is silent here.
public struct WheelFeel: Sendable {
    public var down: @MainActor @Sendable () -> Void
    public var lift: @MainActor @Sendable () -> Void

    public init(down: @escaping @MainActor @Sendable () -> Void, lift: @escaping @MainActor @Sendable () -> Void) {
        self.down = down
        self.lift = lift
    }
}

private struct WheelFeelKey: EnvironmentKey {
    static let defaultValue: WheelFeel? = nil
}

extension EnvironmentValues {
    /// CLA-249: the wheel's press taps, or nil for none.
    public var wheelFeel: WheelFeel? {
        get { self[WheelFeelKey.self] }
        set { self[WheelFeelKey.self] = newValue }
    }
}
