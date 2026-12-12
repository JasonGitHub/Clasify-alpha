import ClasifyCore
import Foundation
import ImageIO
import SwiftUI

/// CLA-224: what the iPhone's lock screen card shows. The app sends it to the Live Activity, so
/// it stays small: ActivityKit refuses a state over 4 KB. The cover is a small JPEG thumbnail,
/// held in memory only, never written to disk.
public struct LockCardContent: Codable, Hashable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    /// "3 of 12": the song's place in its list, from 1. No line when `count` is 0.
    public var position: Int
    public var count: Int
    public var playing: Bool
    /// The song's time in seconds at `at`, and its length.
    public var elapsed: Double
    public var duration: Double
    public var at: Date
    /// A JPEG that fits the budget (`coverFits`), or nil for the notes placeholder.
    public var cover: Data?

    /// The cover's budget: at most 2000 bytes, and at most 2800 bytes as JSON writes it
    /// (`coverFits`). The three texts take at most 480, and the rest of the state about 150.
    public static let maxCoverBytes = 2000
    static let maxCoverJSONBytes = 2800

    /// JSON writes `Data` as base64 (4 bytes for 3) and escapes each "/" in it as "\/".
    static func coverFits(_ data: Data) -> Bool {
        guard data.count <= maxCoverBytes else { return false }
        let base64 = data.base64EncodedString()
        return base64.utf8.count + base64.utf8.filter { $0 == UInt8(ascii: "/") }.count <= maxCoverJSONBytes
    }
    /// Each text is cut to this many bytes as JSON writes it (`jsonBytes`), so the three texts
    /// take at most 480 bytes and the state stays under 4 KB.
    public static let maxTextBytes = 160

    /// `text` cut at a whole character, so it takes at most `maxTextBytes` in JSON.
    static func cut(_ text: String) -> String {
        var out = "", bytes = 0
        for character in text {
            let n = String(character).unicodeScalars.reduce(0) { $0 + jsonBytes($1) }
            if bytes + n > maxTextBytes { break }
            out.append(character)
            bytes += n
        }
        return out
    }

    /// A scalar's size in `JSONEncoder`'s output: "\"", "\\" and "/" take 2 escaped, control
    /// characters up to 6 ("\u001f"), the rest their UTF-8 bytes.
    private static func jsonBytes(_ scalar: Unicode.Scalar) -> Int {
        switch scalar {
        case "\"", "\\", "/": 2
        case _ where scalar.value < 0x20: 6
        default: String(scalar).utf8.count
        }
    }

    public init(title: String, artist: String, album: String, position: Int, count: Int, playing: Bool,
                elapsed: Double, duration: Double, at: Date, cover: Data?) {
        self.title = Self.cut(title)
        self.artist = Self.cut(artist)
        self.album = Self.cut(album)
        self.position = position
        self.count = count
        self.playing = playing
        self.elapsed = max(0, elapsed.isFinite ? elapsed : 0)
        self.duration = max(0, duration.isFinite ? duration : 0)
        self.at = at
        self.cover = cover.flatMap { Self.coverFits($0) ? $0 : nil }
    }

    /// When the song started and when it ends, for the live timer (`Text(timerInterval:)`).
    public var playRange: ClosedRange<Date> {
        let start = at.addingTimeInterval(-elapsed)
        return start...start.addingTimeInterval(max(duration, elapsed))
    }

    /// The song's time at `date`: it moves only while the song plays.
    public func elapsed(at date: Date) -> Double {
        playing ? min(max(elapsed + date.timeIntervalSince(at), 0), duration) : elapsed
    }

    /// A JPEG thumbnail of `image` that fits `maxCoverBytes`: the largest side and the best
    /// quality that fit (`coverFits`), or nil when none fits (the card then shows the notes placeholder).
    public static func thumbnail(of image: CGImage) -> Data? {
        for side in [120, 96, 72] {
            guard let small = scaled(image, side: side) else { return nil }
            for quality in [0.7, 0.5, 0.35] {
                if let data = jpeg(small, quality: quality), coverFits(data) { return data }
            }
        }
        return nil
    }

    /// The cover, decoded in memory.
    var coverImage: CGImage? {
        guard let cover, let source = CGImageSourceCreateWithData(cover as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func scaled(_ image: CGImage, side: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        // Fill the square, as the card's cover does (`scaledToFill`).
        let w = CGFloat(image.width), h = CGFloat(image.height), s = CGFloat(side)
        let fill = max(s / max(w, 1), s / max(h, 1))
        context.draw(image, in: CGRect(x: (s - w * fill) / 2, y: (s - h * fill) / 2, width: w * fill, height: h * fill))
        return context.makeImage()
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

/// CLA-224, option B: the lock screen card, a small myPod. The screen shows Now Playing; the
/// wheel's back, play/pause and next are buttons. It reuses the built cover, tilt, title bar
/// and fade, sized for the card (spec: design-review/iphone-cx/lock-screen-card-spec.md).
public struct LockCard: View {
    /// The wheel's buttons. The Live Activity wraps each in a `Button(intent:)`.
    public enum Key: Sendable, CaseIterable { case prev, playPause, next }

    let content: LockCardContent
    /// Nil on the phone: the time and the bar run on their own (the system's timer views).
    /// A date draws them still, at that time, with the built bar: for the pictures, because
    /// `ImageRenderer` cannot draw the system's bar on the Mac.
    let still: Date?
    let key: (Key, AnyView) -> AnyView

    public init(content: LockCardContent, still: Date? = nil,
                key: @escaping (Key, AnyView) -> AnyView = { $1 }) {
        self.content = content
        self.still = still
        self.key = key
    }

    /// The card on an iPhone 16: 361 x 150. On other iPhones the screen stretches and the
    /// wheel stays 122 (Designer 2).
    public static let size = CGSize(width: 361, height: 150)
    static let screenHeight: CGFloat = 126
    static let wheel: CGFloat = 122
    static let header: CGFloat = 15
    static let cover: CGFloat = 76
    static let coverInset: CGFloat = 7
    /// The text starts right of the tilted cover: 7 + 76 x 1.165 + 9 = 104.5.
    static let textLeft: CGFloat = coverInset + cover * 1.164835 + 9

    public var body: some View {
        HStack(spacing: 12) {
            screen
            wheel
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(height: Self.size.height)
        .background(Color(hex: 0x1c1c1c))
    }

    // MARK: The screen

    private var screen: some View {
        VStack(spacing: 0) {
            header
            ZStack(alignment: .topLeading) {
                art.offset(x: Self.coverInset, y: Self.coverInset)
                lines.padding(.leading, Self.textLeft).padding(.trailing, 7)
                timeBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.screenHeight)
        .background(Pocket.glass)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(hex: 0x2a2a2a), lineWidth: 1.5))
    }

    /// The built title bar at 15/18: "Now Playing" and the blue play or pause mark.
    private var header: some View {
        HStack(spacing: 5) {
            Text("Now Playing").font(.helvetica(9.5, bold: true)).foregroundStyle(.black)
                .frame(maxWidth: .infinity, alignment: .leading)
            mark(content.playing ? .play : .pause)
        }
        .padding(.leading, 7).padding(.trailing, 7)
        .frame(height: Self.header)
        .background(LinearGradient.vertical(.white, Color(hex: 0xc9d2db)))
        .overlay(alignment: .bottom) { Pocket.line.frame(height: 1 / 3) }  // 1 px on the iPhone's 3x screen
    }

    /// The title bar's glossy blue mark, at 15/18 of the built 10 x 11.
    private func mark(_ icon: Icon) -> some View {
        let w: CGFloat = 8.3, h: CGFloat = 9.2
        let shape = icon.fill.applying(CGAffineTransform(scaleX: w / icon.viewBox.width, y: h / icon.viewBox.height))
        return ZStack {
            shape.fill(Pocket.markGloss)
            shape.stroke(Pocket.markEdge, lineWidth: 0.5)
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .accessibilityLabel(content.playing ? "Playing" : "Paused")
    }

    /// The built tilted cover and its reflection, at 76 points.
    private var art: some View {
        let art = CoverArt(image: content.coverImage, notesSize: Self.cover * 80 / 150)
        return VStack(spacing: 0) {
            art.frame(width: Self.cover, height: Self.cover).clipped()
            art.reflection(side: Self.cover, height: Self.cover * 0.17, strength: 0.4)
        }
        // The built tilt's perspective is for a 126.6 point cover; a 76 point one takes more.
        .modifier(Tilt(perspective: 0.001259 * 126.6 / Self.cover))
        .accessibilityHidden(true)
    }

    private var lines: some View {
        ZStack(alignment: .topLeading) {
            line(content.title, size: 12, color: .black, top: 17)
            line(content.artist, size: 10, color: Color(hex: 0x1e1e1e), top: 34)
            line(content.album, size: 10, color: Color(hex: 0x1e1e1e), top: 48)
            if content.count > 0 {
                line("\(content.position) of \(content.count)", size: 10, color: Color(hex: 0x292929), top: 62)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func line(_ text: String, size: CGFloat, color: Color, top: CGFloat) -> some View {
        FadeLine(Text(text).font(.helvetica(size, bold: true)).foregroundStyle(color))
            .frame(maxWidth: .infinity, alignment: .leading)
            .offset(y: top)
    }

    /// The time row (spec "Time row, FINAL"): 8 points from the screen's sides and 7 from its
    /// bottom; the time in a 24 point slot, the 4 point bar, the time left in a 24 point slot.
    private var timeBar: some View {
        HStack(spacing: 0) {
            elapsedLabel.frame(width: 24, alignment: .leading)
            bar.frame(maxWidth: .infinity).frame(height: 4)
            leftLabel.frame(width: 24, alignment: .trailing)
        }
        .font(.helvetica(8.2, bold: true))
        .foregroundStyle(.black)
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: 10)
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 7)
    }

    /// Paused, or drawn still, the card shows fixed times and the built bar. Playing on the
    /// phone, the system counts the time and moves its bar with no updates from the app.
    private var live: Bool { still == nil && content.playing && content.duration > 0 }

    @ViewBuilder private var elapsedLabel: some View {
        if live {
            Text(timerInterval: content.playRange, countsDown: false)
        } else {
            Text(Labels.time(content.elapsed(at: still ?? content.at)))
        }
    }

    @ViewBuilder private var leftLabel: some View {
        if live {
            HStack(spacing: 0) {
                Text("-")
                Text(timerInterval: content.playRange, countsDown: true)
            }
        } else {
            Text("-" + Labels.time(content.duration - content.elapsed(at: still ?? content.at)))
        }
    }

    static let barTrack = Color(.sRGB, red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.24)
    static let barTint = Color(hex: 0x6993c5)

    @ViewBuilder private var bar: some View {
        if live {
            // The system's timer bar, 4 points tall, tinted the built blue.
            ProgressView(timerInterval: content.playRange, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(Self.barTint)
        } else {
            // The same bar drawn still: its track and its blue fill.
            let at = content.elapsed(at: still ?? content.at)
            let fraction = content.duration > 0 ? min(max(at / content.duration, 0), 1) : 0
            GeometryReader { geo in
                Capsule().fill(Self.barTrack)
                    .overlay(alignment: .leading) { Capsule().fill(Self.barTint).frame(width: geo.size.width * fraction) }
            }
        }
    }

    // MARK: The wheel

    /// The wheel (Designer 2): MENU bold 10.4 at 0.08 of the wheel from the top; the 16 x 9
    /// glyphs 0.07 of the wheel from the sides and the bottom; a plain black center of 0.396
    /// with no edge (as CLA-221).
    private var wheel: some View {
        let size = Self.wheel, inset = size * 0.07
        let glyph = CGSize(width: 16, height: 9)
        return ZStack(alignment: .topLeading) {
            Circle().fill(LinearGradient.vertical(Color(hex: 0x242424), Color(hex: 0x181818)))
            Circle().strokeBorder(LinearGradient.vertical(Color.white.opacity(0.06), .clear), lineWidth: 1)
            Text("MENU").font(.helvetica(10.4, bold: true))
                .fixedSize()
                .frame(width: size)
                .offset(y: size * 0.08)
            button(.prev, IconView(.prev, width: glyph.width, height: glyph.height),
                   at: CGPoint(x: inset + glyph.width / 2, y: size / 2))
            button(.next, IconView(.next, width: glyph.width, height: glyph.height),
                   at: CGPoint(x: size - inset - glyph.width / 2, y: size / 2))
            button(.playPause, IconView(.playPause, width: glyph.width, height: glyph.height),
                   at: CGPoint(x: size / 2, y: size - inset - glyph.height / 2))
            Circle().fill(LinearGradient.vertical(Color(hex: 0x030303), Color(hex: 0x0b0b0b)))
                .frame(width: size * 0.396, height: size * 0.396)
                .position(x: size / 2, y: size / 2)
        }
        .foregroundStyle(Color(hex: 0x999999))
        .frame(width: size, height: size)
    }

    /// A key: its glyph on a 40 point target, wrapped by `key` (the Live Activity's intent).
    private func button(_ which: Key, _ glyph: some View, at spot: CGPoint) -> some View {
        key(which, AnyView(glyph.frame(width: 40, height: 40).contentShape(Rectangle())))
            .accessibilityLabel(which == .prev ? "Previous" : which == .next ? "Next" : "Play or pause")
            .position(spot)
    }
}

/// CLA-224: the Dynamic Island's plain view, the cover only (its designed look is a later feature).
public struct LockIslandCover: View {
    let content: LockCardContent

    public init(content: LockCardContent) { self.content = content }

    public var body: some View {
        CoverArt(image: content.coverImage, notesSize: 14)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)
    }
}

extension LockCardContent {
    /// CLA-224: the card for the song that plays now, as Now Playing shows it, or nil with no song.
    /// "N of M" only when the song is in its list (`count` 0 hides it). `at` is when `t` was read.
    public static func now(in state: AppState, at date: Date, cover: Data?) -> LockCardContent? {
        guard let ref = state.current else { return nil }
        let tracks = state.tracks(in: ref.playlist)
        let index = tracks.firstIndex { $0.id == ref.track }
        guard let track = index.map({ tracks[$0] }) ?? state.track(ref) else { return nil }
        return LockCardContent(
            title: track.title, artist: track.artist, album: track.album?.name ?? "",
            position: index.map { $0 + 1 } ?? 0, count: index == nil ? 0 : tracks.count, playing: state.isPlaying,
            elapsed: state.t, duration: track.duration, at: date, cover: cover)
    }

    /// The small cover of the song that plays now, for `thumbnail(of:)`.
    public static func coverID(in state: AppState) -> String? {
        guard let ref = state.current else { return nil }
        return state.tracks(in: ref.playlist).first { $0.id == ref.track }?.coverID ?? state.track(ref)?.coverID
    }
}
