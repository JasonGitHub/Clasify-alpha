import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The phone draws the 300 unit screen scaled (`PhoneLook.scale`), so its covers take more
/// pixels than the Mac's. Covers follow their drawn pixels; the Mac keeps what it did.
@Suite @MainActor struct CoverSizeTests {
    /// A Pro Max: 440 x 0.889 / 300 points a unit, at 3 pixels a point.
    static let proMax = PocketMeasures(pointsPerUnit: 440 * PhoneLook.screenShare / 300)

    @Test func coverPixelsAreUnitsTimesPointsTimesTheDisplayScale() {
        #expect(PocketMeasures().pointsPerUnit == 1)
        #expect(PocketMeasures().coverPixels(126.6, displayScale: 2) == 253.2)
        #expect(PocketMeasures().coverPixels(126.6, displayScale: 0) == 126.6)  // no display yet: 1
        #expect(abs(Self.proMax.coverPixels(150, displayScale: 3) - 586.8) < 0.1)
    }

    @Test func theMacKeepsItsCovers() {
        let m = PocketMeasures()
        // Now Playing: 253 px, the default cover only, as before.
        #expect(CoverSize.ids(small: "s", large: "l", pixels: m.coverPixels(m.nowCoverSide, displayScale: 2)) == ["s"])
        // The main menu: 500 px, the default cover stands in until the large one loads, as before.
        #expect(CoverSize.smallStandsIn(m.coverPixels(m.artSide, displayScale: 2)))
    }

    @Test func thePhoneAsksForTheLargeCover() {
        let m = Self.proMax
        // Now Playing: 587 px, the large cover first; the default one stands in (under 2x).
        #expect(CoverSize.ids(small: "s", large: "l", pixels: m.coverPixels(150, displayScale: 3)) == ["l", "s"])
        // Over twice the default cover: only the large one.
        #expect(CoverSize.ids(small: "s", large: "l", pixels: 601) == ["l"])
        #expect(!CoverSize.smallStandsIn(m.coverPixels(PocketMeasures.phone.artSide, displayScale: 3)))
        // No large cover: the default one, whatever the size. No cover: none.
        #expect(CoverSize.ids(small: "s", large: nil, pixels: 1000) == ["s"])
        #expect(CoverSize.ids(small: nil, large: nil, pixels: 1000).isEmpty)
    }

    /// Build 13 (Jason 17:36 JST 12-12): Cover Flow's covers looked soft on a Pro Max. Its
    /// 144 unit cover is 563 px there, so it takes the large cover; the default one stands in
    /// while it loads. The Mac's 120 point cover at 2x is 240 px: the default one, as before.
    /// #828: Cover Flow's cover grew to 161.3 units on the phone, which is 631 px on a Pro Max,
    /// over the 600 px limit. Covers are still picked by the old 144 side (563 px), so the
    /// default cover still stands in there while the large one loads.
    @Test func theBiggerCoverFlowStillLetsTheDefaultCoverStandInOnAProMax() {
        let phone = PocketMeasures.phone
        #expect(phone.flowSide == 161.3)
        #expect(!CoverSize.smallStandsIn(Self.proMax.coverPixels(phone.flowSide, displayScale: 3)))
        let pixels = Self.proMax.coverPixels(phone.flowPixelSide, displayScale: 3)
        #expect(pixels > 300 && CoverSize.smallStandsIn(pixels))
        #expect(CoverSize.ids(small: "s", large: "l", pixels: pixels) == ["l", "s"])
    }

    @Test func coverFlowTakesTheLargeCoverOnThePhoneOnly() {
        let small = PocketSnapshotTests.solidImage(red: 1, green: 0, blue: 0)!
        let large = PocketSnapshotTests.solidImage(red: 0, green: 0, blue: 1)!
        func artwork(loaded: Set<String>) -> Artwork {
            Artwork { id in loaded.contains(id) ? (id == "l" ? large : small) : nil }
        }
        let covers = ["a": "s"], larges = ["a": "l"]
        let phone = Self.proMax.coverPixels(PocketMeasures.phone.flowPixelSide, displayScale: 3)  // #828
        #expect(phone > 300 && CoverSize.smallStandsIn(phone))
        #expect(CoverSize.album("a", small: covers, large: larges, pixels: phone, in: artwork(loaded: ["s", "l"])) === large)
        #expect(CoverSize.album("a", small: covers, large: larges, pixels: phone, in: artwork(loaded: ["s"])) === small)
        let mac = PocketMeasures().coverPixels(PocketMeasures().flowSide, displayScale: 2)
        #expect(mac == 240)
        #expect(CoverSize.album("a", small: covers, large: larges, pixels: mac, in: artwork(loaded: ["s", "l"])) === small)
        // An album with no large cover keeps its default one.
        #expect(CoverSize.album("a", small: covers, large: [:], pixels: phone, in: artwork(loaded: ["s", "l"])) === small)
    }

