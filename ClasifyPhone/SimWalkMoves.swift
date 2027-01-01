#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import UIKit

/// The moving-screen check (scripts/simwalk/film_moves.swift): the walk with `-SimWalkMoves seed`
/// or `-SimWalkMoves run`, started by darkstart.sh. `seed` leaves what a used phone has: a last song,
/// the main menu's cover addresses and covers on disk. `run` is the next start, filmed: the main
/// menu, a slow turn and then a made finger's fast turns through Songs (Dark, then Light), and
/// Cover Flow open and closed six times. A strip
/// above the device's screen tells each film frame which part it is in and which rows show.
enum SimWalkMoves {
    static let mode: String? = {
        let words = ProcessInfo.processInfo.arguments
        guard let at = words.firstIndex(of: "-SimWalkMoves"), at + 1 < words.count else { return nil }
        return words[at + 1]
    }()

    /// The albums' numbers in the cover addresses, and their colors: one flat color each, far from
    /// the others, so a film frame's mean color says which cover shows, wherever its pan is.
    static let firstAlbum = 2_000
    static let tints: [(UInt8, UInt8, UInt8)] = [
        (200, 40, 40), (40, 170, 50), (50, 60, 210), (200, 180, 40), (180, 50, 190), (40, 170, 190),
        (220, 110, 20), (100, 60, 30), (20, 80, 70), (210, 150, 190), (90, 30, 120), (130, 130, 130),
    ]
    static func tint(_ album: Int) -> (UInt8, UInt8, UInt8)? {
        tints.indices.contains(album - firstAlbum) ? tints[album - firstAlbum] : nil
    }

    /// 78 songs, 3 for each letter, with titles that look different and fit their row.
    static let songs: [Track]? = mode == nil ? nil : Track.titleOrder((0..<78).map { n in
        let parts = ["ba", "nu", "ri", "mo", "ste", "ki", "lo", "wa", "ge", "du", "fi", "po", "ha"]
        let letter = String(UnicodeScalar(UInt8(65 + n / 3))), a = n % tints.count
        let title = letter + "o" + (0..<(1 + n % 3)).map { parts[(n * 5 + $0 * 7) % parts.count] }.joined() + " " + parts[(n * 3 + 1) % parts.count]
        return Track(id: "applemusic:song:swm\(n)", title: title, artist: "Artist " + parts[(n * 8 + 3) % parts.count], duration: 200,
                     coverID: SimWalk.cover(firstAlbum + a, 300),
                     album: Album(id: "applemusic:album:swm\(a)", name: "Album \(a)", artist: "Artist"), disc: 1, number: n + 1,
                     largeCoverID: SimWalk.cover(firstAlbum + a, 1200))
    })

    /// A start's reads, in the order of a real one (CLA-415): the last song at once, Albums right after
    /// it, then the playlists and all songs.
    static func delay(of list: String?) -> Int {
        switch list {
        case Playlist.libraryID: 40
        case Playlist.allSongsID: 450
        case nil: 300  // the playlists
        default: 150
        }
    }

    enum Part: Int { case none, start, slow, turn, rest, menu, opening, flow, closing, menuAgain, slowLight, turnLight, restLight }

    @MainActor private static var strip: CALayer?
    /// 24 cells: one always white, the part (4 bits), the selected row and the first row (8 bits
    /// each, the high bit first), a parity cell that makes the number of white cells even, one
    /// black and one white. A film frame with another pattern does not count.
    @MainActor static func mark(_ part: Part, _ state: AppState) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        let bits = (0..<4).reversed().map { part.rawValue >> $0 & 1 } + (0..<8).reversed().map { state.top.sel >> $0 & 1 }
            + (0..<8).reversed().map { state.top.off >> $0 & 1 }
        let cells = [1] + bits + [bits.reduce(0, +) % 2, 0, 1]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let strip = strip ?? CALayer()
        if strip.superlayer !== window.layer {
            // 12 points a cell, in the black band above the device's screen.
            strip.frame = CGRect(x: (window.bounds.width - 288) / 2, y: 68, width: 288, height: 16)
            strip.zPosition = 10_000
            strip.sublayers = cells.indices.map { i in
                let cell = CALayer()
                cell.frame = CGRect(x: Double(i) * 12, y: 0, width: 12, height: 16)
                return cell
            }
            window.layer.addSublayer(strip)
            self.strip = strip
        }
        for (cell, on) in zip(strip.sublayers ?? [], cells) { cell.backgroundColor = (on == 1 ? UIColor.white : .black).cgColor }
        CATransaction.commit()
    }
}

extension SimWalkRun {
    func moves(_ mode: String) async {
        if mode == "seed" { await seedMoves() } else { await runMoves() }
        PlayLog.shared.add("simwalk moves \(mode): done")
        await wait(30)  // darkstart.sh ends the app
    }

