import SwiftUI

/// CLA-455 (Jason "Build it" 15:03 JST 12-31, spec hold-switch/spec.md): the title bar's padlock
/// while the iPhone's hold switch is on, left of the airplane and the play mark. Drawn in the mock's 8.2 x 11 box,
/// at 7.5 x 10.06 points of the title bar. A touch on a locked control makes it blink once.
struct HoldMark: View {
    /// `AppState.lockedTouches`: each rise is one touch on a locked control, and gives one blink.
    /// A touch while a blink runs starts no new one (Designer 3, 12-31).
    let touches: Int
    /// A test slows it down.
    var blinkLength = HoldMark.blinkTime
    /// The blinks so far; between two whole numbers a blink is under way.
    @State private var blinks = 0.0
    @State private var blinkEnd = ContinuousClock.now
    @Environment(\.pocketPalette) private var palette

    static let box = CGSize(width: 8.2, height: 11)
    static let size = CGSize(width: 7.5, height: 10.06)
    /// After the mark, on top of the title bar's 6 points: 7.9 to the play mark.
    static let gapFix: CGFloat = 1.9
    /// With the battery next, which has its own 1 point and no empty edge as the play mark's 0.6:
    /// the same seen gap, 8.5.
    static let batteryGapFix: CGFloat = 1.5
    /// How far the mark sits over the middle of the bar.
    static let lift: CGFloat = 0.45
    static let blinkTime = 0.42

    var body: some View {
        ZStack(alignment: .topLeading) {
            Self.shackle.stroke(Self.fill(palette.holdShackle, from: 0.7, to: 6), lineWidth: 1.4)
            Self.lock.fill(Self.fill(palette.holdBody, from: 5.1, to: 11))
        }
        .frame(width: Self.box.width, height: Self.box.height, alignment: .topLeading)
        .scaleEffect(x: Self.size.width / Self.box.width, y: Self.size.height / Self.box.height, anchor: .topLeading)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .offset(y: -Self.lift)
        .modifier(HoldBlink(blinks: blinks))
        .onChange(of: touches) { before, now in
            let clock = ContinuousClock.now
            guard now > before, clock >= blinkEnd else { return }
            blinkEnd = clock + .seconds(blinkLength)
            withAnimation(.easeInOut(duration: blinkLength)) { blinks += 1 }
        }
        .accessibilityElement()
        .accessibilityLabel("Hold")
    }

    /// The bow, open at the bottom; its ends are behind the body.
    static let shackle: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 1.35, y: 6))
        p.addLine(to: CGPoint(x: 1.35, y: 3.45))
        p.addArc(center: CGPoint(x: 4.1, y: 3.45), radius: 2.75, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: 6.85, y: 6))
        return p
    }()

    static let lock = Path(roundedRect: CGRect(x: 0, y: 5.1, width: 8.2, height: 5.9), cornerRadius: 0.9, style: .circular)

    /// `fade` from `from` to `to` of the box's height.
    static func fill(_ fade: PocketPalette.Fade, from: CGFloat, to: CGFloat) -> LinearGradient {
        LinearGradient(gradient: fade.gradient, startPoint: UnitPoint(x: 0, y: from / box.height), endPoint: UnitPoint(x: 0, y: to / box.height))
    }
}

/// The padlock's opacity while `blinks` goes from one whole number to the next: 1 to 0 in the first
/// third, 0, and back to 1 in the last third, as the mock.
struct HoldBlink: ViewModifier, Animatable {
    var blinks: Double

    // `Animatable` is nonisolated while `ViewModifier` is on the main actor. `blinks` is a plain
    // Double in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { blinks }
        set { blinks = newValue }
    }

    static func opacity(_ blinks: Double) -> Double {
        let part = blinks - blinks.rounded(.down)
        return max(0, max(1 - 3 * part, 3 * part - 2))
    }

    func body(content: Content) -> some View {
        content.opacity(Self.opacity(blinks))
    }
}
