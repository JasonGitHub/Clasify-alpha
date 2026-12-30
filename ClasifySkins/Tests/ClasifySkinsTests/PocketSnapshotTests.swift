import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Snapshot tests of the Pocket skin's main screens, drawn with ImageRenderer. They check
/// colors at known points of the mockup layout. When SNAPSHOT_DIR is set, they also save
/// each screen as a PNG there, so a person can compare it with the mockup. CI uploads them.
@Suite @MainActor struct PocketSnapshotTests {
    /// The rendered device and its pixels, read in points from the top left.
    struct Snapshot {
        let bitmap: NSBitmapImageRep
        static let scale = 2

        func rgb(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
            let color = bitmap.colorAt(x: x * Self.scale, y: y * Self.scale)?.usingColorSpace(.sRGB)
            let c = color ?? .clear
            return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
        }

        func isBlue(_ x: Int, _ y: Int) -> Bool { let c = rgb(x, y); return c.b > c.r + 60 && c.b > 150 }
        func isLight(_ x: Int, _ y: Int) -> Bool { let c = rgb(x, y); return min(c.r, c.g, c.b) > 180 }
        func isDark(_ x: Int, _ y: Int) -> Bool { let c = rgb(x, y); return max(c.r, c.g, c.b) < 120 }
    }

    // Points in the mockup layout: the device border 1, its padding 24.8, the bezel 6.6 (the
    // screen starts at 33 x 32.4), the header 19 with its line (the list starts at 51.4), and 9
    // rows of 22.9. Song lists have 5 two-line rows: 41.2 with no bar, 36.6 over the bar. The
    // bar shows only with Now Playing Bar on (card AK). The screen is 300 x 225, so its bottom is at 257.4.
    static let screenLeft = 33, screenTop = 32, listTop = 51, screenWidth = 300, screenBottom = 257

    static func rowCenter(_ index: Int, bar: Bool = false, songs: Bool = false) -> Int {
        let height = songs ? (bar ? 183.1 : 206) / 5 : 206 / 9
        return Int(51.4 + (Double(index) + 0.5) * height)
    }

