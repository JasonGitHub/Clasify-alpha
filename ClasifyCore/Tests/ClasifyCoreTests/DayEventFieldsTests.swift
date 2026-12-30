import Foundation
import Testing
@testable import ClasifyCore

/// The whole of `day_active` and `song_cut`: every field name with its value, from a day driven
/// through `reduce`. A renamed, lost or new field fails here (`app_closed` is in `AppClosedTests`).
extension DayActiveTests {
    /// A morning with one song, a 3D turn, a menu bar click, some input and a window on the main screen.
    func fullDay() -> AppState {
        var s = playing()
        (s.bodyOn, s.body, s.shuffle, s.repeatMode) = (true, .nano, true, .all)
        (s.clicker, s.menuBar) = (true, false)
        let gen = s.playGen, spot = WindowSpot(area: 2, mainScreen: true, screens: 2, width: 1512, height: 982, display: 1)
        _ = events(&s, .window(spot), .view3D(.turn, open: true), now: at(10))
        _ = events(&s, .position(1, generation: gen), now: at(10))
        _ = events(&s, .position(4, generation: gen), now: at(10) + 3)
        _ = events(&s, .view3D(.turn, open: false), .menuBarClick(shown: true), now: at(10) + 3)
        _ = events(&s, .inputUsed(.wheelTrackpad), .inputUsed(.wheelTrackpad), .inputUsed(.turn3DDrag), now: at(10) + 3)
        _ = events(&s, .window(spot), now: at(10) + 6)
        return s
    }

    @Test func dayActiveHasExactlyTheseFields() {
        var s = fullDay()
        let sent = events(&s, .willQuit(openSeconds: 60), now: at(10) + 6)
        #expect(sent.map(\.name) == ["day_active"])
        #expect(sent.first?.properties == [
            "day": .number(20261119), "weekday": .number(5), "service": .text("spotify"),
            "color": .text("black"), "body": .text("nano"), "album_art": .text("all"),
            "clicker": .flag(true), "menu_bar": .flag(false),
            "songs": .number(1), "songs_shuffle": .number(1), "songs_repeat": .number(1), "songs_cut": .number(0),
            "minutes": .decimal(0.05), "minutes_night": .decimal(0), "minutes_morning": .decimal(0),
            "minutes_work": .decimal(0.05), "minutes_evening": .decimal(0),
            "outside_songs": .number(0), "outside_minutes": .decimal(0), "menu_bar_clicks": .number(1),
            "used_coverFlow": .flag(false), "used_aboutFlip": .flag(false), "used_takeApart": .flag(false),
            "used_settings": .flag(false), "used_turn3D": .flag(true),
            "seconds_3d": .decimal(3), "seconds_apart": .decimal(0), "seconds_about_flip": .decimal(0),
            "wheel_trackpad": .number(2), "wheel_mouse": .number(0), "wheel_drag": .number(0), "wheel_keys": .number(0),
            "turn3d_trackpad": .number(0), "turn3d_drag": .number(1),
            "minutes_visible": .decimal(0.1), "spot": .text("top_right"), "main_screen": .flag(true),
            "screen_width": .number(1512), "screen_height": .number(982), "screens": .number(2),
        ])
    }

    @Test func songCutHasExactlyTheseFields() {
        var s = started()
        s.library = [Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: [Track(id: "l0", title: "A", artist: "B", duration: 180.4)])]
        let sent = events(&s, .trackChanged("l1", playing: true, generation: s.playGen), now: at(10) + 2)
        #expect(sent.map(\.name) == ["song_cut"])
        #expect(sent.first?.properties == ["pos_s": .number(2), "len_s": .number(180), "service": .text("spotify")])
    }
}
