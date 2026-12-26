import ClasifyCore
import Foundation
import ImageIO
import SwiftUI

/// CLA-224: what the iPhone's lock screen card shows. The app sends it to the Live Activity, so
/// it stays small: ActivityKit refuses a state over 4 KB. The cover is a small JPEG thumbnail,
/// held in memory only; CLA-240 step B: the sharp cover is a file (`LockCoverFile`), by name.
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
    /// CLA-240 step B: the name of the playing song's sharp cover in the App Group
    /// (`LockCoverFile`), or nil. The card draws `cover` when the file is missing.
    public var coverFile: String?
    /// CLA-310: the look of the card's screen (`AppState.cardLook`); nil = White. Optional, so a
    /// state sent before this field decodes (it shows White until the next update). A card that
    /// an older build sent with "Blue" still decodes and stays Blue until the next update.
    public var screen: ScreenGlass?

    /// The cover's budget: at most 2000 bytes, and at most 2800 bytes as JSON writes it
    /// (`coverFits`). The three texts take at most 480, and the rest of the state about 150.
    public static let maxCoverBytes = 2000
    static let maxCoverJSONBytes = 2800

    /// JSON writes `Data` as base64 (4 bytes for 3) and escapes each "/" in it as "\/".
    /// `maxBytes`: a smaller budget, for tests (the JSON budget scales with it).
    static func coverFits(_ data: Data, maxBytes: Int = maxCoverBytes) -> Bool {
        guard data.count <= maxBytes else { return false }
        let base64 = data.base64EncodedString()
        return base64.utf8.count + base64.utf8.filter { $0 == UInt8(ascii: "/") }.count
            <= maxCoverJSONBytes * maxBytes / maxCoverBytes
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

    /// The card shows something new, or its time is more than 2 s from the song's.
    public static func differs(_ old: LockCardContent, _ new: LockCardContent, at now: Date) -> Bool {
        old.title != new.title || old.artist != new.artist || old.album != new.album
            || old.position != new.position || old.count != new.count || old.playing != new.playing
            || old.duration != new.duration || old.cover != new.cover || old.coverFile != new.coverFile
            || old.screen != new.screen  // CLA-310
            || abs(old.elapsed(at: now) - new.elapsed(at: now)) > 2
    }

    public init(title: String, artist: String, album: String, position: Int, count: Int, playing: Bool,
                elapsed: Double, duration: Double, at: Date, cover: Data?, coverFile: String? = nil,
                screen: ScreenGlass? = nil) {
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
        self.coverFile = coverFile
        self.screen = screen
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

    /// The thumbnail's steps, best first: the largest side at the best quality that fits wins.
    /// The first nine are the built ones (120, 96, 72 px at 0.7, 0.5, 0.35), so a cover that fit
    /// before gives the same bytes. CLA-354 (build 114, 23:28:06 JST 12-16): a detailed cover did
    /// not fit on the iPhone, so the steps go on down: lower quality at 72 px, then smaller sides.
    /// A JPEG's fixed header is about 770 bytes (macOS CI), so the last steps fit any picture.
    static let thumbnailSteps: [(side: Int, quality: Double)] = [
        (120, 0.7), (120, 0.5), (120, 0.35), (96, 0.7), (96, 0.5), (96, 0.35), (72, 0.7), (72, 0.5), (72, 0.35),
        (72, 0.2), (72, 0.1), (56, 0.35), (56, 0.1), (40, 0.35), (40, 0.1), (28, 0.35), (28, 0.1), (20, 0.1),
    ]

    /// A JPEG thumbnail of `image` that fits `maxCoverBytes`: the first of `thumbnailSteps` that
    /// fits (`coverFits`), or nil when none fits or none can be drawn (the card then shows the notes
    /// placeholder). `maxBytes`: a smaller budget, for tests.
    public static func thumbnail(of image: CGImage, maxBytes: Int = maxCoverBytes) -> Data? {
        jpegThumbnail(of: image, maxBytes: maxBytes)?.data
    }

    /// The same JPEG thumbnail with its side and quality, for the play log (CLA-359).
    public static func jpegThumbnail(of image: CGImage, maxBytes: Int = maxCoverBytes) -> LockThumbnail? {
        var side = 0, small: CGImage?
        for step in thumbnailSteps {
            if step.side != side {
                side = step.side
                small = scaled(image, side: side)
            }
            if let small, let data = jpeg(small, quality: step.quality), coverFits(data, maxBytes: maxBytes) {
                return LockThumbnail(data: data, format: .jpeg, side: side, quality: step.quality)
            }
        }
        return nil
    }

    /// CLA-354 (log only): why `thumbnail(of:)` gave nil, in numbers: the picture's size and
    /// format, and the bytes of the first and the last step ("no JPEG" when one did not encode).
    public static func thumbnailMiss(of image: CGImage) -> String {
        func size(_ step: (side: Int, quality: Double)) -> String {
            guard let small = scaled(image, side: step.side) else { return "\(step.side) px: not drawn" }
            let bytes = jpeg(small, quality: step.quality).map { "\($0.count) bytes" } ?? "no JPEG"
            return "\(step.side) px at \(step.quality): \(bytes)"
        }
        let model = image.colorSpace.map { "\($0.model.rawValue)" } ?? "none"
        return "picture \(image.width)x\(image.height), \(image.bitsPerComponent) bit, color model \(model); "
            + "\(size(thumbnailSteps[0])), \(size(thumbnailSteps[thumbnailSteps.count - 1])), limit \(maxCoverBytes)"
    }

    /// CLA-354: the thumbnail from the small cover, or else from the large one (the same picture;
    /// `thumbnail(of:)` scales either to the card's size). Nil when neither is in memory or none fits.
    public static func thumbnail(small: CGImage?, large: CGImage?) -> Data? {
        (small ?? large).flatMap { thumbnail(of: $0) }
    }

    /// The cover, decoded in memory.
    var coverImage: CGImage? {
        guard let cover, let source = CGImageSourceCreateWithData(cover as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func scaled(_ image: CGImage, side: Int) -> CGImage? {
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

    static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

/// CLA-224, option B: the lock screen card, a small myPod. The screen shows Now Playing; the
/// wheel's back, play/pause and next are buttons. It reuses the built cover, tilt and fade,
/// sized for the card (spec: design-review/iphone-cx/lock-screen-card-spec.md). CLA-263: the
/// screen has a 12 point corner and no title bar; the play state shows only on the wheel.
public struct LockCard: View {
    /// The wheel's buttons. The Live Activity wraps each in a `Button(intent:)`.
    public enum Key: Sendable, CaseIterable { case prev, playPause, next }

    let content: LockCardContent
    /// CLA-240 step B: the sharp cover from the App Group file, drawn in place of the thumbnail.
    let sharpCover: CGImage?
    /// Nil on the phone: the time and the bar run on their own (the system's timer views).
    /// A date draws them still, at that time, with the built bar: for the pictures, because
    /// `ImageRenderer` cannot draw the system's bar on the Mac.
    let still: Date?
    let key: (Key, AnyView) -> AnyView
    /// CLA-310: the lock screen is dim (always-on): the card draws its Off look.
    @Environment(\.isLuminanceReduced) private var off
    private var look: LockLook { LockLook(off: off, screen: content.screen ?? .white) }

    public init(content: LockCardContent, sharpCover: CGImage? = nil, still: Date? = nil,
                key: @escaping (Key, AnyView) -> AnyView = { $1 }) {
        self.content = content
        self.sharpCover = sharpCover
        self.still = still
        self.key = key
    }

    /// The card on an iPhone 16: 361 x 150. On other iPhones the screen stretches and the
    /// wheel stays 122 (Designer 2).
    public static let size = CGSize(width: 361, height: 150)
    static let screenHeight: CGFloat = 126
    static let wheel: CGFloat = 122
    /// CLA-263: the screen's corner, and its one margin for the cover and the time row, from
    /// the screen's outer edge.
    static let corner: CGFloat = 12
    static let margin: CGFloat = 11
    /// The screen's #2a2a2a edge: the glass sits this far inside it, clipped at 12 - 1.5 = 10.5.
    static let edge: CGFloat = 1.5
    static let cover: CGFloat = 84
    /// The text starts right of the tilted cover: 11 + 84 x 1.165 + 9 = 117.8.
    static let textLeft: CGFloat = margin + cover * 1.164835 + 9

    public var body: some View {
        HStack(spacing: 12) {
            screen
            wheel
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(height: Self.size.height)
        .background(look.body)
    }

    // MARK: The screen

    private var screen: some View {
        // CLA-263: no title bar, so the contents use the screen's full 126 points. The edge is a
        // filled rounded rect with the glass inside it, clipped on its own, so no light pixel
        // shows through the edge's anti-aliased rim (a stroke over a clipped glass lets it).
        ZStack(alignment: .topLeading) {
            look.glass
            art.offset(x: Self.margin, y: Self.margin)
            lines.padding(.leading, Self.textLeft).padding(.trailing, 7)
            timeBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mask { RoundedRectangle(cornerRadius: Self.corner - Self.edge).padding(Self.edge) }
        .background(RoundedRectangle(cornerRadius: Self.corner).fill(look.edge))
        .frame(maxWidth: .infinity)
        .frame(height: Self.screenHeight)
    }

    /// The built tilted cover and its reflection, at 84 points.
    private var art: some View {
        // CLA-310: Off, the cover (or the notes placeholder) goes through the formula.
        let image = sharpCover ?? content.coverImage
        let art = CoverArt(image: off ? image.flatMap(LockDim.image) : image, notesSize: Self.cover * 80 / 150, dim: off)
        return VStack(spacing: 0) {
            art.frame(width: Self.cover, height: Self.cover).clipped()
            art.reflection(side: Self.cover, height: Self.cover * 0.17, strength: 0.4)
        }
        .environment(\.pocketPalette, look.palette)  // the empty cover in the card's look
        // The built tilt's perspective is for a 126.6 point cover; a smaller one takes more.
        .modifier(Tilt(perspective: 0.001259 * 126.6 / Self.cover))
        .accessibilityHidden(true)
    }

    /// CLA-263: the text at 1.12 times its old size, the block centred on the cover (53 from
    /// the screen's top): each top is 53 + (old top - 45) x 1.12.
    private var lines: some View {
        ZStack(alignment: .topLeading) {
            line(content.title, size: 13.4, color: look.title, top: 21.6)
            line(content.artist, size: 11.2, color: look.artist, top: 40.7)
            line(content.album, size: 11.2, color: look.artist, top: 56.4)
            if content.count > 0 {
                line("\(content.position) of \(content.count)", size: 11.2, color: look.position, top: 72.0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func line(_ text: String, size: CGFloat, color: Color, top: CGFloat) -> some View {
        FadeLine(Text(text).font(.helvetica(size, bold: true)).foregroundStyle(color))
            .frame(maxWidth: .infinity, alignment: .leading)
            .offset(y: top)
    }

    /// The time row (spec "Time row, FINAL"): 11 points from the screen's sides and its bottom
    /// (CLA-263); the time in a 24 point slot, the 4 point bar, the time left in a 24 point slot.
    private var timeBar: some View {
        HStack(spacing: 0) {
            elapsedLabel.frame(width: 24, alignment: .leading)
            bar.frame(maxWidth: .infinity).frame(height: 4)
            leftLabel.frame(width: 24, alignment: .trailing)
        }
        .font(.helvetica(8.2, bold: true))
        .foregroundStyle(look.time)
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: 10)
        .padding(.horizontal, Self.margin)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, Self.margin)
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
            // The system's timer bar, 4 points tall, tinted the built blue. CLA-310: Off takes
            // the Off fill; the system draws its track, which SwiftUI cannot color.
            ProgressView(timerInterval: content.playRange, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(look.barFill)
        } else {
            // The same bar drawn still: its track and its blue fill.
            let at = content.elapsed(at: still ?? content.at)
            let fraction = content.duration > 0 ? min(max(at / content.duration, 0), 1) : 0
            GeometryReader { geo in
                Capsule().fill(look.barTrack)
                    .overlay(alignment: .leading) { Capsule().fill(look.barFill).frame(width: geo.size.width * fraction) }
            }
        }
    }

    // MARK: The wheel

    /// The card's body, and (CLA-270) the wheel's center.
    static let body = Color(hex: 0x1c1c1c)

    /// The wheel (Designer 2): MENU bold 10.4 at 0.08 of the wheel from the top; the 16 x 9
    /// glyphs 0.07 of the wheel from the sides and the bottom. CLA-270 (Jason 22:48 JST 12-13):
    /// the ring #3c3c3c to #303030; the center flat in the body's color, 0.357 of the wheel as
    /// the app's iPhone wheel (`PhoneLook.buttonShare`), with no edge (as CLA-221).
    private var wheel: some View {
        let size = Self.wheel, glyph = Self.glyph
        return ZStack(alignment: .topLeading) {
            Circle().fill(LinearGradient.vertical(look.ringTop, look.ringBottom))
            Circle().strokeBorder(LinearGradient.vertical(look.ringLine, .clear), lineWidth: 1)
            Text("MENU").font(.helvetica(10.4, bold: true))
                .fixedSize()
                .frame(width: size)
                .offset(y: size * 0.08)
            button(.prev, IconView(.prev, width: glyph.width, height: glyph.height))
            button(.next, IconView(.next, width: glyph.width, height: glyph.height))
            button(.playPause, IconView(.playPause, width: glyph.width, height: glyph.height))
            Circle().fill(look.body)
                .frame(width: size * PhoneLook.buttonShare, height: size * PhoneLook.buttonShare)
                .position(x: size / 2, y: size / 2)
        }
        .foregroundStyle(look.keys)
        .frame(width: size, height: size)
    }

    static let glyph = CGSize(width: 16, height: 9)

    /// A key's glyph center on the wheel.
    static func center(of key: Key) -> CGPoint {
        let size = wheel, inset = size * 0.07
        switch key {
        case .prev: return CGPoint(x: inset + glyph.width / 2, y: size / 2)
        case .next: return CGPoint(x: size - inset - glyph.width / 2, y: size / 2)
        case .playPause: return CGPoint(x: size / 2, y: size - inset - glyph.height / 2)
        }
    }

    /// A key: its glyph on a 40 point target, wrapped by `key` (the Live Activity's intent).
    /// CLA-263: with no title bar, the play/pause key tells VoiceOver the state as its value.
    private func button(_ which: Key, _ glyph: some View) -> some View {
        key(which, AnyView(glyph.frame(width: 40, height: 40).contentShape(Rectangle())))
            .accessibilityLabel(which == .prev ? "Previous" : which == .next ? "Next" : "Play or pause")
            .accessibilityValue(which == .playPause ? (content.playing ? "Playing" : "Paused") : "")
            .position(Self.center(of: which))
    }

    /// CLA-241: a key's 40 point target, with the app's iPhone wheel press spot while it is held
    /// (`ClickWheel.Flat`, CLA-229/249): black at 40 %, centred where the app puts it for a
    /// finger on the glyph, fading out at 58 % of the way to the wheel's far corner, so it scales
    /// with the wheel (122 here, 308 in the app). Down in 50 ms, back with the app's release
    /// spring. No tilt and no glyph color change. The spot is clipped to the wheel's circle, and
    /// the center, drawn after the keys, covers it.
    public static func keyLook(_ label: some View, pressed: Bool, at key: Key) -> some View {
        let glyph = center(of: key), spot = ClickWheel.Lean.press(at: glyph, size: wheel).pressSpot
        let look = ClickWheel.Flat.pressSpot
        let far = hypot(wheel * max(spot.x, 1 - spot.x), wheel * max(spot.y, 1 - spot.y))
        return label.background {
            Circle()
                .fill(RadialGradient(colors: [.black.opacity(look.opacity), .black.opacity(0)],
                                     center: spot, startRadius: 0, endRadius: look.end * far))
                .frame(width: wheel, height: wheel)
                // The 40 point target is centred on the glyph; this puts the wheel's box in place.
                .offset(x: wheel / 2 - glyph.x, y: wheel / 2 - glyph.y)
                .opacity(pressed ? 1 : 0)
                .animation(pressed ? ClickWheel.Flat.down : ClickWheel.Flat.release, value: pressed)
                .allowsHitTesting(false)
        }
    }
}

/// CLA-224: the Dynamic Island's plain view, the cover only (its designed look is a later feature).
public struct LockIslandCover: View {
    let image: CGImage?

    /// The expanded item: the sharp cover, or else the inline thumbnail.
    public init(content: LockCardContent, sharpCover: CGImage? = nil) {
        image = sharpCover ?? content.coverImage
    }

    /// CLA-356: the compact and minimal items: `image` from `islandImage` as it is (nil: the
    /// notes placeholder), never the full-size thumbnail.
    public init(content: LockCardContent, image: CGImage?) {
        self.image = image
    }

    public var body: some View {
        CoverArt(image: image, notesSize: 14)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)
    }

    /// CLA-356: the largest image the compact and minimal items may get: 22 points at 3x.
    nonisolated public static let islandPixels = 66

    /// CLA-356: the image the compact and minimal island items draw (22 points): the sharp file
    /// in `folder`, or else the inline thumbnail.
    /// Both are decoded straight to at most `islandPixels`: iOS drops a Live Activity image with
    /// more pixels than its place (forum 716902, 765871), and shows a grey square instead. The
    /// expanded item (44 points, 132 pixels) keeps the 252 pixel file, as built.
    nonisolated public static func islandImage(for content: LockCardContent, in folder: URL?) -> CGImage? {
        if let name = content.coverFile, let folder,
           let image = LockCoverFile.read(name, in: folder, maxPixels: islandPixels) {
            return image
        }
        guard let cover = content.cover, let source = CGImageSourceCreateWithData(cover as CFData, nil) else { return nil }
        return LockCoverFile.downscaled(source, maxPixels: islandPixels)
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
            elapsed: state.t, duration: track.duration, at: date, cover: cover, screen: state.cardLook)
    }

    /// The small cover of the song that plays now, for `thumbnail(of:)`.
    public static func coverID(in state: AppState) -> String? {
        guard let ref = state.current else { return nil }
        return state.tracks(in: ref.playlist).first { $0.id == ref.track }?.coverID ?? state.track(ref)?.coverID
    }
}
