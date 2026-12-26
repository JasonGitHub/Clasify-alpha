import ClasifyCore
import SwiftUI

/// What the small device on a setup screen shows on its screen (Round 13).
enum PreviewScreen: Equatable {
    /// A still Nano Rainbow hello (card AW).
    case hello
    /// Six faint empty rows: your music will appear here (card AX, change 134). While the
    /// browser is open they breathe slowly (change 170).
    case rows(breathe: Bool)
    /// One big mark and one big word: the green check for success ("Logged in", change 175;
    /// "Linked", change 174; "Premium", screen 135), else the gray cross ("Not found", change
    /// 174; "No Premium", screen 135).
    case mark(ok: Bool, word: String)
    /// The playlist names fill in one by one from time `from`, like an iPod sync (card AY, 141),
    /// at the pace of a read of `songs` songs, which came `late` seconds after the names (change 266).
    case names([String], from: Double, songs: Int?, late: Double?)
    /// Card BI v2, change 233: a blue download arrow over the word "New beta".
    case download(word: String)
    /// Card BW: a mark over its word on the Activate screens. A blue envelope ("Join", "Sent"),
    /// a gray one when the checks stopped, a clock ("Busy"), two people ("Full"), a power mark ("Off").
    case badge(Badge, word: String)

    enum Badge: Equatable { case mail, mailRests, clock, people, power }

    /// The small device's screen and its sync cable on a setup screen. Nil on other screens.
    static func of(_ screen: Screen, in state: AppState) -> (screen: PreviewScreen, cable: SyncCable.Plug?)? {
        switch screen {
        case .spotifyApp where state.spotifyApp == true:
            return (screen: PreviewScreen.mark(ok: true, word: "Linked"), cable: SyncCable.Plug.light)
        case .spotifyApp: return (screen: PreviewScreen.mark(ok: false, word: "Not found"), cable: SyncCable.Plug.off)
        case .color, .pickBody: return (screen: PreviewScreen.hello, cable: nil)  // CLA-196: Pick Your myPod as the color step
        case .login, .loginFailed: return (screen: PreviewScreen.rows(breathe: false), cable: SyncCable.Plug.off)
        case .auth: return (screen: PreviewScreen.rows(breathe: true), cable: SyncCable.Plug.light)
        case .loggedIn: return (screen: PreviewScreen.mark(ok: true, word: "Logged in"), cable: SyncCable.Plug.light)
        // Card AX, screen 135: the cable stays plugged in. Its light flows once when "Check
        // again" is pressed, and again when Premium is found.
        case .premium where state.premiumFound:
            return (screen: PreviewScreen.mark(ok: true, word: "Premium"), cable: SyncCable.Plug.once(from: state.premiumAt))
        case .premium:
            let cable = state.premiumAt > 0 ? SyncCable.Plug.once(from: state.premiumAt) : SyncCable.Plug.on
            return (screen: PreviewScreen.mark(ok: false, word: state.words.noPlan), cable: cable)
        case .accessOff where state.features.messageMarks: return nil  // CLA-407: the iPhone's message fills the screen
        case .accessOff: return (screen: PreviewScreen.rows(breathe: false), cable: SyncCable.Plug.off)  // card BM, 258
        case .yourMusic where state.top.error: return nil  // the error message fills the screen
        case .yourMusic where state.top.loading:
            let names = state.namesAt > 0 ? state.firstReadNames : []
            return (screen: PreviewScreen.names(names, from: state.namesAt, songs: state.firstReadSongs, late: state.namesLate), cable: SyncCable.Plug.light)
        case .yourMusic: return (screen: PreviewScreen.mark(ok: true, word: "Synced"), cable: SyncCable.Plug.on)
        // Card BI v2: the new beta (233) and the end (234). Something new comes in, so the
        // warning's cable is plugged in with the light (card BI.1, change 316), as on the
        // update notice (card BV, 315) with the new build's number; the end keeps it off.
        case .betaSoon: return (screen: PreviewScreen.download(word: "New beta"), cable: SyncCable.Plug.light)
        // A launch build: no "beta" anywhere (Jason OK 17:27 JST 12-07), and no build number,
        // which About does not show there either.
        case .betaNew where state.beta?.launch == true: return (screen: PreviewScreen.download(word: "New version"), cable: SyncCable.Plug.light)
        case .betaNew: return (screen: PreviewScreen.download(word: "Beta \(state.newBetaNow ?? 0)"), cable: SyncCable.Plug.light)
        case .betaEnded: return (screen: PreviewScreen.mark(ok: false, word: "Ended"), cable: SyncCable.Plug.off)
        // Card BW: the cable stays plugged in (connected to your music); the light flows on 320, 321 and 323.
        case .activate:
            let step = state.activateStep
            let light = step == .browserOpen || step == .checkMail || step == .confirmed
            let shown: PreviewScreen = switch step {
            case .join, .browserOpen: .badge(.mail, word: "Join")
            case .checkMail: .badge(.mail, word: "Sent")
            case .stopped: .badge(.mailRests, word: "Sent")
            case .confirmed: .mark(ok: true, word: "Activated")
            case .mailBusy: .badge(.clock, word: "Busy")
            case .full: .badge(.people, word: "Full")
            case .off: .badge(.power, word: "Off")
            case .offline: .mark(ok: false, word: "Offline")
            }
            return (screen: shown, cable: light ? SyncCable.Plug.light : SyncCable.Plug.on)
        default: return nil
        }
    }
}

