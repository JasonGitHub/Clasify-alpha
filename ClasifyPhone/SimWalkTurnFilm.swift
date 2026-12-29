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
        let turns: [Turn] = [("quick", 18, 60, 1), ("fast", 40, 30, 1), ("swipes", 22, 8, 8)]
        Self.keyWindow?.overrideUserInterfaceStyle = .dark
        for link in [true, false] {
            for sends in WheelSends.allCases {
                WheelSends.now = sends
                let part = "\(sends.rawValue) \(link ? "link" : "task")"
                for t in turns { await one("\(part) \(t.name)", t, link) { $0 == .songs } }
                await one("\(part) flow", ("flow", 18, 40, 1), link) { $0 == .coverFlow }
            }
        }
        if films { _ = await filmed("stop") }
        PlayLog.shared.add("simwalk film: walk took \(Int(elapsed)) s")
    }

    private func one(_ name: String, _ t: (name: String, degrees: Double, frames: Int, swipes: Int), _ link: Bool, _ row: @escaping (Row) -> Bool) async {
        step("turn open \(name)", await open(row, { _ in true }))
        WheelSends.waits = []
        await turn(name, degrees: t.degrees, frames: t.frames, swipes: t.swipes, link: link)
        let waits = WheelSends.waits.sorted()
        if let longest = waits.last {
            PlayLog.shared.add("simwalk waits \(name): \(waits.count) inputs, median \(String(format: "%.2f", waits[waits.count / 2])) ms, longest \(String(format: "%.2f", longest)) ms")
        }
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
