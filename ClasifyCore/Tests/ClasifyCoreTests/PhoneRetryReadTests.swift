import Testing

@testable import ClasifyCore

/// #1264: the iPhone's "Can’t reach Apple Music" after the first run, a Center press (the
/// retry), and this time the read works. These tests write down, step by step, which screen the
/// phone is on and when it reaches the main menu without another Center press. The skins test
/// `PhoneRetryNoSetupTests` checks what each of these screens draws.
@Suite struct PhoneRetryReadTests {
    func send(_ s: inout AppState, _ action: Action, at now: Double) {
        _ = reduce(&s, action, Dependencies(now: { now }, random: { _ in 0 }))
    }

    /// A small library: 30 songs in 6 albums (made-up names).
    let songs: [Track] = (0..<30).map { i in
        Track(id: "t\(i)", title: "Song \(i)", artist: "Artist \(i % 6)", duration: 200, coverID: "c\(i % 6)",
              album: Album(id: "applemusic:album:\(i % 6)", name: "Album \(i % 6)", artist: "Artist \(i % 6)"))
    }
    let lists = [Playlist(id: "p1", name: "List 1", tracks: [], trackCount: 3),
                 Playlist(id: "p2", name: "List 2", tracks: [], trackCount: 4)]

    /// The phone on "Can’t reach Apple Music" (as `FirstRunTests`). `listsFailed`: the playlist
    /// read failed too before the error screen (the Simulator with no Apple Music); otherwise
    /// it has not answered yet.
    func cantReach(listsFailed: Bool) -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic), at: 100)
        send(&s, .launch, at: 100)
        send(&s, .restored(token: 1, ok: false), at: 100)
        send(&s, .select, at: 101)
        send(&s, .authDone(token: s.top.token, ok: true), at: 103)
        send(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: nil), at: 105)
        if listsFailed { send(&s, .playlistsRefreshed(nil), at: 105.5) }
        send(&s, .tick, at: 107.95)
        return s
    }

    /// One step's screen, in words: "yourMusic loading", "yourMusic all set", "main", ...
    func look(_ s: AppState) -> String {
        let f = s.top
        if f.screen == .yourMusic {
            return f.error ? "yourMusic error" : f.loading ? "yourMusic loading" : s.setupDone ? "yourMusic all set" : "yourMusic"
        }
        return "\(f.screen)"
    }

    /// Center at 120, the songs come at 121 (and the lists at `listsAt`), then a tick each 0.25 s
    /// to 130 with no other press. Gives each step's look and time where the look changed.
    func run(listsFailed: Bool, listsAt: Double? = nil) -> (steps: [(Double, String)], end: AppState) {
        var s = cantReach(listsFailed: listsFailed)
        var steps: [(Double, String)] = [(119, look(s))]
        func note(_ t: Double) { if steps.last?.1 != look(s) { steps.append((t, look(s))) } }
        send(&s, .select, at: 120); note(120)
        send(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: songs), at: 121); note(121)
        var t = 121.25
        while t <= 130 {
            if let listsAt, t == listsAt { send(&s, .playlistsRefreshed(lists), at: t); note(t) }
            send(&s, .tick, at: t); note(t)
            t += 0.25
        }
        print("Phone retry read works (lists \(listsFailed ? "failed before" : "at \(listsAt.map { "\($0)" } ?? "never")")): "
              + steps.map { "\($0.0) \($0.1)" }.joined(separator: ", "))
        return (steps, s)
    }

    @Test func theStartIsTheCantReachScreen() {
        for failed in [true, false] {
            let s = cantReach(listsFailed: failed)
            #expect(look(s) == "yourMusic error" && s.firstRun.exited, "\(failed): \(look(s))")
        }
    }

    /// The lists failed before: the songs end the read, "You’re all set" shows for its beat
    /// (1.5 s plus the pace of 30 songs), then the main menu, with no Center press.
    @Test func listsFailedBeforeTheReadEndsAndTheMenuComesByItself() {
        let run = run(listsFailed: true)
        #expect(run.steps.map(\.1) == ["yourMusic error", "yourMusic loading", "yourMusic all set", "main"])
        let allSet = run.steps.first { $0.1 == "yourMusic all set" }?.0
        let main = run.steps.first { $0.1 == "main" }?.0
        #expect(allSet == 121)
        // allSetTime(30 songs) = 1.5 + 10/80 = 1.625 s: the first tick at or after 122.625.
        #expect(main == 122.75, "main at \(String(describing: main))")
    }

    /// The lists come after the songs: "Getting your music" waits for them, their names fill
    /// in, then "You’re all set" for its beat, then the main menu, with no Center press.
    @Test func listsAfterTheSongsHoldTheReadThenTheMenuComesByItself() {
        let run = run(listsFailed: false, listsAt: 122)
        #expect(run.steps.map(\.1) == ["yourMusic error", "yourMusic loading", "yourMusic all set", "main"])
        #expect(run.end.top.screen == .main)
        let allSet = run.steps.first { $0.1 == "yourMusic all set" }?.0 ?? 0
        #expect(allSet >= 122, "all set at \(allSet), before the lists came")
    }

    /// The lists never come: the phone stays on "Getting your music".
    @Test func listsThatNeverComeHoldGettingYourMusic() {
        let run = run(listsFailed: false)
        #expect(run.steps.map(\.1) == ["yourMusic error", "yourMusic loading"])
    }
}
