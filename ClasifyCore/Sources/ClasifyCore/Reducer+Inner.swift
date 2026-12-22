import Foundation

/// #1170: the Duo inner display's album screen in the reducer. Each part in its own function,
/// so `reduce`'s debug stack frame does not grow (CLA-187).
extension ReducerRun {
    /// The finger on the inner strip: the same actions as on Cover Flow (`.flowDrag`, `.flowLift`,
    /// `.flowTap`), with the mock's motion (`InnerStripPhysics`): the strip gives past the ends, a
    /// lift glides to one album, a tap on a side cover brings it to the middle and a tap on the
    /// middle one opens it. `.flowStep` is Cover Flow's coast only: the inner glide has no steps.
    @inline(never) mutating func applyInnerFlow() {
        let albums = s.coverFlowAlbums, count = albums.count
        // Loading, Can't reach and No albums take no swipe and no opening.
        guard s.innerLook == .albums, count > 0 else { s.inner.drag = nil; s.inner.glide = nil; return }
        func middle(_ index: Int) { s.inner.middle = albums[clamp(index, 0, count - 1)].id }
        switch action {
        case .flowDrag(let travel):
            guard !s.inner.open else { return }  // an open album: its page takes the finger
            let start = s.inner.drag?.start ?? s.innerPlace(at: now)
            s.inner.glide = nil
            s.inner.drag = InnerDrag(start: start, travel: travel)
            middle(Int(InnerStripPhysics.pos(start: start, travel: travel, count: count).rounded()))
        case .flowLift(let velocity):
            guard let drag = s.inner.drag else { return }
            let place = InnerStripPhysics.pos(start: drag.start, travel: drag.travel, count: count)
            let target = InnerStripPhysics.target(place: place, velocity: velocity, count: count)
            s.inner.drag = nil
            s.inner.glide = CoverFlowSpring(at: place, speed: velocity, target: Double(target), now: now,
                                            response: InnerStripPhysics.glideResponse)
            middle(target)
        case .flowTap(let index):
            guard !s.inner.open, albums.indices.contains(index) else { return }
            let place = s.innerPlace(at: now), speed = s.inner.glide?.speed(at: now) ?? 0
            s.inner.drag = nil
            if index == Int(min(max(place, 0), Double(count - 1)).rounded()) {
                // The middle one opens, from rest.
                s.inner.glide = nil
                s.inner.open = true
            } else {
                s.inner.glide = CoverFlowSpring(at: place, speed: speed, target: Double(index), now: now,
                                                response: InnerStripPhysics.glideResponse)
            }
            middle(index)
        default: break
        }
    }

    /// The window became the inner display held wide (`open`), or stopped being it (a fold, or
    /// the inner display turned upright). Plan F1, F4, F5, F7 (accepted 01:13 JST 12-23).
    @inline(never) mutating func innerFolded(open: Bool) {
        let albums = s.coverFlowAlbums
        if open {
            s.inner.drag = nil; s.inner.glide = nil; s.inner.open = false
            // F4: an album that was open at the fold is in the middle again, closed.
            if s.inner.keepMiddle { s.inner.keepMiddle = false; return }
            // F1: the playing song's album; nothing played: the front's last Cover Flow album.
            let playing = s.current.flatMap { s.track($0)?.album?.id }
            let pick = [playing, s.coverFlowAlbum].compactMap { $0 }.first { id in albums.contains { $0.id == id } }
            s.inner.middle = pick
        } else {
            // F5: a swipe or a glide stops on the nearest album; F4: an open album closes.
            if !albums.isEmpty && (s.inner.drag != nil || s.inner.glide != nil) {
                let last = Double(albums.count - 1)
                let place = min(max(s.innerPlace(at: now), 0), last)
                s.inner.middle = albums[Int(place.rounded())].id
            }
            s.inner.keepMiddle = s.inner.open
            s.inner.drag = nil; s.inner.glide = nil; s.inner.open = false
        }
    }
}
