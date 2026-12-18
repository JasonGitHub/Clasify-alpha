import SwiftUI

/// Jason 13:44 JST 12-18: the phone draws its screen at the unit size and enlarges it with
/// `scaleEffect(pointsPerUnit)` (`PhoneBody`). A `Text` is made into pixels before that
/// enlargement, so on the phone it looked softer than the marks, which are shapes and are drawn
/// again at the final pixels. Here the text is made `k` times larger, laid out at 1 / `k`
/// (`ShrinkLayout`) and drawn at 1 / `k`; the screen's `scaleEffect(k)` cancels that, so the
/// glyphs are made at the final pixels with the same place and size. `k` is the screen's
/// `pocketMeasures.pointsPerUnit`: 1 on the Mac and outside the phone screen, where the content
/// is drawn as it was.
struct SharpText<Content: View>: View {
    /// The content, with every length that belongs to the text (font size, kerning, line
    /// spacing) times `boost`.
    let content: (_ boost: CGFloat) -> Content
    @Environment(\.pocketMeasures.pointsPerUnit) private var k

    /// Nonisolated, as `Text` and `font` are, so static view builders can use it.
    nonisolated init(@ViewBuilder content: @escaping (_ boost: CGFloat) -> Content) {
        self.content = content
    }

    var body: some View {
        if k == 1 || k <= 0 {
            content(1)
        } else {
            ShrinkLayout(k: k) { content(k) }
                .scaleEffect(1 / k, anchor: .topLeading)
        }
    }
}

/// The pocket font (Helvetica Neue) by size and weight, so it can be made `k` times larger.
struct PocketType: Equatable, Sendable {
    var size: CGFloat, weight: Font.Weight

    init(_ size: CGFloat, bold: Bool = false) { self.init(size, weight: bold ? .bold : .regular) }
    init(_ size: CGFloat, weight: Font.Weight) {
        self.size = size
        self.weight = weight
    }

    func font(_ boost: CGFloat = 1) -> Font { .helvetica(size * boost, weight: weight) }
}

extension View {
    /// The pocket font at final pixels on the phone (`SharpText`). Put it on the `Text` itself,
    /// before any padding or frame: those stay in unit points.
    nonisolated func pocketFont(_ size: CGFloat, bold: Bool = false) -> some View {
        pocketFont(PocketType(size, bold: bold))
    }

    nonisolated func pocketFont(_ size: CGFloat, weight: Font.Weight) -> some View {
        pocketFont(PocketType(size, weight: weight))
    }

    nonisolated func pocketFont(_ type: PocketType) -> some View {
        SharpText { k in self.font(type.font(k)) }
    }
}

/// Proposes `k` times the room to its one child and reports its size and text baselines / `k`.
struct ShrinkLayout: Layout {
    let k: CGFloat

    private func up(_ p: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: p.width.map { $0 * k }, height: p.height.map { $0 * k })
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(up(proposal))
        return CGSize(width: size.width / k, height: size.height / k)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: up(proposal))
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? {
        guard guide == .firstTextBaseline || guide == .lastTextBaseline, let child = subviews.first else { return nil }
        return bounds.minY + child.dimensions(in: up(proposal))[guide] / k
    }
}
