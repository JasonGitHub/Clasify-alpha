import Foundation

/// #1256 (Jason's BUILD OK 00:31 JST 12-24, spec design-review/iphone-cx/sideways/drag-line.md):
/// dragging the bar's progress line moves the place in the song, on the phone on its side and on
/// the Duo's inner screen.
extension ReducerRun {
    @inline(never) mutating func applyLineDrag() {
        // Red first: not built yet.
    }
}

extension AppState {
    /// The place the progress line shows while a finger drags it (seconds), or nil: the song's own
    /// place. Only for the song that plays now.
    public var innerLineShown: Double? { nil }
}