    @Test func theMainMenuWaitsForTheLargeCoverWhenTheSmallOneMayNotStandIn() {
        let track = ClasifyCore.Track(id: "t", title: "", artist: "", duration: 1, coverID: "small", largeCoverID: "large")
        func pick(loaded: Bool, at: Double = 50) -> String? {
            MainArt.coverID(for: track, turnStart: 10, smallStandsIn: false, loaded: { _ in loaded }, loadedAt: { _ in at })
        }
        #expect(pick(loaded: false) == nil)  // waits; the cover before it stands in
        #expect(pick(loaded: true) == "large")  // at once, also when it loaded during the turn
        let none = ClasifyCore.Track(id: "t", title: "", artist: "", duration: 1, coverID: "small")
        #expect(MainArt.coverID(for: none, turnStart: 10, smallStandsIn: false, loaded: { _ in false }, loadedAt: { _ in nil }) == "small")
        // The panel waits for the same cover.
        #expect(MainArt.firstCoverID(for: track, smallStandsIn: false) == "large")
        #expect(MainArt.firstCoverID(for: track, smallStandsIn: true) == "small")
        #expect(MainArt.firstCoverID(for: none, smallStandsIn: false) == "small")
    }

    /// Offline main menu (Jason 16:40 JST 12-18): the phone keeps on disk the cover that its
    /// main menu asks (`OfflineCovers.mainArtID` with no stand-in). This ties the two: on a Pro
    /// Max and an SE the default cover may not stand in there, and the panel asks that same ID.
    /// A later size change that lets it stand in fails here, so the disk fetch is looked at too.
    @Test func thePhoneMainMenuAsksTheCoverThatIsKeptOnDisk() {
        let track = ClasifyCore.Track(id: "t", title: "", artist: "", duration: 1, coverID: "small", largeCoverID: "large")
        for (width, scale) in [(440.0, 3.0), (375.0, 2.0)] {  // Pro Max, SE
            var m = PocketMeasures.phone
            m.pointsPerUnit = width * PhoneLook.screenShare / 300
            let standsIn = CoverSize.smallStandsIn(m.coverPixels(m.artSide, displayScale: scale))
            #expect(!standsIn, "width \(width)")
            #expect(MainArt.firstCoverID(for: track, smallStandsIn: standsIn) == OfflineCovers.mainArtID(track, smallStandsIn: false))
            #expect(MainArt.coverID(for: track, turnStart: 0, smallStandsIn: standsIn, loaded: { _ in true }, loadedAt: { _ in 0 })
                    == OfflineCovers.mainArtID(track, smallStandsIn: false))
        }
    }

    @Test func nowPlayingTextCarriesTheLargeCover() {
        var s = sampleState()
        s.library[0].tracks[0].coverID = "s"
        s.library[0].tracks[0].largeCoverID = "l"
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "spotify:track:1")
        #expect(Labels.now(in: s)?.coverID == "s")
        #expect(Labels.now(in: s)?.largeCoverID == "l")
    }

    @Test func theRowLineIsUnchangedOnTheMac() {
        // Bottom on a pixel, and half a pixel past it, at 2x: 1 point high, moved up by the rest.
        let on = RowDivider.place(bottom: 100, rowHeight: 36.6, displayScale: 2, pointsPerUnit: 1)
        #expect(on.height == 1 && on.top == 36.6 - 1)
        let off = RowDivider.place(bottom: 100.25, rowHeight: 36.6, displayScale: 2, pointsPerUnit: 1)
        #expect(off.height == 1 && off.top == 36.6 - 1 - 0.25)
    }

    @Test func theRowLineIsWholePixelsOnThePhone() {
        let unit = Self.proMax.pointsPerUnit  // 1.304 points, 3.91 pixels
        let line = RowDivider.place(bottom: 500.2, rowHeight: 29.5, displayScale: 3, pointsPerUnit: unit)
        #expect(abs(line.height * unit * 3 - 3) < 1e-9)  // 3 whole pixels
        // Its bottom, in global points, falls on a pixel.
        let bottomGlobal = 500.2 - (29.5 - line.top - line.height) * unit
        #expect(abs((bottomGlobal * 3).rounded() - bottomGlobal * 3) < 1e-6)
    }
}
