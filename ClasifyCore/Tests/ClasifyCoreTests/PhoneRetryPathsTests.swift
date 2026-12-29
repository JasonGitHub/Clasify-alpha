import Testing
@testable import ClasifyCore

/// CLA-431: on the iPhone's "Can’t reach Apple Music", a Center press showed the Mac's setup screen
/// until the read ended (fixed in #1338). This guard walks many random paths from the first launch:
/// presses, reads that fail or work, sign-ins, offline. The skins draw the setup device for a
/// `.yourMusic` frame with no error once the first run's flow does not cover it, so no step may
/// have one. The runs are the same each time (fixed seeds).
@Suite struct PhoneRetryPathsTests {
    /// A small fixed random source (the same numbers on each machine).
    struct Dice {
        var x: UInt64
        init(_ seed: Int) { x = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
        mutating func roll(_ n: Int) -> Int {
            x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((x >> 33) % UInt64(n))
        }
    }

    /// The phone draws the Mac's setup screen (`PreviewScreen.of` in the skins, `.yourMusic`).
    static func drawsSetup(_ s: AppState) -> Bool {
        s.top.screen == .yourMusic && !s.top.error && (s.firstRun.startAt == nil || s.firstRun.exited)
    }

    static func step(_ s: AppState, _ dice: inout Dice) -> Action {
        let read = { (tracks: [Track]?) in Action.tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: tracks) }
        return switch dice.roll(14) {
        case 0, 1, 2: .select
        case 3: .menu
        case 4: .wheel(dice.roll(3) - 1)
        case 5: .authDone(token: s.top.token, ok: dice.roll(5) > 0)
        case 6, 7: read(nil)
        case 8: dice.roll(3) == 0 ? read(AlbumsFromAllTests.library) : .tick
        case 9: .playlistsRefreshed(dice.roll(2) == 0 ? nil : [])
        case 10: .offline(dice.roll(3) == 0)
        case 11: dice.roll(2) == 0 ? .play : .holdHome
        case 12: .restored(token: s.authAttempt, ok: dice.roll(2) == 0)
        default: .tick
        }
    }

    @Test func noPathFromTheFirstLaunchDrawsTheMacsSetup() {
        var cantReach = 0, retries = 0, done = 0
        for seed in 0..<100 {
            var dice = Dice(seed), now = 100.0, trail: [Action] = []
            var s = AppState(platform: .phone)
            s.service = .appleMusic
            send(&s, .libraryWords(.appleMusic), .launch, .restored(token: 1, ok: dice.roll(4) == 0), now: now)
            for _ in 0..<60 {
                now += [0.05, 0.3, 1, 4][dice.roll(4)]
                let action = Self.step(s, &dice), was = s.top
                send(&s, action, now: now)
                trail.append(action)
                if s.top.screen == .yourMusic && s.top.error && s.firstRun.exited { cantReach += 1 }
                if was.screen == .yourMusic && was.error && s.top.screen == .main && s.top.loading { retries += 1 }
                if s.setupDone { done += 1 }
                guard Self.drawsSetup(s) else { continue }
                Issue.record("seed \(seed): \(s.top) after \(trail.suffix(6))")
                return
            }
        }
        print("Phone retry paths: \(cantReach) steps on Can’t reach, \(retries) retries, \(done) steps after setup")
        // The paths do reach the screen, its retry, and the end of setup.
        #expect(cantReach > 300 && retries > 50 && done > 200)
    }
}
