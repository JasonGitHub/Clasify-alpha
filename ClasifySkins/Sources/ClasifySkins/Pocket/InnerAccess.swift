import ClasifyCore
import SwiftUI

/// CLA-402 (Codex on the first build's set): VoiceOver on the album screen. The closed strip is
/// one element for the middle album: activate opens it, swipe up and down (or the Next album and
/// Previous album actions) bring the next or the previous one to the middle. The open album
/// keeps its song rows and the bar's keys as elements and adds Close album (also the escape
/// gesture). The same actions as the finger; the store decides. No look change.
enum InnerAccess {
    /// The middle album's label: its name and its artist line.
    static func label(_ state: AppState) -> String? {
        let albums = state.coverFlowAlbums
        guard albums.indices.contains(state.innerIndex) else { return nil }
        let album = albums[state.innerIndex], line = Labels.coverFlowLine(album)
        return line.isEmpty ? album.name : "\(album.name), \(line)"
    }

    /// Where the middle album is in the strip.
    static func value(_ state: AppState) -> String {
        "Album \(state.innerIndex + 1) of \(state.coverFlowAlbums.count)"
    }

    /// The middle album opens: the strip first settles on it (a drag that ends on it and a lift
    /// with no speed), then a tap on it, so a glide still under way cannot turn the open into a
    /// move (Codex on #1224). `place`: as for `step`.
    static func open(_ state: AppState, place: Double) -> [Action] {
        let i = state.innerIndex
        guard state.coverFlowAlbums.indices.contains(i) else { return [] }
        return [.flowDrag(travel: place - Double(i)), .flowLift(velocity: 0), .flowTap(index: i)]
    }

    /// The album `by` places on from the middle one (+1 the next, -1 the previous) comes to the
    /// middle, with the reducer's strip at `place` now (`place(_:)`): a drag that ends on it and a lift with no speed,
    /// never a tap, so a step during a glide cannot open an album (Codex on #1224). Empty at an end.
    static func step(_ state: AppState, by: Int, place: Double) -> [Action] {
        let to = state.innerIndex + by
        guard state.coverFlowAlbums.indices.contains(to) else { return [] }
        return [.flowDrag(travel: place - Double(to)), .flowLift(velocity: 0)]
    }

    /// The place the reducer's `.flowDrag` starts from now (its drag's start, or the strip's
    /// place), whatever the screen draws (Codex on #1224: under Reduce Motion the screen shows
    /// the glide's end while the reducer's place still moves).
    static func place(_ state: AppState) -> Double {
        state.inner.drag?.start ?? state.innerPlace(at: Date.timeIntervalSinceReferenceDate)
    }

    /// A song row's label: its number, its title and its time.
    static func row(_ i: Int, _ song: Track) -> String {
        "\(i + 1), \(song.title), \(Labels.time(song.duration))"
    }
}

extension View {
    /// The closed strip as one VoiceOver element (`InnerAccess`).
    func innerStripAccess(_ state: AppState, input: @escaping @MainActor (Action) -> Void) -> some View {
        let step: @MainActor (Int) -> Void = { by in
            InnerAccess.step(state, by: by, place: InnerAccess.place(state)).forEach(input)
        }
        return accessibilityElement(children: .ignore)
            .accessibilityLabel(InnerAccess.label(state) ?? "")
            .accessibilityValue(InnerAccess.value(state))
            .accessibilityHint("Opens the album")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { InnerAccess.open(state, place: InnerAccess.place(state)).forEach(input) }
            .accessibilityAdjustableAction { direction in
                if direction == .increment { step(1) } else if direction == .decrement { step(-1) }
            }
            .accessibilityAction(named: "Next album") { step(1) }
            .accessibilityAction(named: "Previous album") { step(-1) }
    }

    /// The open album: its rows and keys stay elements; Close album closes it.
    func innerSleeveAccess(_ name: String, input: @escaping @MainActor (Action) -> Void) -> some View {
        accessibilityElement(children: .contain)
            .accessibilityLabel(name)
            .accessibilityAction(named: "Close album") { input(.albumClose) }
            .accessibilityAction(.escape) { input(.albumClose) }
    }
}