/// The login screens' words over the rows (card AX, change 134): a 14 point bold headline and
/// an 11 point line. The block is 77 points tall on every login screen, so the rows start at
/// the same place and the blue bar never jumps.
struct SetupMessage: View {
    @Environment(\.pocketPalette) private var palette
    let words: Labels.SetupWords

    static let height: CGFloat = 77

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(words.headline)
                .pocketFont(14, bold: true)
                .foregroundStyle(palette.ink)
            SharpText { b in Text(words.line).font(.helvetica(11 * b)).lineSpacing(2 * b) }
                .foregroundStyle(palette.setupDetail)
            if !words.email.isEmpty {  // card BW: a long address fades at the end, as every cut line
                FadeLine(Text(words.email).foregroundStyle(palette.setupDetail), type: PocketType(11))
                    .padding(.top, -1)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: 9, leading: 9, bottom: 0, trailing: 9))
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
    }
}

/// The small device's screen on the login screens, in the screen's own 300 x 225 points.
struct PreviewScreenContent: View {
    /// CLA-196: the drawn body's LCD height (`pocketMeasures`).
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight
    let screen: PreviewScreen
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    /// The faint rows' widths, as parts of the row width.
    static let rowWidths: [CGFloat] = [0.78, 0.62, 0.70, 0.54, 0.66, 0.48]

    /// The breathing rows' opacity at time `t`: 0.55 to 1 and back, over 2.4 s, eased.
    static func breath(at t: Double) -> Double {
        let u = max(0, t).truncatingRemainder(dividingBy: 2.4) / 2.4
        let e: Double = u < 0.5 ? Hello.ease(u * 2) : 1 - Hello.ease((u - 0.5) * 2)
        return 0.55 + 0.45 * e
    }

    var body: some View {
        // The rows, the cross and the check crossfade in 0.3 s.
        let shown: Int = switch screen {
        case .mark(let ok, _): ok ? 2 : 1
        case .names: 3
        case .download: 4
        case .badge: 5
        default: 0
        }
        ZStack {
            rows.opacity(shown == 0 ? 1 : 0)
            if case .names(let list, let from, let songs, let late) = screen { names(list, from: from, songs: songs, late: late) }
            mark(ok: false, word: Self.failWord(screen)).opacity(shown == 1 ? 1 : 0)
            mark(ok: true, word: Self.okWord(screen)).opacity(shown == 2 ? 1 : 0)
            if case .download(let word) = screen { download(word) }
            if case .badge(let badge, let word) = screen { self.badge(badge, word: word) }
        }
        .animation(.easeInOut(duration: 0.3), value: shown)
        .frame(width: Pocket.screenWidth, height: screenHeight)
        .background(Pocket.glass)
    }

