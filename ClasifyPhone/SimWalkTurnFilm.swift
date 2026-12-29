#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import ClasifySkins
import UIKit

/// CLA-414, check only, never to merge: the same turns filmed with the inputs as on main and with the fix.
extension SimWalkRun {
    func turnFilm() async {
        let first = await account(SimWalkLarge())
        SimWalkLibrary.large?.catalog.open()
        step("film library", first)
        PlayLog.shared.add("simwalk turn: Reduce Motion \(UIAccessibility.isReduceMotionEnabled ? "on" : "off")")
        let films = await filmed("start")
        typealias Turn = (name: String, degrees: Double, frames: Int, swipes: Int)
        let turns: [Turn] = [("quick", 18, 60, 1), ("fast", 40, 40, 1), ("swipes", 22, 8, 8)]
        let songs: (Row) -> Bool = { $0 == .songs }
        for (look, style) in [("dark", UIUserInterfaceStyle.dark), ("light", .light)] {
            Self.keyWindow?.overrideUserInterfaceStyle = style
            for (part, asMain, spin) in [("main", true, false), ("fixed", false, false), ("main spin", true, true), ("fixed spin", false, true)] {
                if look == "light", part == "main spin" { continue }
                WheelAsMain.on = asMain
                store.state.newFastSpinOn = spin
                for t in turns { await one("\(look) \(part) \(t.name)", t, songs) }
            }
        }
        Self.keyWindow?.overrideUserInterfaceStyle = .dark
        store.state.newFastSpinOn = false
        for (part, asMain) in [("main", true), ("fixed", false)] {
            WheelAsMain.on = asMain
            await one("dark \(part) flow", turns[0], { $0 == .coverFlow })
        }
        await one("dark fixed artists", turns[0], { $0 == .artists })
        await one("dark fixed albums", turns[0], { $0 == .albums })
        step("film playlists", await open({ $0 == .playlists }, { $0 == .playlists }))
        await one("dark fixed playlist", ("quick", 18, 20, 1), { if case .playlist = $0 { true } else { false } })
        if films { _ = await filmed("stop") }
        PlayLog.shared.add("simwalk film: walk took \(Int(elapsed)) s")
    }

    private func one(_ name: String, _ t: (name: String, degrees: Double, frames: Int, swipes: Int), _ row: @escaping (Row) -> Bool) async {
        step("turn open \(name)", await open(row, { _ in true }))
        await turn(name, degrees: t.degrees, frames: t.frames, swipes: t.swipes)
        _ = await backToMain()
    }

    private func filmed(_ word: String) async -> Bool {
        let done = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("simwalk-film-\(word)")
        try? FileManager.default.removeItem(at: done)
        PlayLog.shared.add("simwalk film: \(word)")
        return await until(30) { FileManager.default.fileExists(atPath: done.path) }
    }
}
#endif
