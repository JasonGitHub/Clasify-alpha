import Foundation

/// Tech debt row 1 (12-26): moved unchanged from `State.swift`. The device look and the small screens: body, color, dim, Search and On This Mac.
extension AppState {
    /// CLA-196 color rule (Jason 01:22-01:23 JST 12-04): a Body change keeps the device's one
    /// color. A Nano-only color (Pink, Blue, Green, Red) turns the Classic Black, and the old color
    /// is not remembered: back on the Nano it is Black.
    public mutating func setBody(_ new: DeviceBody) {
        guard new != body else { return }
        if body == .nano { deviceColor = nanoColor.onClassic }
        nanoColor = deviceColor
        body = new
    }

    /// The body that shows: the setting with `bodyOn`, else the classic.
    public var shownBody: DeviceBody {
        guard bodyOn else { return .classic }
        // On Pick Your myPod the selected row's body shows, so a turn tries it on at once.
        guard top.screen == .pickBody, DeviceBody.allCases.indices.contains(top.sel) else { return body }
        return DeviceBody.allCases[top.sel]
    }

    /// The shown body's color setting; a color that is not the body's gives its first. With the
    /// flag on, a set color is the device's one color, so both bodies' values follow it.
    public var color: DeviceColor {
        get {
            // The one color comes from the saved body; on Pick Your myPod the other body tries it on.
            let one = bodyOn && body == .nano ? nanoColor : deviceColor
            let c = shownBody == .nano ? one : one.onClassic
            return shownBody.colors.contains(c) ? c : shownBody.colors[0]
        }
        set {
            guard shownBody.colors.contains(newValue) else { return }
            if shownBody == .nano {
                (nanoColor, deviceColor) = (newValue, newValue.onClassic)
            } else {
                deviceColor = newValue
                if bodyOn { nanoColor = newValue }  // flag off: as before, the nano's value stays
            }
        }
    }

    /// The color the device shows: on the color pick (card AW), the selected row's color, so a
    /// turn tries it on at once; else the setting.
    public var shownColor: DeviceColor {
        let colors = shownBody.colors
        guard top.screen == .color, colors.indices.contains(top.sel) else { return color }
        return colors[top.sel]
    }

    /// CLA-360: the factor the skin draws the whole screen at (`brightness` 0 = 0.40, 100 = 1).
    public var screenDim: Double { 0.40 + 0.60 * Double(clamp(brightness, 0, 100)) / 100 }

    /// What is typed on Search. `searchResults` follows it and the library (the reducer computes
    /// it in one place). `searchPicked`: a row is selected; until the wheel or Return, none is,
    /// and `Frame.sel` stays 0.
    public var searchQuery: String {
        get { searchBox.value.query }
        set { searchBox.value.query = newValue }
    }

    public var searchResults: [Search.Result] {
        get { searchBox.value.results }
        set { searchBox.value.results = newValue }
    }

    public var searchPicked: Bool {
        get { searchBox.value.picked }
        set { searchBox.value.picked = newValue }
    }

    /// CLA-183: the library's names for Search, made when it opens and when library data
    /// arrives while it is open (`Search.Index`), so each key is fast. nil while it is closed.
    public var searchIndex: Search.Index? {
        get { searchBox.value.index }
        set { searchBox.value.index = newValue }
    }

    /// Card CR: On This Mac read the whole library, and it has no song that can play: no song,
    /// or only songs whose files are missing (`localOnDrive`).
    public var localEmpty: Bool {
        service == .local && loadedTracks.contains(Playlist.libraryID)
            && tracks(in: Playlist.libraryID).allSatisfy(\.missing)
    }

    /// Card CR: the library has songs, but no file of them is on this Mac now. Most often the
    /// library is on a drive that is not connected: "Your music is on a drive".
    public var localOnDrive: Bool { localEmpty && !tracks(in: Playlist.libraryID).isEmpty }
}