    private var rows: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: fixedTime != nil || screen != .rows(breathe: true))) { context in
            let t = fixedTime ?? context.date.timeIntervalSinceReferenceDate
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.rowWidths.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(hex: 0x1b1f24, opacity: 0.10))
                        .frame(width: (Pocket.screenWidth - 44) * Self.rowWidths[i], height: 15)
                }
            }
            .padding(EdgeInsets(top: 26, leading: 22, bottom: 0, trailing: 22))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .opacity(screen == .rows(breathe: true) ? Self.breath(at: t) : 1)
        }
    }

    /// The playlist names: bold 17 point rows, 27 points tall, from 20 points down.
    private func names(_ list: [String], from: Double, songs: Int?, late: Double?) -> some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: fixedTime != nil)) { context in
            let t = (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from
            VStack(alignment: .leading, spacing: 0) {
                ForEach(list.indices, id: \.self) { i in
                    let shown = AppState.nameOpacity(i, of: list.count, at: t, songs: songs, late: late)
                    Text(list[i])
                        .pocketFont(17, bold: true)
                        .foregroundStyle(Pocket.ink)
                        .lineLimit(1)
                        .frame(height: 27)
                        .opacity(shown)
                        .offset(y: 4 * (1 - shown))
                }
            }
            .padding(EdgeInsets(top: 20, leading: 22, bottom: 0, trailing: 22))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// The word of the gray cross: "Not found" or "No Premium".
    static func failWord(_ screen: PreviewScreen) -> String {
        if case .mark(false, let word) = screen { return word }
        return "Not found"
    }

    /// The word of the green check: "Logged in", "Linked" or "Premium".
    static func okWord(_ screen: PreviewScreen) -> String {
        if case .mark(true, let word) = screen { return word }
        return "Logged in"
    }

    /// Card BI v2, change 233: a download arrow (#3f8fd8) over its word in #1f6fd1, in the
    /// same 84 point box and 38 point word as the check and the cross.
    private func download(_ word: String) -> some View {
        VStack(spacing: 6) {
            Path { p in
                p.move(to: CGPoint(x: 55, y: 22))
                p.addLine(to: CGPoint(x: 55, y: 72))
                p.move(to: CGPoint(x: 33, y: 52))
                p.addLine(to: CGPoint(x: 55, y: 74))
                p.addLine(to: CGPoint(x: 77, y: 52))
                p.move(to: CGPoint(x: 28, y: 90))
                p.addLine(to: CGPoint(x: 82, y: 90))
            }
            .stroke(Color(hex: 0x3f8fd8), style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
            .frame(width: 110, height: 110)
            .scaleEffect(84.0 / 110)
            .frame(width: 84, height: 84)
            SharpText { b in Text(word).font(.helvetica(38 * b, bold: true)).kerning(-0.5 * b) }
                .foregroundStyle(Color(hex: 0x1f6fd1))
        }
    }

    /// Card BW: the Activate marks, drawn as in the card (110 point box, shown at 84). Blue
    /// (#3f8fd8, word #1f6fd1) while something goes on, else gray (#9aa4ae, word #5d6772).
    private func badge(_ badge: PreviewScreen.Badge, word: String) -> some View {
        let blue = badge == .mail
        let ink = Color(hex: blue ? 0x3f8fd8 : 0x9aa4ae)
        let round = StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round)
        return VStack(spacing: 6) {
            ZStack {
                switch badge {
                case .mail, .mailRests:
                    RoundedRectangle(cornerRadius: 9).stroke(ink, lineWidth: 10).frame(width: 82, height: 58).position(x: 55, y: 55)
                    Path { p in p.move(to: CGPoint(x: 18, y: 32)); p.addLine(to: CGPoint(x: 55, y: 60)); p.addLine(to: CGPoint(x: 92, y: 32)) }
                        .stroke(ink, style: round)
                case .clock:
                    Circle().stroke(ink, lineWidth: 10).frame(width: 76, height: 76).position(x: 55, y: 55)
                    Path { p in p.move(to: CGPoint(x: 55, y: 34)); p.addLine(to: CGPoint(x: 55, y: 56)); p.addLine(to: CGPoint(x: 69, y: 65)) }
                        .stroke(ink, style: round)
                case .people:
                    ForEach([40.0, 72], id: \.self) { x in Circle().stroke(ink, lineWidth: 9).frame(width: 30, height: 30).position(x: x, y: 40) }
                    Path { p in
                        p.move(to: CGPoint(x: 14, y: 92))
                        p.addCurve(to: CGPoint(x: 40, y: 64), control1: CGPoint(x: 14, y: 74), control2: CGPoint(x: 26, y: 64))
                        p.addCurve(to: CGPoint(x: 66, y: 92), control1: CGPoint(x: 54, y: 64), control2: CGPoint(x: 66, y: 74))
                        p.move(to: CGPoint(x: 50, y: 74))
                        p.addCurve(to: CGPoint(x: 72, y: 64), control1: CGPoint(x: 56, y: 67), control2: CGPoint(x: 63, y: 64))
                        p.addCurve(to: CGPoint(x: 96, y: 92), control1: CGPoint(x: 86, y: 64), control2: CGPoint(x: 96, y: 74))
                    }
                    .stroke(ink, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                case .power:
                    // The ring is open at the top: 46 of its 214 points, centred on the line.
                    Circle().trim(from: 23.0 / 214, to: 191.0 / 214)
                        .stroke(ink, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90)).frame(width: 68, height: 68).position(x: 55, y: 58)
                    Path { p in p.move(to: CGPoint(x: 55, y: 16)); p.addLine(to: CGPoint(x: 55, y: 52)) }.stroke(ink, style: round)
                }
            }
            .frame(width: 110, height: 110)
            .scaleEffect(84.0 / 110)
            .frame(width: 84, height: 84)
            SharpText { b in Text(word).font(.helvetica(38 * b, bold: true)).kerning(-0.5 * b) }
                .foregroundStyle(Color(hex: blue ? 0x1f6fd1 : 0x5d6772))
        }
    }

    /// The green check (#34c759) with its word in #248a3d: a green check always means success.
    /// Else a gray cross (#9aa4ae) with its word in #5d6772: gray, no red (change 174).
    private func mark(ok: Bool, word: String) -> some View {
        VStack(spacing: 6) {
            Path { p in
                if ok {
                    p.move(to: CGPoint(x: 28, y: 52))
                    p.addLine(to: CGPoint(x: 48, y: 72))
                    p.addLine(to: CGPoint(x: 82, y: 30))
                } else {
                    p.move(to: CGPoint(x: 32, y: 32))
                    p.addLine(to: CGPoint(x: 78, y: 78))
                    p.move(to: CGPoint(x: 78, y: 32))
                    p.addLine(to: CGPoint(x: 32, y: 78))
                }
            }
            .stroke(
                Color(hex: ok ? 0x34c759 : 0x9aa4ae),
                style: StrokeStyle(lineWidth: ok ? 13 : 12, lineCap: .round, lineJoin: .round))
            .frame(width: 110, height: 110)
            .scaleEffect(84.0 / 110)
            .frame(width: 84, height: 84)
            SharpText { b in Text(word).font(.helvetica(38 * b, bold: true)).kerning(-0.5 * b) }
                .foregroundStyle(Color(hex: ok ? 0x248a3d : 0x5d6772))
        }
    }
}

/// A thin white sync cable by the small device, like an iPod's (card AX, change 173).
/// Plugged in means that Clasify is connected to Spotify. Points are in the 110 x 190 preview.
struct SyncCable: View {
    enum Plug: Equatable {
        /// Unplugged, lying beside the device.
        case off
        /// Plugged in, with no light: connected, nothing happens.
        case on
        /// Plugged in, and a soft blue light travels up into the device every 2.4 s.
        case light
        /// Plugged in, and the light travels up once, in `onceTime`, from time `from` (screen 135).
        case once(from: Double)
    }

    nonisolated static let onceTime = 1.0

    let plug: Plug
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    nonisolated static let lightRound = 2.4

    /// The light's distance along the cable from its far end, and its opacity, at time `t`.
    nonisolated static func light(at t: Double) -> (distance: Double, opacity: Double) {
        lightPart(max(0, t).truncatingRemainder(dividingBy: lightRound) / lightRound)
    }

    /// The single light of `.once`, `t` seconds after it starts: gone before and after.
    nonisolated static func lightOnce(at t: Double) -> (distance: Double, opacity: Double) {
        guard t >= 0, t <= onceTime else { return (0, 0) }
        return lightPart(t / onceTime)
    }

    /// The light at part `u` (0 to 1) of its way: it fades in, travels and fades out.
    private nonisolated static func lightPart(_ u: Double) -> (distance: Double, opacity: Double) {
        var opacity: Double = 1
        if u < 0.1 { opacity = Hello.ease(u / 0.1) } else if u > 0.8 { opacity = 1 - Hello.ease((u - 0.8) / 0.2) }
        return (150 * Hello.ease(u), opacity)
    }

    /// From the far end to the plug, which overlaps the device's bottom edge.
    static var pluggedPath: Path {
        Path { p in
            p.move(to: CGPoint(x: 140, y: 197))
            p.addLine(to: CGPoint(x: 72, y: 197))
            p.addCurve(to: CGPoint(x: 55, y: 187), control1: CGPoint(x: 62, y: 197), control2: CGPoint(x: 55, y: 196))
        }
    }

    static var unpluggedPath: Path {
        Path { p in
            p.move(to: CGPoint(x: 140, y: 196))
            p.addLine(to: CGPoint(x: 86, y: 196))
        }
    }

    var body: some View {
        let plugged = plug != .off
        ZStack(alignment: .topLeading) {
            cable(Self.unpluggedPath) {
                ZStack(alignment: .topLeading) {
                    plugBody.offset(x: 76, y: 193)
                    RoundedRectangle(cornerRadius: 0.6).fill(Color(hex: 0xc3cad1))
                        .frame(width: 4, height: 3).offset(x: 72, y: 194.5)
                }
            }
            .opacity(plugged ? 0 : 1)
            cable(Self.pluggedPath) { plugBody.offset(x: 50, y: 181) }
                .opacity(plugged ? 1 : 0)
            if plug == .light { flow { Self.light(at: $0) } }
            if case .once(let from) = plug { flow { Self.lightOnce(at: $0 - from) } }
        }
        .animation(.easeInOut(duration: 0.4), value: plugged)  // it plugs in, in 0.4 s
        .frame(width: 160, height: 210, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A white cable with a gray edge, and its plug.
    private func cable<P: View>(_ path: Path, @ViewBuilder plug: () -> P) -> some View {
        ZStack(alignment: .topLeading) {
            path.stroke(Color(hex: 0xb9c2cb), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            path.stroke(Color(hex: 0xf7f8f9), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            plug()
        }
    }

    private var plugBody: some View {
        RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: 0xe9ecef))
            .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(Color(hex: 0x9aa4ae), lineWidth: 0.8))
            .frame(width: 10, height: 6)
    }

    /// The light: a 14 point dash with a soft glow, the blue of the old wheel comet (card AW).
    private func flow(_ at: @escaping (Double) -> (distance: Double, opacity: Double)) -> some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 60, paused: fixedTime != nil)) { context in
            let light = at(fixedTime ?? context.date.timeIntervalSinceReferenceDate)
            let dash: [CGFloat] = [14, 200]
            ZStack(alignment: .topLeading) {
                Self.pluggedPath
                    .stroke(Color(hex: 0x5aa3f0, opacity: 0.5),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: dash, dashPhase: -light.distance))
                    .blur(radius: 1.5)
                Self.pluggedPath
                    .stroke(Color(hex: 0x7db7f5),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: dash, dashPhase: -light.distance))
            }
            .opacity(light.opacity)
        }
    }
}