    private func seedMoves() async {
        step("moves main", await reachMain())
        // Cover Flow once, so its covers are on disk, as after a day of use.
        step("moves flow", await open({ $0 == .coverFlow }, { $0 == .coverFlow }))
        for _ in 0..<12 { send(.wheel(1)); await wait(0.2) }
        step("moves flow back", await backToMain())
        step("moves songs", await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } }))
        _ = await until(5) { !self.s.top.loading && self.s.rows(for: self.s.top).count == 78 }
        for _ in 0..<2 { send(.wheel(1)); await wait(0.12) }
        send(.select)
        step("moves song", await until(5) { self.s.top.screen == .now && self.s.current != nil && !self.s.loadPending })
        await wait(1.5)
        send(.play)
        let home = await backToMain()
        // The main menu ends on Now Playing: its cover is the one the next start draws first.
        for _ in 0..<20 where s.rows(for: s.top)[s.top.sel] != .nowPlaying {
            let to = s.rows(for: s.top).firstIndex(of: .nowPlaying) ?? 0
            send(.wheel(to < s.top.sel ? -1 : 1)); await wait(0.12)
        }
        await wait(3)
        step("moves seeded", home && !s.isPlaying && s.mainArt.map(\.coverID) == [s.tracks(in: Playlist.libraryID).first { $0.id == self.s.current?.track }?.coverID])
    }

    private func runMoves() async {
        for _ in 0..<100 where s.top.screen != .main { await wait(0.02) }
        // The first 5 s of the main menu, with no press: the last song and the lists land.
        for _ in 0..<100 { SimWalkMoves.mark(.start, s); await wait(0.05) }
        SimWalkMoves.mark(.none, s)
        step("moves main", s.top.screen == .main && s.current != nil && s.playlistsLoaded)

        step("moves songs", await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } }))
        _ = await until(5) { !self.s.top.loading && self.s.rows(for: self.s.top).count == 78 }
        await wait(1.5)  // the slide and the arriving rows have ended
        await inSongs(.slow, .turn, .rest)
        look(.light)
        await wait(1)
        await inSongs(.slowLight, .turnLight, .restLight)
        look(.unspecified)
        SimWalkMoves.mark(.none, s)
        step("moves songs back", await backToMain())

        step("moves flow", await open({ $0 == .coverFlow }, { $0 == .coverFlow }))
        await wait(2)
        step("moves flow back", await backToMain())
        await wait(2.5)
        for _ in 0..<3 {
            SimWalkMoves.mark(.menu, s); await wait(0.4)
            SimWalkMoves.mark(.opening, s); send(.select); await wait(1.3)
            SimWalkMoves.mark(.flow, s); await wait(0.5)
            SimWalkMoves.mark(.closing, s); send(.menu); await wait(1.2)
            SimWalkMoves.mark(.menuAgain, s); await wait(0.5)
        }
        step("moves end", s.top.screen == .main)
        SimWalkMoves.mark(.none, s)
    }

    private func look(_ style: UIUserInterfaceStyle) { window?.overrideUserInterfaceStyle = style }
    private var window: UIWindow? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first }

    /// A slow turn from the first song to the last gives each row's rest picture. Then a made finger
    /// turns the wheel to each end of the list and past it: quick, fast, and in swipes (CLA-414: the
    /// rows mix only when the steps come from the wheel's own drag).
    private func inSongs(_ slow: SimWalkMoves.Part, _ turn: SimWalkMoves.Part, _ rest: SimWalkMoves.Part) async {
        for _ in 0..<90 where s.top.sel > 0 { send(.wheel(-1)); await wait(0.02) }
        await wait(1)
        SimWalkMoves.mark(slow, s)
        await wait(0.4)  // the first row at rest
        for d in Array(repeating: 1, count: 77) + Array(repeating: -1, count: 8) {
            send(.wheel(d)); SimWalkMoves.mark(slow, s)
            // The fast turns end at the last row, so its picture must not be a dropped one.
            await wait(s.top.sel == 77 ? 0.4 : 0.14)
        }
        for (degrees, frames, swipes) in [(-18.0, 110, 1), (18, 110, 1), (-40, 50, 1), (40, 50, 1), (-22, 8, 14), (22, 8, 14)] {
            await finger(turn, degrees: degrees, frames: frames, swipes: swipes)
            SimWalkMoves.mark(.none, s)
            await wait(0.7)
            SimWalkMoves.mark(rest, s)
            await wait(0.4)
        }
        SimWalkMoves.mark(.none, s)
    }

    /// The wheel turned by a made finger, one move each 1/60 s. The strip gets the state after the
    /// touch event and after the steps that the wheel sends just after it, so in the same drawing.
    private func finger(_ part: SimWalkMoves.Part, degrees: Double, frames: Int, swipes: Int) async {
        guard let window, let wheel = Self.wheelView(in: window) else { return step("moves wheel", false) }
        let box = wheel.convert(wheel.bounds, to: window), r = box.width * 0.36, from = s.top.sel
        var angle = -20.0, was = (s.top.sel, s.top.off), shown = 0, missing: [String] = []
        func point() -> CGPoint { CGPoint(x: box.midX + r * cos(angle * .pi / 180), y: box.midY + r * sin(angle * .pi / 180)) }
        func look() async {
            await withCheckedContinuation { done in
                // As the wheel's own steps (`ClickWheel.afterTouch`), so right after them.
                CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
                    MainActor.assumeIsolated { SimWalkMoves.mark(part, self.s) }
                    done.resume()
                }
                CFRunLoopWakeUp(CFRunLoopGetMain())
            }
            if was != (s.top.sel, s.top.off) { was = (s.top.sel, s.top.off); shown += 1 }
        }
        SimWalkMoves.mark(part, s)
        for _ in 0..<swipes {
            let finger = WalkFinger(at: point(), in: window)
            await wait(0.03)
            for _ in 0..<frames {
                angle += degrees
                finger.move(to: point())
                await look()
                await wait(1.0 / 60)
            }
            finger.lift()
            missing = finger.missing
            for _ in 0..<3 { await look(); await wait(1.0 / 60) }
        }
        PlayLog.shared.add("simwalk moves \(part): \(swipes) x \(frames) moves of \(Int(degrees)) degrees, song \(from) to \(s.top.sel), \(shown) changed the list, missing \(missing)")
        step("moves finger", s.top.sel == (degrees > 0 ? 77 : 0))
    }

    private static func wheelView(in view: UIView) -> UIView? {
        if String(describing: type(of: view)) == "TouchCatcherView" { return view }
        return view.subviews.lazy.compactMap { wheelView(in: $0) }.first
    }
}
#endif
