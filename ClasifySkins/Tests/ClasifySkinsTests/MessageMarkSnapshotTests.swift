import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-372 (Jason "ok, build this" 01:49 JST 12-18; Designer 2's message-screens-build-spec.md):
/// on the iPhone, a screen with no list shows a grey mark and one line. The Mac keeps its title and
/// help line. Real-size pictures (2x and 1x; SE and Pro Max; White, Blue and dark) for Designer 2's
/// MATCH: `phone-<phone>-cla372-<case>-<glass>.png` (`-1x` for 1x).
extension PocketSnapshotTests {
    /// The spec's table: each case's screens, with an empty library.
    static let messageCases: [(name: String, stack: [Screen], error: Bool)] = [
        ("songs", [.main, .tracks(playlist: Playlist.songsID)], false),
        ("playlist", [.main, .playlists, .tracks(playlist: "applemusic:playlist:p.empty")], false),
        ("album", [.main, .albums, .tracks(playlist: "applemusic:album:9")], false),
        ("artists", [.main, .artists], false),
        ("albums", [.main, .albums], false),
        ("error", [.main, .tracks(playlist: Playlist.songsID)], true),
        ("error-half", [.main, .artists], true),
    ]

    /// The phone's library with nothing in it, on `stack` (the top frame failed with `error`).
    func emptyPhone(_ stack: [Screen], error: Bool = false, platform: Platform = .phone) -> AppState {
        var s = platform == .phone ? phoneLibrary() : sampleState(platform: platform)
        s.service = .appleMusic; s.words = .appleMusic
        s.library = []
        s.artists = []
        s.stack = stack.map { Frame(screen: $0) }
        s.stack[s.stack.count - 1].error = error
        return s
    }

    /// The marks and lines of the spec's table; Cover Flow, the song panel and loading keep the
    /// built message (no mark).
    @Test func eachEmptyOrFailedScreenHasItsMarkAndLine() throws {
        let want: [String: Labels.Mark] = [
            "songs": .init(kind: .note, line: "No Songs"),
            "playlist": .init(kind: .note, line: "No Songs"),
            "album": .init(kind: .note, line: "No Songs"),
            "artists": .init(kind: .note, line: "No Artists"),
            "albums": .init(kind: .note, line: "No Albums"),
            "error": .init(kind: .cloud, line: "Can’t reach Apple Music", halfLine: "Can’t reach\nApple Music"),
            "error-half": .init(kind: .cloud, line: "Can’t reach Apple Music", halfLine: "Can’t reach\nApple Music"),
        ]
        for c in Self.messageCases {
            let s = emptyPhone(c.stack, error: c.error)
            let message = try #require(Labels.message(for: s.top, in: s), "\(c.name)")
            #expect(message.mark == want[c.name], "\(c.name)")
        }
        let flow = emptyPhone([.main, .coverFlow])
        #expect(Labels.message(for: flow.top, in: flow)?.title == "No albums")
        #expect(Labels.message(for: flow.top, in: flow)?.mark == nil)
        let flowError = emptyPhone([.main, .coverFlow], error: true)
        #expect(Labels.message(for: flowError.top, in: flowError)?.mark == nil)
        let panel = emptyPhone([.main, .coverFlow, .albumPanel(album: "applemusic:album:9")])
        #expect(Labels.message(for: panel.top, in: panel)?.mark == nil)
        var loading = emptyPhone([.main, .artists])
        loading.stack[1].loading = true
        #expect(Labels.message(for: loading.top, in: loading) == .init(title: "Loading…", spinner: true))
        // The words the Mac shows stay as they were.
        let artists = emptyPhone([.main, .artists])
        #expect(Labels.message(for: artists.top, in: artists)?.title == "No artists")
        #expect(Labels.message(for: artists.top, in: artists)?.body == "Add songs to your library in Apple Music. Press MENU to go back.")
    }

    /// The column as the mock's CSS: the glyph's top at its place in the box, the line's ink inside
    /// its 16 point line box 24 (half: 18) points under the box, the whole column centered. Drawn
    /// alone at 4x in a 300 x 300 (half: 150 x 300) frame on white.
    @Test func theMarkAndTheLineSitWhereTheMockPutsThem() throws {
        let cases: [(Labels.Mark, Bool)] = [
            (.init(kind: .note, line: "No Songs"), false),
            (.init(kind: .note, line: "No Artists"), true),
            (.init(kind: .cloud, line: "Can’t reach Apple Music", halfLine: "Can’t reach\nApple Music"), false),
            (.init(kind: .cloud, line: "Can’t reach Apple Music", halfLine: "Can’t reach\nApple Music"), true),
        ]
        let scale = 4.0
        for (mark, half) in cases {
            let view = MessageMarkView(mark: mark, half: half, label: "")
            let width: CGFloat = half ? 150 : 300
            let renderer = ImageRenderer(content: view.frame(width: width, height: 300).background(Color.white))
            renderer.scale = scale
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            func color(_ x: Int, _ y: Int) -> (Int, Int, Int) {
                let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .white
                return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
            }
            var markTop: Int?, inkTop: Int?, inkBottom: Int?
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide {
                    let (r, g, b) = color(x, y)
                    if markTop == nil, r + g + b < 720 { markTop = y }  // the mark comes first, edge pixels too
                    if r < 90 && g < 90 && b < 90 {
                        inkTop = inkTop ?? y
                        inkBottom = y
                    }
                }
            }
            let lines = CGFloat((half ? (mark.halfLine ?? mark.line) : mark.line).split(separator: "\n").count)
            let sample = MessageMarkView(mark: mark, half: half, label: "")
            let box = sample.box
            let column = box.height + sample.gap + 16 * lines
            let top = (300 - column) / 2
            let fit = MessageMarkShape(kind: mark.kind).fit(in: box)
            let glyphTop: CGFloat = mark.kind == .note ? 1.9 : 0.5  // the note's beam; the cloud's slash cap (0.85 − 0.35)
            let wantMark = (top + fit.ty + glyphTop * fit.scale) * scale
            let name = "\(mark.kind) half \(half)"
            let got = try #require(markTop, "\(name): no mark")
            #expect(abs(CGFloat(got) - wantMark) <= scale, "\(name): mark top \(got) px, want \(wantMark)")
            let lineTop = (top + box.height + sample.gap) * scale
            let lineBottom = lineTop + 16 * lines * scale
            let (it, ib) = (try #require(inkTop, "\(name): no line"), try #require(inkBottom, "\(name): no line"))
            #expect(CGFloat(it) >= lineTop && CGFloat(ib) <= lineBottom, "\(name): ink \(it)-\(ib) px outside \(lineTop)-\(lineBottom)")
            // The cap top sits as CSS puts it: half-leading + ascent − cap height under the box top.
            let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 13, nil)
            let capTop = (16 - MessageMarkView.naturalLineHeight) / 2 + CTFontGetAscent(font) - CTFontGetCapHeight(font)
            #expect(abs(CGFloat(it) - (lineTop + capTop * scale)) <= 1.5 * scale, "\(name): cap top \(it), want \(lineTop + capTop * scale)")
        }
    }

    /// On the Mac the same empty screen keeps the title and help line: no mark color on the screen.
    @Test func theMacKeepsItsMessageScreens() throws {
        #expect(!Features(.mac).messageMarks && !Features(.macStore).messageMarks && Features(.phone).messageMarks)
        let s = emptyPhone([.main, .tracks(playlist: Playlist.songsID)], platform: .mac)
        let shot = try render(s, "cla372-mac-songs")
        var marked = 0
        for y in Self.listTop..<Self.screenBottom {
            for x in Self.screenLeft..<(Self.screenLeft + Self.screenWidth) {
                let c = shot.rgb(x, y)
                if c.b - c.r > 30 && c.b < 200 && c.r > 120 { marked += 1 }
            }
        }
        #expect(marked == 0, "the Mac shows mark pixels")
    }

    /// Designer 2's MATCH: every row of the spec's table, Pro Max and SE, White and Dark, and
    /// Stay On's dimmed screen; 2x and 1x.
    @Test func messageMarkPicturesForTheDesignCheck() throws {
        for phone in Self.phones where phone.name != "16" {
            for c in Self.messageCases {
                for glass in [ScreenGlass.white, .dark] {
                    var s = emptyPhone(c.stack, error: c.error)
                    s.phoneLook = glass
                    for scale in [2, 1] {
                        _ = try renderDark(s, phone, "cla372-\(c.name)-\(glass.rawValue.lowercased())", artwork: .none, scale: scale)
                    }
                }
                var dark = emptyPhone(c.stack, error: c.error)
                dark.keepScreenOn = true
                dark.backlightDark = true
                _ = try renderDark(dark, phone, "cla372-\(c.name)-stay-on", artwork: .none)
            }
        }
    }
}