/// The first library read's bar (card AY, change 141): 6 points, a faint track and a fill in
/// the selection blue. Until the library knows the total, a part of the blue moves to and fro.
/// Under it, three counts (change 188): "107 playlists", "84 albums", "455 liked songs".
/// The bar and the counts grow at a steady speed from when the names came until the last name
/// has shown (change 197). A slower read shows its own progress.
struct SetupProgress: View {
    let done: Int, total: Int
    /// nil until the playlist list came.
    var playlists: Int?
    var albums = 0
    /// When the playlist names came (`AppState.namesAt`), and how many show. nil before.
    var namesFrom: Double?
    var names = 0
    /// The first read's song count, which sets the pace (change 266). nil before it is known.
    var songs: Int?
    /// The count came this many seconds after the names (`AppState.namesLate`).
    var late: Double?
    /// The playlist list is still being read: the bar and the counts wait at 0 for it.
    var waitsForNames = false
    /// The song count's noun, one and many, from `LibraryWords` ("liked songs" on Spotify).
    var songWords = (one: "liked song", many: "liked songs")
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    /// Change 197: how far the bar and the counts may be, `t` seconds after the names came:
    /// 0 to 1 at a steady speed until the last of `names` names has shown. 1 with no names.
    nonisolated static func grow(at t: Double, names: Int, songs: Int?, late: Double? = nil) -> Double {
        AppState.namesProgress(at: t, names: names, songs: songs, late: late)
    }

