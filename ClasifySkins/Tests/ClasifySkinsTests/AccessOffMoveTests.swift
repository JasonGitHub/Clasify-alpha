import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-407: the launch finds that Apple Music access is off, so the message comes over the main menu;
/// back from Settings with access on, the main menu comes over the message. Stills check the message
/// (`AccessOffSnapshotTests`). These tests read a real window through both moves, in White and in Dark,
/// with the states that the reducer gives. Made-up names and drawn covers only.
@MainActor @Suite(.serialized, .windowTurn) struct AccessOffMoveTests {
    typealias Rig = ArtistAlbumsMoveTests.Rig

    static func reduced(_ state: AppState, _ actions: Action...) -> AppState {
        var s = state
        for action in actions { _ = reduce(&s, action, Dependencies(now: { 100 }, random: { _ in 0 })) }
        return s
    }

    /// The main menu while the launch checks the stored login, the message, and the main menu after it.
    static func screens(_ look: ScreenGlass) throws -> (main: AppState, off: AppState, back: AppState) {
        let shots = ArtistAlbumsSnapshotTests()
        var main = shots.library(ArtistAlbumsSnapshotTests.few)
        main.phoneLook = look
        main.stack = [Frame(screen: .main)]
        main.current = nil; main.isPlaying = false
        main.signedIn = false; main.restoring = true; main.authAttempt = 1
        main.refreshArt()
        let off = reduced(main, .accessDenied(token: 1))
        try #require(off.stack.map(\.screen) == [.accessOff])
        let asks = reduced(off, .activated)
        try #require(asks.restoring && asks.stack == off.stack && asks.navSeq == off.navSeq)
        let back = reduced(asks, .restored(token: asks.authAttempt, ok: true))
        try #require(back.stack.map(\.screen) == [.main] && back.signedIn)
        for (a, b) in [(main, off), (off, back)] {
            #expect(b.navSeq == a.navSeq + 1 && b.wholeSeq == a.wholeSeq + 1 && b.navMove == .push && b.navForward)
        }
        return (main, off, back)
    }

    struct Picture {
        let bytes: [UInt8], width: Int, height: Int
        @MainActor init(_ image: CGImage) throws {
            (width, height) = (image.width, image.height)
            bytes = try #require(K3DRimTests.rgba(image, image.width, image.height))
        }
    }

    /// How many pixels of `now`, in every `step`th row, are not those of `old` pushed out to the left by
    /// `new`, whose left edge is at `edge`. A side can sit between two pixels, so each value must lie
    /// between those of the pixel there and its two neighbours. Stops above `limit`.
    static func wrong(_ now: Picture, _ old: Picture, _ new: Picture, edge: Int, step: Int, limit: Int = .max) -> Int {
        let width = now.width
        var wrong = 0
        now.bytes.withUnsafeBufferPointer { now in old.bytes.withUnsafeBufferPointer { old in new.bytes.withUnsafeBufferPointer { new in
            for y in stride(from: 0, to: now.count / 4 / width, by: step) {
                if wrong > limit { return }
                for x in 0..<width where x < edge - 2 || x > edge + 2 {
                    let from = x < edge ? old : new, at = x < edge ? x + width - edge : x - edge
                    let left = (y * width + max(at - 1, 0)) * 4, here = (y * width + at) * 4
                    let right = (y * width + min(at + 1, width - 1)) * 4, p = (y * width + x) * 4
                    for c in 0..<3 {
                        let v = Int(now[p + c]), l = Int(from[left + c]), m = Int(from[here + c]), r = Int(from[right + c])
                        if v < min(l, m, r) - 16 || v > max(l, m, r) + 16 { wrong += 1; break }
                    }
                }
            }
        } } }
        return wrong
    }

    /// The edge that fits best, and the share of the picture that is wrong there.
    static func fit(_ now: Picture, _ old: Picture, _ new: Picture) -> (edge: Int, wrong: Double) {
        var best = (edge: 0, wrong: Int.max)
        for edge in 0...now.width {
            let w = wrong(now, old, new, edge: edge, step: 9, limit: best.wrong)
            if w < best.wrong { best = (edge, w) }
        }
        return (best.edge, Double(wrong(now, old, new, edge: best.edge, step: 1)) / Double(now.width * now.height))
    }

