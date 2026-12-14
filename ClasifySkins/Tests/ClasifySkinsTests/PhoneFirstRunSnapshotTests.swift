import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Pictures of the iPhone's first run, for Designer 2: Pro Max, Screen White, at 2x. The
/// PNGs go to `SNAPSHOT_DIR` as `phone-pro-max-firstrun-<n>-<step>.png`. Tests only: no
/// product change.
extension PocketSnapshotTests {
    @Test func thePhoneFirstRunOnTheProMax() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        func white(_ s: inout AppState) { s.screenGlass = .white }

        // 1. Hello, the word fully written (the glass look and its words), and 1b the first look.
        var hello = AppState(platform: .phone)
        white(&hello)
        hello.service = .appleMusic; hello.words = .appleMusic
        hello.stack = [Frame(screen: .hello)]
        try renderPhone(hello, phone, "firstrun-1-hello", time: 16)
        try renderPhone(hello, phone, "firstrun-1b-hello-first-look", time: 2.6)

        // 2. Hello pressed: the login starts over Hello (the system asks for access).
        var pressed = hello
        let env = Dependencies(now: { 16 }, random: { _ in 0 })
        _ = reduce(&pressed, .select, env)
        #expect(pressed.top.screen == .hello)
        try renderPhone(pressed, phone, "firstrun-2-hello-pressed", time: 16)

        // 3. Your Music while it reads: a few playlist names, the bar part way.
        var music = AppState(platform: .phone)
        white(&music)
        music.service = .appleMusic; music.words = .appleMusic
        music.library = ["Road Trip", "Morning Run", "Sunday Jazz", "Focus"].enumerated().map {
            Playlist(id: "applemusic:playlist:\($0.offset)", name: $0.element, tracks: [])
        }
        music.stack = [Frame(screen: .yourMusic, loading: true, token: 1)]
        music.namesAt = 1
        music.readDone = 620; music.readTotal = 1240; music.readAlbums = 84
        try renderPhone(music, phone, "firstrun-3-your-music-loading", time: 10)

        // 4. "You’re all set".
        var allSet = music
        allSet.stack = [Frame(screen: .yourMusic, token: 1)]
        allSet.setupDone = true
        try renderPhone(allSet, phone, "firstrun-4-your-music-all-set", time: 10)

        // 5. The main menu with the Play hint's words.
        var lib = phoneLibrary()
        white(&lib)
        var main = lib
        main.current = nil; main.isPlaying = false; main.t = 0
        main.stack = [Frame(screen: .main)]
        main.hint = .tourPlay; main.hintAt = -7; main.hintTip = true
        try renderPhone(main, phone, "firstrun-5-main-play-hint", time: 1)

        // 6. Now Playing with the Next hint's words, and 7. with the MENU hint's words.
        var now = lib
        now.stack = [Frame(screen: .main), Frame(screen: .now)]
        now.nowMode = .volume
        now.hint = .tourNext; now.hintAt = -7; now.hintTip = true
        try renderPhone(now, phone, "firstrun-6-now-next-hint", time: 1)
        now.hint = .tourMenu
        try renderPhone(now, phone, "firstrun-7-now-menu-hint", time: 1)

        // 8. Access is off (after Don't Allow).
        var off = AppState(platform: .phone)
        white(&off)
        off.service = .appleMusic; off.words = .appleMusic
        off.stack = [Frame(screen: .accessOff)]
        try renderPhone(off, phone, "firstrun-8-access-off", time: 10)
    }
}