    /// How far the bar and the counts may be at `now` (change 197): 0 while the list is read,
    /// so they start when it comes and never jump back; then `grow(at:names:songs:late:)`. 1 when there are
    /// no names to wait for, for example when the list read failed.
    nonisolated static func grow(now: Double, namesFrom: Double?, names: Int, songs: Int?, late: Double? = nil, waiting: Bool) -> Double {
        if let namesFrom { return grow(at: now - namesFrom, names: names, songs: songs, late: late) }
        return waiting ? 0 : 1
    }

    /// The numbers that show at `grow`: the real ones, scaled down and rounded down. The songs
    /// never pass the real read, so a slower read shows its own progress.
    nonisolated static func shown(done: Int, total: Int, playlists: Int?, albums: Int, grow: Double)
        -> (done: Int, playlists: Int?, albums: Int) {
        func part(_ n: Int) -> Int { Int((Double(n) * grow).rounded(.down)) }
        return (min(done, part(total)), playlists.map(part), part(albums))
    }

    /// Change 265: how full the bar is. It grows smoothly with `grow`, not in whole songs, and
    /// never passes the real read.
    nonisolated static func fill(done: Int, total: Int, grow: Double) -> Double {
        guard total > 0 else { return 0 }
        return min(grow, Double(min(done, total)) / Double(total))
    }

