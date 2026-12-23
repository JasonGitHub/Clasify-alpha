import Foundation

/// #1256 (Jason's BUILD OK 00:31 JST 12-24, spec design-review/iphone-cx/sideways/drag-line.md):
/// dragging the bar's progress line moves the place in the song, on the phone on its side and on
/// the Duo's inner screen. The drag moves only the line; the lift moves the music once, through
/// `seek` as the wheel's scrub does (same limits: 0 to one second before the end).
extension ReducerRun {
    @inline(never) mutating func applyLineDrag() {
        switch action {
        case .lineDrag(let fraction):
            guard let ref = s.current, let length = s.lineDragLength else { s.inner.line = nil; return }
            if let line = s.inner.line, line.track != ref { return }  // a new song came: this drag is over
            let start = s.inner.line?.start ?? s.t
            s.inner.line = InnerLineDrag(track: ref, start: start, t: clamp(start + fraction * length, 0, max(length - 1, 0)))
        case .lineLift:
            guard let line = s.inner.line else { return }
            s.inner.line = nil
            // A new song, a load that started meanwhile, or a message: the line goes back.
            guard line.track == s.current, s.lineDragLength != nil, !s.loadPending else { return }
            s.t = line.t
            seek(line.t)
        case .lineCancel:
            s.inner.line = nil
        default: break
        }
    }
}

extension AppState {
    /// The place the progress line shows while a finger drags it (seconds), or nil: the song's own
    /// place. Only for the song that plays now.
    public var innerLineShown: Double? {
        guard let line = inner.line, line.track == current else { return nil }
        return line.t
    }

    /// The bar's progress line takes a finger now (#1256): a song plays here, its length is known
    /// and no message shows in the bar.
    public var innerLineCanDrag: Bool { lineDragLength != nil }

    /// The length of the song the bar's line can move in, or nil: no drag (nothing played yet, an
    /// unknown length, a message in the bar, or no album screen).
    var lineDragLength: Double? {
        guard innerShows, let ref = current, innerBar == ref, innerToast == nil,
            let length = track(ref)?.duration, length > 0 else { return nil }
        return length
    }
}