    func render(
        _ state: AppState, _ name: String, pressed: ClickWheel.Zone? = nil, artwork: Artwork = .none, time: Double = 1
    ) throws -> Snapshot {
        let skin = PocketSkin(state: state, interactive: false, pressed: pressed)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, time)  // 1: the main menu's first cover, just faded in
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(PocketSkin.size.width) * Snapshot.scale)
        #expect(image.height == Int(PocketSkin.size.height) * Snapshot.scale)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-\(name).png"))
        }
        return Snapshot(bitmap: bitmap)
    }

    /// One flat color drawn by ImageRenderer and read back the same way as the snapshots.
    /// The color read back can differ a little from the hex value, so the tests compare against this.
    func reference(_ hex: UInt32) throws -> (r: Int, g: Int, b: Int) {
        let renderer = ImageRenderer(content: Color(hex: hex).frame(width: 10, height: 10))
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        return Snapshot(bitmap: NSBitmapImageRep(cgImage: image)).rgb(5, 5)
    }

    func near(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int)) -> Bool {
        abs(a.r - b.r) < 12 && abs(a.g - b.g) < 12 && abs(a.b - b.b) < 12
    }



    /// Build 308: the 3D front's picture of the main menu shows the loaded cover. It used to
    /// show SwiftUI's yellow box with a red "no" sign, because it cannot draw the AppKit cover.






    /// Card AM: a line that is too long is cut, not ended with "…", and its last 22 points fade.
    /// A line that fits is drawn as it is, with no mask.


    /// CLA-202: iOS layers have y down, so the same pan moves the cover to a higher y there.









    /// Round 10 card AI: the lines between two-line rows sit on the pixel grid, so they all have
    /// the same thickness, though the rows are 41.2 points tall. Read in pixels at 2x.




    /// Card AE.1 (change 129): a side cover's 1 point edge shows just outside its outer side,
    /// wide enough to see, and it does not cover the face.


    /// On the way in, a new copy of the main menu opens its doors over Cover Flow (CLA-63). Here
    /// it is drawn alone at fixed stages, so the gap between the doors is empty.

    /// #814: in a slide, Cover Flow's side covers past its right edge do not show over the
    /// screen next to it. Cover Flow one screen to the left, as a slide back starts (`Push`):
    /// nothing of it shows in the screen.


    /// CLA-220: on Apple Music, Cover Flow shows playlists among the albums, A to Z. A playlist
    /// shows its own cover, says "Playlist" under its name, and turns into its song panel.

    /// #1167 (Jason's OK 02:59 JST 12-23, Designer 3's numbers): the Mac's song panel is always 188
    /// high, 9 under the title bar and 9 over the bottom: a 44 point top bar and 6 whole rows of 24.
    /// The last row is never cut; 7 and more songs scroll by whole rows.

    /// #1167: with 20 songs and the last one selected (the reducer keeps it the 6th row), the Mac
    /// panel ends at 188 and its last row is whole: blue from 9 + 44 + 5 x 24 to 9 + 188.


    /// CLA-46: while the album loads, the panel shows with its top bar, and the loading
    /// message is inside it, not in place of Cover Flow.


    /// Card CI 397 A (CLA-173): Play on the covers flies the middle cover itself, with no turn,
    /// from its place in the strip to Now Playing's tilted cover. Saves mid-flight frames for MATCH.

    /// Card CI fix (Jason 21:45 JST 11-23): the flying cover carries its reflection the whole way.
    /// At leap 0 it is the strip's middle cover with its reflection, at 1 Now Playing's cover with
    /// its 46 point reflection and fade (CLA-228), so nothing pops at either end. Saves leap 0, 0.5 and 1.

    /// #805: MENU on Now Playing over the covers. While the middle cover flies back (not landed
    /// yet), Now Playing's time row and text do not show: it hides at once. The control, Now
    /// Playing over the covers once landed, shows the elapsed time at the same place.


    /// Card BN: Apple Music's main menu (7 rows), Playlists with Favorite Songs first, and
    /// Artists: one-line rows with no big letter.

    /// CLA-195: Spotify's main menu has Artists after Playlists. Its Artists screen (made from
    /// Liked Songs) has more rows than the screen: it scrolls to the selected row.


    /// Card AN.1 (CLA-43, 346): the 6th row, "Menu Bar: On", after Clicker (CLA-174: no Now Playing Bar row;
    /// CLA-219: no Album Art row).

    /// CLA-174: Settings' rows (8 since CLA-219) fit on one screen. At Log out the list does not move and shows no scroll bar.


    /// Round 8 card AA: a long title and artist are cut with a fade, not "…", and scroll once each
    /// in turn: the title first, then the artist. The playlist fits, so it stays still.




    /// The cover dropped out of memory, and is not loading yet: the same cover stays.

    /// Repeat One adds a filled badge at the loop's lower left; Repeat All leaves that spot clear.
    /// Shuffle shows both arrowheads on the right.

    /// The wider hit area of the shuffle and repeat icons does not change their size.
    /// A long list keeps a thumb that you can see, and it still reaches both ends of the track.

    /// A 4 x 4 image of one color, as a stand-in for a loaded album cover.
    static func solidImage(red: CGFloat, green: CGFloat, blue: CGFloat) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        return context?.makeImage()
    }


    /// CLA-264: the playing progress bar has a soft reflection under it, 9 tall: light blue under the fill, white under the
    /// empty track, fading out downward. #820: the volume bar too. Pictures at 0 %, 35 % and 100 %, Mac and iPhone.

    /// `Features.barsMatch` (#820; Jason's build OK 10:31 JST 12-14, the Mac too 10:43 JST): the
    /// volume bar, the scrub diamond and the Shuffle and Repeat knobs take the progress bar's fill,
    /// and each track the progress bar's reflection. Pictures of each bar, whole at 1x and the bar
    /// row at 8x, on the Mac and the Pro Max, for Designer 2's MATCH.

    /// CLA-266: the four Now Playing bars share one glass-tube track: grey lines at the top and bottom, near white above
    /// the middle, a little darker below it. Pictures of the volume bar, the scrub bar and the shuffle slider, Mac and iPhone.



    /// Round 14 card BA: the MENU hint lights the MENU label (151), and after 3 pulses its tip
    /// shows in the toast look, centered 16 points above the screen's bottom (139, 195).

    /// CLA-163, card CE look A (the default, Jason 16:23 JST 11-21): the menu bar hint also
    /// shows the dark device label "The menu bar icon shows or hides myPod", 16 points above the
    /// screen's bottom like a toast (15 on Now Playing). No wheel label lights.

    /// Changes 176 and 195: on Now Playing the play/pause label lights, and its tip takes the
    /// time bar's place, 15 points above the screen's bottom.


    /// Card BL v3: the black device has a charcoal body, the #2a2c2e bezel and a near black
    /// wheel with a dark center. The screen does not change.

    /// CLA-94: in the window's margins, no shadow reaches the top 5 pt, but the shadow still
    /// shows under the device.

    /// CLA-100: the device stays opaque through the color fade, and it keeps one drop shadow. In
    /// the middle of the fade no desktop shows through, and Black's shadow is as strong as before.

    /// About, card BF: one page with the capybara at the top, then the steel name and lines with
    /// the red heart. Card CC (changes 369, 370): 3 steps, each ending on a whole row in the 206 pt
    /// view. Step 0 shows the Version row whole, step 1 Status, step 2 the selected Licenses row
    /// whole, step 3 the 4 legal lines whole.

    /// CLA-141, card BF.2: at step 1 (card CC) an activated Mac's Status row is selected (blue) when it
    /// opens, and Activation shows one selected two-line row (changes 360-362).

    /// Card CX: on the phone, step 1 is the Report a Problem row, selected. #1312: in the new
    /// iPhone About (`PhoneAbout`) on a 206 pt view it is the 8th row from 46, and step 1 scrolls
    /// by whole rows (46) to show it whole: 160.3 to 183.2 pt down.

    /// Change 210: the capybara waves in the first second, then stands, then sleeps. Changes 209
    /// and 218: the glint crosses the signature. There is no tagline (Jason 22:05 JST 11-19).

    /// Change 213: the Licenses list has one row a license, the first selected. A license's text
    /// screen shows its name in bold, then gray text lines, and moves a line a step.

    /// CLA-258: under its lower edge the battery has a soft white light (in place of the grey
    /// shadow). On a dark ground the light shows below the frame, and nothing shows above it.

    /// CLA-273 (Jason's build OK 00:16 JST 12-14): the title bar's play and pause marks, a "tube bulging out of a
    /// hole", saved 8 times their size as `mark-8x-play.png` and `mark-8x-pause.png` on the title bar's lower grey.
    /// A dark blue rim, a light band across the middle, and the hole ring, light at the bottom.

    /// CLA-256 (Jason's build OK 19:06 JST 12-13): the redrawn battery in its six states, saved
    /// 8 times its size as `battery-8x-<state>.png` for the design check. The frame is grey in
    /// every state, charging shows the real level with the bolt (CLA-271), and the gradients are the spec's.

    /// Round 7 card Y: the battery sits at the right of the title bar, 7 points after the play
    /// mark. A Mac with no battery shows none, and the mark stays at the right edge.

    /// #834: the plug mark is one solid shape. The cord runs into the round body and the prongs
    /// start inside it, with no gap where they meet (before, the overlaps were holes). Saved at
    /// real size (1x, 2x) and 8x as `battery-plug-<level>-<scale>x.png` on the title bar grey, and
    /// in the Mac and iPhone title bars at 100 % and 70 %.

    /// Saves `view` at `scale` pixels per point, for the real-size pictures.
    private func save(_ view: some View, scale: CGFloat, _ name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }


    /// Card AK: a song list while a song plays: the 5 two-line rows are 41.2 points and fill the
    /// screen. #1186: no Now Playing Bar.

    /// The mockup states that the other tests do not draw. Each one must render at full size.

    /// Hello (card AT): the word writes itself in four looks; the center glows from 13 s, and
    /// the begin text shows at 14.9 s. `time` is seconds since Hello opened.

    /// The color pick (card AW): the rows on the left, the small device on the right, the
    /// fingertip dot and the turn hint before the first turn; after it, the new color and the glow.

    /// Card BQ, change 287: before the first turn, the fingertip dot shows on the wheel, the same
    /// on Silver and Black. At 0.8 s into its loop it is fully in at 10 o'clock: 83 points from
    /// the wheel's center (183, 433.5) at -60°. It is hidden at 0.3 s, and gone after a turn.

    /// Card BM, changes 257 and 264: Pick Your Music has the two services on the left and the
    /// big logo tile of the selected one on the right, in place of the small device. Spotify's
    /// tile has its green marks; Apple Music's tile is dark with a white note and no green.

    /// CLA-179, card CR: On This Mac is the third row of Pick Your Music, with its tile (A.1):
    /// a blue screen with a white note. With no song, "No songs yet" shows the same tile, its
    /// two rows and the footnote.

    /// The Mac App Store version (`Platform.macStore`): Pick Your Music has Apple Music and On This
    /// Mac only; Settings has no Sign in, Sign out or Spotify; About has Report a Problem.

    /// Card CR, part (b): a missing song's row is gray, also selected, and its toast shows. A
    /// library with every file missing shows "Your music is on a drive".

    /// Card AW.1, change 236: after a turn, Pick Your Color shows no light on the wheel's rim.
    /// Only the center glows.

    /// Card AX: the login screens are split like the color pick. A headline and a line sit over
    /// the rows, which start 77 points under the title bar. "You’re in" shows the green check.

    /// Card BW, 319 to 327: the same split screen as AX and BB. The rows start at the same
    /// place (the first one selected), 323 has none, and its mark is the green check.

    /// Card BI v2: the warning (233) and the end (234) are split setup screens with two rows,
    /// the first selected. The small device shows a blue download arrow, or the gray cross.
    /// The grey BETA pill (279) shows on song lists of a beta only.
}
