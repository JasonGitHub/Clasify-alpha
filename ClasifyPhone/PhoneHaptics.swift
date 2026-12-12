import ClasifyCore
import ClasifySkins
import UIKit

/// The wheel's click and its haptic tick on the iPhone, as `Haptics` on the Mac. The store calls
/// `step()` after each wheel step that moved something, so a step past the end is silent. The
/// Clicker setting turns both on and off.
@MainActor
final class PhoneHaptics {
    /// At most one tick in this time, so a fast spin does not flood the Taptic Engine.
    private static let minGap = Duration.milliseconds(15)

    private weak var store: Store?
    private var lastTick: ContinuousClock.Instant?
    // Jason 15:42 JST 12-12: the press is medium (it was light). The wheel's tick is the
    // light selection tick again (Jason 16:14 JST 12-12: the stronger tick was too much).
    private let generator = UISelectionFeedbackGenerator()
    private let pressGenerator = UIImpactFeedbackGenerator(style: .medium)

    init(store: Store) {
        self.store = store
        generator.prepare()
        pressGenerator.prepare()
    }

    /// The tap of the center button and of the ring's four presses (Jason 14:41 and 15:16 JST
    /// 12-12). No sound; the Clicker setting turns it off too.
    func press() {
        guard store?.state.clicker == true else { return }
        pressGenerator.impactOccurred()
        pressGenerator.prepare()
    }

    func step() {
        guard store?.state.clicker == true else { return }
        Clicker.shared.click()
        let now = ContinuousClock.now
        if let lastTick, now - lastTick < Self.minGap { return }
        lastTick = now
        generator.selectionChanged()
        generator.prepare()  // keeps the Taptic Engine ready for the next step
    }
}
