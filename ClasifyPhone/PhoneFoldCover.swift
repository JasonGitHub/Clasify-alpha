import ClasifyCore
import QuartzCore
import SwiftUI
import UIKit

/// #1293 (Jason's BUILD OK 15:55 JST 12-24; spec design-review/iphone-cx/sideways/turn): a close
/// of the Duo moves the window to the outer display still wide (the inner display's way, #1267),
/// and iOS then turns it upright. The front screen stays black while the window is wide there
/// (`PhoneScreen.foldCovered`), the turn goes with no animation (`PhoneOrientation.update`), and
/// once the window is tall and no turn animation runs, the front screen fades in, upright and at
/// its own size from its first frame: 0.33 s, ease-out. The Duo open and phones are unchanged.
@MainActor @Observable final class PhoneFoldCover {
    static let shared = PhoneFoldCover()
    /// The spec's fade in, ease-out.
    static let fade = 0.33
    /// The longest wait for an iOS turn animation to end before the fade starts anyway.
    static let turnWait = 0.6

    /// The black cover's opacity: 1 hides the front screen.
    private(set) var opacity: Double = 0
    @ObservationIgnored private var hiddenAt: CFTimeInterval?
    @ObservationIgnored private var showing: Task<Void, Never>?
    /// Ends the cover after `PhoneScreen.foldCoverLimit` if no tall size came (CTO 12-24).
    @ObservationIgnored private var limit: Task<Void, Never>?
    /// The display's short side at the size before (0 before the first).
    @ObservationIgnored private var lastSide = 0.0

    /// Called with each new window size (`PhoneDevice.shape`), before the mask is asked again.
    /// `inFront`: the scene is in the foreground (active or inactive). Returns whether the cover
    /// is on (the turn to upright then goes with no animation).
    @discardableResult
    func update(size: CGSize, displayShortSide side: Double, inFront: Bool) -> Bool {
        let width = Double(size.width), height = Double(size.height), from = lastSide
        lastSide = side
        let covered = hiddenAt != nil
            ? PhoneScreen.foldCovered(width: width, height: height, displayShortSide: side)
            : PhoneScreen.foldCoverStarts(width: width, height: height, displayShortSide: side, fromShortSide: from, inFront: inFront)
        let w = Int(size.width.rounded()), h = Int(size.height.rounded()), d = Int(side.rounded())
        if covered {
            showing?.cancel()
            showing = nil
            guard hiddenAt == nil else { return true }
            hiddenAt = CACurrentMediaTime()
            var cut = Transaction()
            cut.disablesAnimations = true
            withTransaction(cut) { opacity = 1 }
            PlayLog.shared.add("fold cover: front screen hidden (window \(w) x \(h) pt, display \(d) pt, from \(Int(from.rounded())) pt)")
            startLimit()
            return true
        }
        guard let hidden = hiddenAt, showing == nil else { return false }
        showing = Task { @MainActor in
            let tall = CACurrentMediaTime()
            // Codex on #1297: a cancel (the window went wide again) ends the wait at once; `try?`
            // drops the sleep's cancel error, so the loop itself checks.
            while !Task.isCancelled && Self.turnRuns() && CACurrentMediaTime() - tall < Self.turnWait {
                try? await Task.sleep(for: .milliseconds(8))
            }
            guard !Task.isCancelled else { return }
            let now = CACurrentMediaTime()
            withAnimation(.easeOut(duration: Self.fade)) { self.opacity = 0 }
            PlayLog.shared.add("fold cover: front screen shown (window \(w) x \(h) pt, \(Int((now - hidden) * 1000)) ms after hidden, "
                               + "\(Int((now - tall) * 1000)) ms waiting for the turn)")
            self.hiddenAt = nil
            self.showing = nil
            self.limit?.cancel()
            self.limit = nil
        }
        return false
    }

    /// CTO 12-24: the outer display's mask is upright, so iOS turns the window tall and that ends
    /// the cover. If no tall size comes, the front screen shows after `PhoneScreen.foldCoverLimit`
    /// anyway (a later wide size on the outer display does not start the cover again: it does not
    /// come from the inner display).
    private func startLimit() {
        limit?.cancel()
        limit = Task { @MainActor in
            while let hidden = self.hiddenAt, !Task.isCancelled {
                let on = CACurrentMediaTime() - hidden
                if PhoneScreen.foldCoverExpired(hiddenFor: on) {
                    self.showing?.cancel()
                    self.showing = nil
                    withAnimation(.easeOut(duration: Self.fade)) { self.opacity = 0 }
                    PlayLog.shared.add("fold cover: front screen shown by the time limit (\(Int(on * 1000)) ms after hidden, no tall size came)")
                    self.hiddenAt = nil
                    self.limit = nil
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    @ObservationIgnored private var watches: [NSKeyValueObservation] = []
    @ObservationIgnored private var watched: Set<ObjectIdentifier> = []

    /// A close can move the scene to the outer display before any new window size (Jason's
    /// recording: the screen came in "too large", in the inner display's size), so each scene's
    /// geometry is watched too (`effectiveGeometry` is key-value observable, iOS 16).
    func watchScenes() {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
        where !watched.contains(ObjectIdentifier(scene)) {
            watched.insert(ObjectIdentifier(scene))
            // UIKit sends these on the main thread; the scene is read again there.
            watches.append(scene.observe(\.effectiveGeometry, options: [.new]) { _, _ in
                MainActor.assumeIsolated { PhoneFoldCover.geometryChanged() }
            })
        }
    }

    /// A scene's geometry changed: the same check as a new window size (`PhoneDevice.shape`), with
    /// one log line (sizes only).
    static func geometryChanged() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let size = scene.coordinateSpace.bounds.size  // the geometry's own coordinateSpace is iOS 26 only
        let side = PhoneOrientation.displayShortSide(scene)
        let inFront = scene.activationState == .foregroundActive || scene.activationState == .foregroundInactive
        PlayLog.shared.add("scene geometry: \(Int(size.width.rounded())) x \(Int(size.height.rounded())) pt, display \(Int(side.rounded())) pt"
                           + ", \(PhoneOrientation.lockWord(scene)), \(InnerTurnState.wayWord(scene))" + (inFront ? "" : ", not in front"))  // #1267: lock state and iOS's way
        let covered = shared.update(size: size, displayShortSide: side, inFront: inFront)
        PhoneOrientation.update(instant: covered)
        // Codex on #1329: a turn from one wide way to the other keeps the window's size, so the
        // window's size reader does not fire; the scene's geometry gives the new way.
        InnerTurnState.shared.update(size: size, scene: scene, turns: PhoneOrientation.turning(scene), displayShortSide: side)
        PhoneDevice.sceneChanged()  // #1267 way B: the shape from the scene's size, with no layout read
    }

    /// Whether an iOS turn animation runs on a window of the app (its layer or its root view's).
    static func turnRuns() -> Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).contains { window in
            !(window.layer.animationKeys() ?? []).isEmpty || !(window.rootViewController?.view.layer.animationKeys() ?? []).isEmpty
        }
    }
}

/// The black cover over the front screen (`PhoneFoldCover`). It takes no touches.
struct PhoneFoldCoverView: View {
    let cover = PhoneFoldCover.shared

    var body: some View {
        Color.black.opacity(cover.opacity).ignoresSafeArea().allowsHitTesting(false)
    }
}
