import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-402: VoiceOver on the album screen: the actions (`InnerAccess`) and the accessibility
/// tree of the closed strip and the open album, read from an `NSHostingView`.
@Suite @MainActor struct InnerAccessTests {
    static func at(_ t: Double) -> Dependencies { Dependencies(now: { t }, random: { _ in 0 }) }

    @Test func nextPreviousAndOpenMoveTheStripLikeAFinger() {
        var s = InnerHostSnapshotTests.wide()  // album 4 of 9 in the middle
        #expect(InnerAccess.label(s) == "Album 4, Artist 4" && InnerAccess.value(s) == "Album 5 of 9")
        #expect(InnerAccess.step(s, by: 1, place: 4) == [.flowDrag(travel: -1), .flowLift(velocity: 0)])
        #expect(InnerAccess.step(s, by: -1, place: 4) == [.flowDrag(travel: 1), .flowLift(velocity: 0)])
        for a in InnerAccess.step(s, by: 1, place: s.innerPlace(at: 200)) { _ = reduce(&s, a, Self.at(200)) }
        #expect(s.innerIndex == 5 && !s.inner.open)
        // Codex on #1224: Next then Previous at once, during the glide, brings album 4 back and opens nothing.
        for a in InnerAccess.step(s, by: -1, place: s.innerPlace(at: 200.05)) { _ = reduce(&s, a, Self.at(200.05)) }
        #expect(s.innerIndex == 4 && !s.inner.open)
        // Codex on #1224: during a glide (from 4 to 0), Next goes from where the reducer's
        // strip is, so it lands on album 1, not on the glide's place plus one.
        var gliding = InnerHostSnapshotTests.wide()
        _ = reduce(&gliding, .flowTap(index: 0), Self.at(300))
        #expect(gliding.inner.glide != nil && gliding.innerIndex == 0)
        for a in InnerAccess.step(gliding, by: 1, place: gliding.innerPlace(at: 300.2)) { _ = reduce(&gliding, a, Self.at(300.2)) }
        #expect(gliding.innerIndex == 1 && !gliding.inner.open)
        // Open during a glide (from 1 to 0) still opens the album it names.
        _ = reduce(&gliding, .flowTap(index: 0), Self.at(400))
        for a in InnerAccess.open(gliding, place: gliding.innerPlace(at: 400.1)) { _ = reduce(&gliding, a, Self.at(400.1)) }
        #expect(gliding.inner.open && gliding.innerIndex == 0)
        for a in InnerAccess.open(s, place: s.innerPlace(at: 203)) { _ = reduce(&s, a, Self.at(203)) }
        #expect(s.inner.open)
        // At the ends there is no next or previous album.
        var first = InnerHostSnapshotTests.wide()
        _ = reduce(&first, .flowTap(index: 0), Self.at(200))
        #expect(InnerAccess.step(first, by: -1, place: 0).isEmpty && InnerAccess.step(first, by: 1, place: 0).count == 2)
        #expect(InnerAccess.row(1, Track(id: "x", title: "Song 2", artist: "a", duration: 163)) == "2, Song 2, 2:43")
    }

    /// Every element under `root`: its label, value and custom action names.
    func tree(_ root: Any, depth: Int = 0) -> [(label: String, value: String, actions: [String])] {
        guard depth < 40, let node = root as? NSAccessibilityProtocol else { return [] }
        // The protocol's optional methods, each picked by its type (the names also have a
        // property form): nil when the element does not have one.
        let labelOf: (() -> String?)? = node.accessibilityLabel
        let valueOf: (() -> Any?)? = node.accessibilityValue
        let actionsOf: (() -> [NSAccessibilityCustomAction]?)? = node.accessibilityCustomActions
        let childrenOf: (() -> [Any]?)? = node.accessibilityChildren
        let label: String = (labelOf?() ?? nil) ?? ""
        let value: String = ((valueOf?() ?? nil) as? String) ?? ""
        let actions: [String] = ((actionsOf?() ?? nil) ?? []).map(\.name)
        let children: [Any] = (childrenOf?() ?? nil) ?? []
        return [(label, value, actions)] + children.flatMap { tree($0, depth: depth + 1) }
    }

    func host(_ s: AppState) -> [(label: String, value: String, actions: [String])] {
        let view = NSHostingView(rootView: InnerAlbumFrame(state: s, place: Double(s.innerIndex),
                                                           size: InnerAlbumScreenSnapshotTests.duo,
                                                           fold: s.inner.open ? 1 : 0, scrolls: false)
            .environment(\.artwork, InnerAlbumScreenSnapshotTests.art))
        view.frame = CGRect(origin: .zero, size: InnerAlbumScreenSnapshotTests.duo)
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let found = tree(view)
        print("Inner access: \(found.filter { !$0.label.isEmpty || !$0.actions.isEmpty })")
        return found
    }

    @Test func theClosedStripIsOneElementWithItsActions() {
        let found = host(InnerHostSnapshotTests.wide())
        let strip = found.first { $0.label == "Album 4, Artist 4" }
        #expect(strip?.value == "Album 5 of 9", "\(String(describing: strip))")
        #expect(strip?.actions.contains("Next album") == true && strip?.actions.contains("Previous album") == true)
        #expect(!found.contains { $0.label == "Album 4" }, "the title is read twice")
    }

    @Test func theOpenAlbumHasItsRowsKeysAndClose() {
        let found = host(InnerSleeveSnapshotTests.opened())
        #expect(found.contains { $0.actions.contains("Close album") }, "no Close album")
        #expect(found.contains { $0.label == "2, Song 2, 2:43" }, "no song row")
        #expect(found.contains { $0.label == "Shuffle" }, "no Shuffle key")
        #expect(!found.contains { $0.label == "Album 4, Artist 4" }, "the closed strip shows behind the open album")
    }
}
