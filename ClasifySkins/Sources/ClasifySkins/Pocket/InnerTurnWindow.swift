import ClasifyCore
import SwiftUI

/// #1267 way B: the phone's whole window. A reader of the window's size (`read`) and the skin,
/// which is drawn turned a quarter turn into a tall window on the Duo's inner display
/// (`InnerTurnFrame`). Not turned, the skin is laid out as before.
public struct InnerTurnWindow<Content: View>: View {
    let turn: InnerTurn
    let size: CGSize
    let read: @MainActor (CGSize) -> Void
    let content: Content

    public init(turn: InnerTurn, size: CGSize, read: @escaping @MainActor (CGSize) -> Void, @ViewBuilder content: () -> Content) {
        self.turn = turn
        self.size = size
        self.read = read
        self.content = content()
    }

    public var body: some View {
        ZStack {
            // The whole window's size, safe area included; its black is the base under everything.
            GeometryReader { geo in
                Color.black.onChange(of: geo.size, initial: true) { _, size in read(size) }
            }
            .ignoresSafeArea()
            content.modifier(InnerTurnFrame(turn: turn, size: size))
        }
    }
}

/// #1267 way B: lays the album screen out at the wide size and turns it into the tall window,
/// centered on the whole window. Not turned, it changes nothing (the same views, so no state is
/// lost). SwiftUI hit-tests through `rotationEffect`, so a finger's local place is the turned
/// screen's own (`InnerTurn.contentPoint` is the same mapping, tested in Core).
public struct InnerTurnFrame: ViewModifier {
    let turn: InnerTurn
    let size: CGSize

    public init(turn: InnerTurn, size: CGSize) {
        self.turn = turn
        self.size = size
    }

    public func body(content: Content) -> some View {
        let turned = turn != .none
        content
            .frame(width: turned ? size.height : nil, height: turned ? size.width : nil)
            .rotationEffect(.degrees(turn.degrees))
            .frame(maxWidth: turned ? .infinity : nil, maxHeight: turned ? .infinity : nil)
            .ignoresSafeArea(turned ? .all : [])
    }
}
