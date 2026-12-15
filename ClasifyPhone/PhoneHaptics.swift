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
    /// CLA-249: when the wheel's lift tap came. The press it ends reaches `press()` at once,
    /// which then does not tap again.
    private var liftedAt: ContinuousClock.Instant?
    // Jason 15:42 JST 12-12: the press is medium (it was light). The wheel's tick is the
    // light selection tick again (Jason 16:14 JST 12-12: the stronger tick was too much).
    private let generator = UISelectionFeedbackGenerator()
    private let pressGenerator = UIImpactFeedbackGenerator(style: .medium)
    /// CLA-311 (Jason 09:34 JST 12-15): the Now Playing icons' tap is light.
    private let iconGenerator = UIImpactFeedbackGenerator(style: .light)

    init(store: Store) {
        self.store = store
        generator.prepare()
        pressGenerator.prepare()
        iconGenerator.prepare()
    }

    /// CLA-311: the tap of Now Playing's shuffle and repeat icons, lighter than a press (Jason
    /// 09:34 JST 12-15). The Clicker setting turns it off too.
    func iconTap() {
        guard store?.state.clicker == true else { return }
        iconGenerator.impactOccurred()
        iconGenerator.prepare()
    }

    /// The tap of the center button and of the ring's four presses (Jason 14:41 and 15:16 JST
    /// 12-12). No sound; the Clicker setting turns it off too.
    func press() {
        if let liftedAt, ContinuousClock.now - liftedAt < Self.liftWindow {
            self.liftedAt = nil
            return  // CLA-249: the wheel tapped at its down and lift already
        }
        guard store?.state.clicker == true else { return }
        pressGenerator.impactOccurred()
        pressGenerator.prepare()
    }

    /// CLA-249 (Jason 14:00 JST 12-13): a finger touches the wheel, center included: the firm tap.
    func wheelDown() {
        guard store?.state.clicker == true else { return }
        pressGenerator.impactOccurred()
        pressGenerator.prepare()
    }

    /// CLA-249: the finger lifts and the touch stayed a press: a lighter tap, about half.
    func wheelLift() {
        liftedAt = ContinuousClock.now
        guard store?.state.clicker == true else { return }
        pressGenerator.impactOccurred(intensity: Self.liftIntensity)
        pressGenerator.prepare()
    }

    static let liftIntensity: CGFloat = 0.5
    /// The press follows the lift in the same run of the main thread; this only keeps a lost
    /// one from silencing a later screen tap.
    private static let liftWindow = Duration.milliseconds(250)

    func step() {
        guard store?.state.clicker == true else { return }
        Clicker.shared.click()
        tick()
    }

    /// CLA-306: a cover that the finger or a coast brings to the middle: one click and the
    /// step's tap, as a wheel step (Jason 12:08 JST 12-15: the click per cover stays; only the
    /// click on every finger move went, `PocketSkin.fingerMoves`). The store sends at most one
    /// per `Store.flowTickGap`. The Clicker setting turns both off.
    func flowTick() {
        guard store?.state.clicker == true else { return }
        Clicker.shared.click()
        if tick() { store?.flowTapped() }  // CLA-336: counted in the play log's gesture line
    }

    /// The selection tap, at most once per `minGap`. True when it asked for one.
    @discardableResult private func tick() -> Bool {
        let now = ContinuousClock.now
        if let lastTick, now - lastTick < Self.minGap { return false }
        lastTick = now
        generator.selectionChanged()
        generator.prepare()  // keeps the Taptic Engine ready for the next step
        return true
    }
}