    /// The three count lines, as a number and its words. A line is nil until its number is
    /// known: the playlists when the list came, the albums and songs when the read has a total.
    nonisolated static func counts(
        done: Int, total: Int, playlists: Int?, albums: Int, songWords: (one: String, many: String) = ("liked song", "liked songs")
    ) -> [(number: String, words: String)?] {
        func line(_ n: Int?, _ one: String, _ many: String) -> (number: String, words: String)? {
            n.map { ($0.formatted(), $0 == 1 ? one : many) }
        }
        let read = total > 0
        return [
            line(playlists, "playlist", "playlists"),
            line(read ? albums : nil, "album", "albums"),
            line(read ? min(done, total) : nil, songWords.one, songWords.many),
        ]
    }

    /// The widest number that the counts reach at the end: the largest final count, formatted.
    nonisolated static func widest(playlists: Int?, albums: Int, total: Int) -> String {
        max(playlists ?? 0, albums, total).formatted()
    }

    /// The moving part's left edge, as a part of the free track, at time `t`: 0 to 1 and back in 2.4 s, eased.
    static func position(at t: Double) -> Double {
        let u = max(0, t).truncatingRemainder(dividingBy: 2.4) / 2.4
        return u < 0.5 ? Hello.ease(u * 2) : 1 - Hello.ease((u - 0.5) * 2)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: fixedTime != nil || namesFrom == nil)) { context in
            let now = fixedTime ?? context.date.timeIntervalSinceReferenceDate
            let grow = Self.grow(now: now, namesFrom: namesFrom, names: names, songs: songs, late: late, waiting: waitsForNames)
            content(Self.shown(done: done, total: total, playlists: playlists, albums: albums, grow: grow),
                    fill: Self.fill(done: done, total: total, grow: grow))
        }
    }

    private func content(_ shown: (done: Int, playlists: Int?, albums: Int), fill: Double) -> some View {
        let done = shown.done
        let counts = Self.counts(done: done, total: total, playlists: shown.playlists, albums: shown.albums, songWords: songWords)
        return VStack(alignment: .leading, spacing: 6) {
            if total > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(hex: 0x1b1f24, opacity: 0.10))
                        Capsule().fill(Pocket.selection)
                            .frame(width: max(6, geo.size.width * CGFloat(fill)))
                    }
                }
                .frame(height: 6)
                .animation(.linear(duration: 0.3), value: self.done)  // the fill grows between the library's reports
            } else {
                sweep
            }
            // The numbers right-aligned in one column, the words after them. A line not known
            // yet keeps its place, so the lines never jump. 11 pt with a 1.35 line height.
            // The column is as wide as the widest final number from the start, so the words do
            // not move right when a count grows past 999 (CLA-84).
            let widest = Self.widest(playlists: playlists, albums: albums, total: total)
            Grid(alignment: .leading, horizontalSpacing: 3, verticalSpacing: 11 * 0.35) {
                ForEach(counts.indices, id: \.self) { i in
                    GridRow {
                        ZStack(alignment: .trailing) {
                            Text(widest).hidden()
                            SharpText { b in Text(counts[i]?.number ?? "0").font(.helvetica(11 * b)).monospacedDigit() }
                        }
                        .gridColumnAlignment(.trailing)
                        Text(counts[i]?.words ?? "").pocketFont(11)
                    }
                    .opacity(counts[i] == nil ? 0 : 1)
                }
            }
            .font(.helvetica(11))
            .monospacedDigit()
            .foregroundStyle(Color(hex: 0x5d6772))
            .fixedSize()
        }
        .padding(.horizontal, 9)
        .accessibilityElement()
        .accessibilityLabel(Self.label(counts))
    }

    /// "107 playlists, 84 albums, 455 liked songs", or "Getting your music" before any count.
    nonisolated static func label(_ counts: [(number: String, words: String)?]) -> String {
        let known = counts.compactMap { $0.map { "\($0.number) \($0.words)" } }
        return known.isEmpty ? "Getting your music" : known.joined(separator: ", ")
    }

    /// Before the total is known: a part of the blue moves to and fro.
    private var sweep: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: fixedTime != nil)) { context in
            let x = Self.position(at: fixedTime ?? context.date.timeIntervalSinceReferenceDate)
            GeometryReader { geo in
                let part = geo.size.width * 0.35
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0x1b1f24, opacity: 0.10))
                    Capsule().fill(Pocket.selection)
                        .frame(width: part)
                        .offset(x: (geo.size.width - part) * x)
                }
            }
            .frame(height: 6)
        }
    }
}