    /// Each window read of the move is the old screen as it was at rest, pushed out by the new one: no
    /// gap, nothing empty on the old side (the sign-out clears the library), no light frame in Dark, and
    /// the edge only goes left. The control: with another screen as the old one the fit is bad.
    @Test(arguments: [ScreenGlass.white, .dark])
    func theOldScreenStaysWholeWhileTheNewOneComes(look: ScreenGlass) async throws {
        let art = try ArtistAlbumsSnapshotTests().covers(), (main, off, back) = try Self.screens(look)
        for (name, from, next) in [("off", main, off), ("back", off, back)] {
            let rig = Rig(from, art, push: ArtistAlbumsMoveTests.pushTime), end = Rig(next, art, push: 0.5)
            end.window.setFrameOrigin(NSPoint(x: 104 + ArtistAlbumsMoveTests.size.width, y: 100))  // not over the other one
            defer { rig.close(); end.close() }
            try await rig.run(1)
            try await end.run(1)
            let old = try Picture(try rig.image()), new = try Picture(try end.image())
            #expect(PixelDiff.count(old.bytes, new.bytes, over: 40) > old.bytes.count / 100, "the two screens look the same")

            rig.model.state = next
            var clock: Double?, waits = 0, reads: [(edge: Int, wrong: Double)] = [], middle: Picture?
            while reads.count <= ArtistAlbumsMoveTests.steps {
                if let c = clock {
                    clock = c + ArtistAlbumsMoveTests.pushTime / Double(ArtistAlbumsMoveTests.steps)
                } else if let begun = rig.driver.moves.first(where: { $0.seq == next.navSeq }) {
                    clock = max(begun.start, rig.driver.now)
                } else {
                    waits += 1
                    try #require(waits < 120, "the move did not begin")
                }
                rig.driver.tick(at: clock ?? CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 30)
                guard clock != nil else { continue }
                let now = try Picture(try rig.image())
                reads.append(Self.fit(now, old, new))
                if middle == nil, let edge = reads.last?.edge, edge < now.width / 2 { middle = now }
            }
            print("access off \(look) \(name): edge:wrong " + reads.map { "\($0.edge):" + String(format: "%.4f", $0.wrong) }.joined(separator: " "))
            let width = old.width
            #expect(reads.filter { $0.edge > width / 20 && $0.edge < width * 19 / 20 }.count >= 5, "\(look) \(name): too few reads part way")
            #expect(reads.last.map { $0.edge <= 1 } == true, "\(look) \(name): the move did not end")
            for (step, read) in reads.enumerated() {
                #expect(read.wrong < 0.01, "\(look) \(name), step \(step): \(read.wrong) of the picture is neither screen")
                if step > 0 { #expect(read.edge <= reads[step - 1].edge + 1, "\(look) \(name), step \(step): the edge went back") }
            }
            // The control: the message in the place of the main menu, or the other way round.
            let part = try #require(middle, "no read past the middle")
            #expect(Self.fit(part, new, old).wrong > 0.02, "the fit does not see another screen")
        }
    }

    /// When the move is over, nothing of the old screen is left: the window is the one of a phone that
    /// opened on that screen.
    @Test(arguments: [ScreenGlass.white, .dark])
    func nothingOfTheOldScreenIsLeft(look: ScreenGlass) async throws {
        let art = try ArtistAlbumsSnapshotTests().covers(), (main, off, back) = try Self.screens(look)
        let rig = Rig(main, art, push: 0.5)
        defer { rig.close() }
        try await rig.run(0.6)
        for (name, state) in [("off", off), ("back", back)] {
            rig.model.state = state
            try await rig.run(1.5)
            #expect(!rig.driver.running, "\(look) \(name): the move is not over")
            let fresh = Rig(state, art, push: 0.5)
            fresh.window.setFrameOrigin(NSPoint(x: 104 + ArtistAlbumsMoveTests.size.width, y: 100))
            defer { fresh.close() }
            try await fresh.run(0.6)
            let a = try Picture(try rig.image()), b = try Picture(try fresh.image())
            let differ = a.bytes.count == b.bytes.count ? PixelDiff.count(a.bytes, b.bytes, over: 12) : -1
            #expect(differ == 0, "\(look) \(name): \(differ) bytes differ")
        }
    }
}
