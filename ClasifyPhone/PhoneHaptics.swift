import ClasifyCore
import ClasifySkins
import UIKit

/// The wheel's click and its haptic tick on the iPhone, as `Haptics` on the Mac. The store calls
/// `step()` after each wheel step that moved something, so a step past the end is silent.
/// Designer 3's haptics test build spec (Jason 👍 00:48 JST 12-19): the Clicker setting turns
/// the click sound on and off, and the Haptics setting (`HapticsLevel`) sets the taps. Light is
/// today's taps, call for call (`HapticFeel`); Off has none.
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
    /// The heavy and rigid styles of the Medium and Strong levels, made and prepared once the
    /// level needs them (`readyFirmer`), so their first tap is not late.
    private var heavyGenerator: UIImpactFeedbackGenerator?
    private var rigidGenerator: UIImpactFeedbackGenerator?
    /// Jason 👍 11:27 JST 12-19 (log only): one play log line per wheel touch and per app phase,
    /// to find why the taps fall behind and then stop in a long fast spin. Changes no tap.
    private var turnLog = HapticsTurnLog()
    private let startedAt = ProcessInfo.processInfo.systemUptime
    private static var now: Double { ProcessInfo.processInfo.systemUptime }
    private var appUp: Double { Self.now - startedAt }

    init(store: Store) {
        self.store = store
        generator.prepare()
        pressGenerator.prepare()
        iconGenerator.prepare()
        readyFirmer()
    }

    /// Medium and Strong: makes and prepares the heavy and rigid generators, once. `PhoneModel`
    /// calls it after each input it sends, so a change of the Haptics row readies them before the
    /// next tap. Light and Off change nothing here.
    func readyFirmer() {
        guard let level = store?.state.haptics, level == .medium || level == .strong, heavyGenerator == nil else { return }
        let heavy = UIImpactFeedbackGenerator(style: .heavy), rigid = UIImpactFeedbackGenerator(style: .rigid)
        heavy.prepare()
        rigid.prepare()
        (heavyGenerator, rigidGenerator) = (heavy, rigid)
    }

    /// CLA-311: the tap of Now Playing's shuffle and repeat icons, lighter than a press (Jason
    /// 09:34 JST 12-15). The Haptics setting sets it.
    func iconTap() {
        play(.icon)
    }

    /// The tap of the center button and of the ring's four presses (Jason 14:41 and 15:16 JST
    /// 12-12). No sound; the Haptics setting sets it.
    func press() {
        if let liftedAt, ContinuousClock.now - liftedAt < Self.liftWindow {
            self.liftedAt = nil
            return  // CLA-249: the wheel tapped at its down and lift already
        }
        play(.press)
    }

    /// CLA-249 (Jason 14:00 JST 12-13): a finger touches the wheel, center included: the firm tap.
    func wheelDown() {
        EvenClicker.shared.touchDown(clicker: store?.state.clicker == true)  // #1492: ready for the first step
        turnLog.down(at: Self.now)
        play(.press)
    }

    /// CLA-249: the finger lifts and the touch stayed a press: a lighter tap, about half.
    func wheelLift() {
        liftedAt = ContinuousClock.now
        play(.lift)
        if let level = store?.state.haptics, let line = turnLog.lift(at: Self.now, level: level, uptime: appUp) {
            PlayLog.shared.add(line)
        }
    }

    /// The app became active, inactive or went to the background: the haptics line (log only).
    func phase(_ name: String) {
        guard let level = store?.state.haptics else { return }
        PlayLog.shared.add(turnLog.phase(name, at: Self.now, level: level, firmerMade: heavyGenerator != nil, uptime: appUp))
    }

    /// The press follows the lift in the same run of the main thread; this only keeps a lost
    /// one from silencing a later screen tap.
    private static let liftWindow = Duration.milliseconds(250)

    func step() {
        let clicked = store?.state.clicker == true
        let wait = click("wheel step", on: clicked)
        turnLog.step(at: Self.now, clicked: clicked)
        tick(after: wait)
    }

    /// CLA-306: a cover that the finger or a coast brings to the middle: one click and the
    /// step's tap, as a wheel step (Jason 12:08 JST 12-15: the click per cover stays; only the
    /// click on every finger move went, `PocketSkin.fingerMoves`). The store sends at most one
    /// per `Store.flowTickGap`. Clicker sets the click, Haptics the tap.
    func flowTick() {
        let clicked = store?.state.clicker == true
        let wait = click("cover step", on: clicked)
        turnLog.step(at: Self.now, clicked: clicked)
        if tick(after: wait) { store?.flowTapped() }  // CLA-336: counted in the play log's gesture line
    }

    /// The step's click sound, and how long its tap waits to come with it (#1492: `EvenClicker`).
    /// The Simulator walk counts the click (#1228 sound checks).
    private func click(_ from: String, on: Bool) -> Double {
        #if SIM_WALK
        if on { SimWalkSound.click(from) }
        #endif
        return EvenClicker.shared.step(clicker: on, age: InputAge.seconds)
    }

    /// The step's tap, at most once per `minGap`, `wait` seconds from now. True when it asked for one.
    @discardableResult private func tick(after wait: Double) -> Bool {
        guard let level = store?.state.haptics, HapticFeel.feel(.tick, at: level) != nil else { return false }
        let now = ContinuousClock.now - .seconds(InputAge.seconds)  // when the finger made the step (CLA-414)
        if let lastTick, now - lastTick < Self.minGap {
            turnLog.tap(at: Self.now, played: false)
            return false
        }
        lastTick = now
        turnLog.tap(at: Self.now, played: true)
        guard wait > 0 else { return play(.tick) }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait), tolerance: .zero)
            self?.play(.tick)
        }
        return true
    }

    /// The tap for `event` at the Haptics level. Light makes today's calls: the selection tick,
    /// `impactOccurred()` with no intensity for the press and the icon, 0.5 for the lift. Each
    /// generator is prepared again after its tap, which keeps the Taptic Engine ready.
    @discardableResult private func play(_ event: HapticFeel.Event) -> Bool {
        guard let level = store?.state.haptics, let feel = HapticFeel.feel(event, at: level) else { return false }
        #if SIM_WALK
        SimWalkSound.tap(event)  // #1228 sound checks: the walk counts each tap asked for
        #endif
        switch feel {
        case .selection:
            generator.selectionChanged()
            generator.prepare()
        case .impact(let style, let intensity):
            let impact = impactGenerator(for: style)
            if let intensity { impact.impactOccurred(intensity: CGFloat(intensity)) } else { impact.impactOccurred() }
            impact.prepare()
        }
        return true
    }

    /// Today's medium and light generators, or the heavy or rigid one (made by `readyFirmer`, or
    /// here if a tap comes first).
    private func impactGenerator(for style: HapticFeel.Style) -> UIImpactFeedbackGenerator {
        switch style {
        case .medium: return pressGenerator
        case .light: return iconGenerator
        case .heavy:
            if let heavyGenerator { return heavyGenerator }
            let made = UIImpactFeedbackGenerator(style: .heavy)
            heavyGenerator = made
            return made
        case .rigid:
            if let rigidGenerator { return rigidGenerator }
            let made = UIImpactFeedbackGenerator(style: .rigid)
            rigidGenerator = made
            return made
        }
    }
}
