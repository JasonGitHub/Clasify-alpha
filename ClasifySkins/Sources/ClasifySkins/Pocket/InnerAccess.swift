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

    /// The middle album opens (a tap on the middle cover).
    static func open(_ state: AppState) -> Action? {
        state.coverFlowAlbums.indices.contains(state.innerIndex) ? .flowTap(index: state.innerIndex) : nil
    }

    /// The album `by` places on (+1 the next, -1 the previous) comes to the middle; nil at an end.
    static func step(_ state: AppState, by: Int) -> Action? {
        let to = state.innerIndex + by
        return state.coverFlowAlbums.indices.contains(to) ? .flowTap(index: to) : nil
    }

    /// A song row's label: its number, its title and its time.
    static func row(_ i: Int, _ song: Track) -> String {
        "\(i + 1), \(song.title), \(Labels.time(song.duration))"
    }
}

extension View {
    /// The closed strip as one VoiceOver element (`InnerAccess`).
    func innerStripAccess(_ state: AppState, input: @escaping @MainActor (Action) -> Void) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(InnerAccess.label(state) ?? "")
            .accessibilityValue(InnerAccess.value(state))
            .accessibilityHint("Opens the album")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if let a = InnerAccess.open(state) { input(a) } }
            .accessibilityAdjustableAction { direction in
                let by = direction == .increment ? 1 : direction == .decrement ? -1 : 0
                if by != 0, let a = InnerAccess.step(state, by: by) { input(a) }
            }
            .accessibilityAction(named: "Next album") { if let a = InnerAccess.step(state, by: 1) { input(a) } }
            .accessibilityAction(named: "Previous album") { if let a = InnerAccess.step(state, by: -1) { input(a) } }
    }

    /// The open album: its rows and keys stay elements; Close album closes it.
    func innerSleeveAccess(_ name: String, input: @escaping @MainActor (Action) -> Void) -> some View {
        accessibilityElement(children: .contain)
            .accessibilityLabel(name)
            .accessibilityAction(named: "Close album") { input(.albumClose) }
            .accessibilityAction(.escape) { input(.albumClose) }
    }
}
