import ClasifyCore
import ClasifySkins
import Foundation
import QuartzCore
import SwiftUI
import UIKit

/// CLA-375 (log only, proof first): at the end of a Back move the left list box grows wider,
/// then slides back. For each push and pop this traces, on its own display link from the move's
/// start to `after` seconds past its end: the drawn x of the list box's right edge
/// (`PaneEdgeMarkerView`) and of each screen (`MoveMarkerView`), and what each clocked side
/// computed (`MoveSideSample`). Play log lines "move trace <name> ...". Places are
/// window points (the screen is drawn scaled). CLA-393: each tick also gives the last side each
/// clocked side computed ("last ...") and the last side each `ScreenMove` drew ("drawn ...",
/// SwiftUI animates it), to compare with the drawn places. A header line, then the ticks and the sides in lines of at most 800 characters; at most `cap` moves per launch for each name and clock way.
/// LIMIT: its own link may keep the display at its high rate for `after` seconds past a move.
@MainActor
final class MoveTrace: NSObject {
    static let shared = MoveTrace()
    /// How long past the move's end it traces: the bounce lasts about 7 frames after it.
    static let after = 0.35
    /// The most traced moves per launch for each name and clock way (Codex on #1092: the pops with
    /// the clock off still get their traces after the pushes and pops with it on).
    #if SIM_WALK
    static let cap = 1000  // the Simulator walk traces every move (its 3 fast Backs come after other pops)
    #else
    static let cap = 3
    #endif

    private var link: CADisplayLink?
    private var name = "", seq = 0, length = 0.0, clocked = false, start = 0.0
    private var ticks: [String] = []
    private var sides: [String] = []
    private var traced: [String: Int] = [:]
    /// CLA-393 (log only): the last side each clocked side computed in this trace, by its name
    /// ("screen out 8"), so each tick shows it next to the drawn places.
    private var lastSides: [String: Double] = [:]
    /// CLA-393 (log only): the last side each `ScreenMove` drew (SwiftUI animates it), by the
    /// name of its clocked side.
    private var lastDrawn: [String: Double] = [:]

    var sink: MoveTraceSink {
        MoveTraceSink(began: { MoveTrace.shared.began($0, seq: $1, length: $2, clocked: $3) },
                      side: { MoveTrace.shared.side($0) },
                      drawn: { MoveTrace.shared.drawn($0, side: $1) })
    }

    /// CLA-394 (log only, remove before 1.0): every clocked move's screen sides, also past `cap`:
    /// the range of `moving` the sides' bodies ran with and of the sides `ScreenMove` drew. One
    /// line when the move ends ("moving 0.00 to 0.00" = the move was drawn at its rest places).
    private var summing = false, sumName = "", sumSeq = 0
    private var moving: ClosedRange<Double>?, drawnSides: ClosedRange<Double>?

    func began(_ name: String, seq: Int, length: Double, clocked: Bool) {
        flush()
        endSummary()
        if clocked {
            summing = true; sumName = name; sumSeq = seq; moving = nil; drawnSides = nil
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(length + Self.after))
                self?.endSummary(seq: seq)
            }
        }
        #if !SIM_WALK
        if name.hasPrefix("doors") { return }  // CLA-394: door traces only in the Simulator walk
        #endif
        let key = "\(name) \(clocked)"
        guard traced[key, default: 0] < Self.cap else { return }
        traced[key, default: 0] += 1
        self.name = name; self.seq = seq; self.length = length; self.clocked = clocked
        start = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func side(_ s: MoveSideSample) {
        if summing && !s.push { moving = Self.widen(moving, s.moving) }  // CLA-394
        guard link != nil else { return }
        let t = Self.ms(CACurrentMediaTime() - start)
        let way = s.entering ? "in" : "out"
        let progress = s.progress.map { Self.f2($0) } ?? "none"
        let now = s.clockNow.map { "\(Self.ms($0 - start))" } ?? "none"
        let seqs = s.clockSeqs.map(String.init).joined(separator: " ")
        sides.append("\(t) \(s.push ? "push" : "screen") \(way) seq \(s.seq) m \(Self.f2(s.moving)) p \(progress) s \(Self.f2(s.side)) c \(now) moves \(seqs)")
        lastSides["\(s.push ? "push" : "screen") \(way) \(s.seq)"] = s.side
    }

    func drawn(_ name: String, side: Double) {
        if summing { drawnSides = Self.widen(drawnSides, side) }  // CLA-394
        guard link != nil else { return }
        lastDrawn[name] = side
    }

    @objc private func step(_ link: CADisplayLink) {
        let edges = PaneEdgeMarkerView.all.allObjects.compactMap { $0.drawnPlace()?.x }.sorted()
        let screens = MoveMarkerView.all.allObjects.compactMap { $0.drawnPlace()?.x }.sorted()
        ticks.append("\(Self.ms(link.timestamp - start)) e \(Self.places(edges)) s \(Self.places(screens))"
                     + " last \(Self.lastText(lastSides)) drawn \(Self.lastText(lastDrawn))")
        if link.timestamp - start > length + Self.after { flush() }
    }

    /// CLA-394: the sides line of the move `seq` (nil: whichever runs), once.
    private func endSummary(seq: Int? = nil) {
        guard summing, seq == nil || seq == sumSeq else { return }
        summing = false
        PlayLog.shared.add("move sides \(sumName): seq \(sumSeq), " + Self.sidesText(moving: moving, drawn: drawnSides))
    }

    /// CLA-394: "moving 0.00 to 1.00, drawn -1.00 to 0.00"; "none" where no body ran.
    nonisolated static func sidesText(moving: ClosedRange<Double>?, drawn: ClosedRange<Double>?) -> String {
        func text(_ r: ClosedRange<Double>?) -> String { r.map { "\(f2($0.lowerBound)) to \(f2($0.upperBound))" } ?? "none" }
        return "moving \(text(moving)), drawn \(text(drawn))"
    }

    nonisolated static func widen(_ r: ClosedRange<Double>?, _ x: Double) -> ClosedRange<Double> {
        guard let r else { return x...x }
        return min(r.lowerBound, x)...max(r.upperBound, x)
    }

    /// The trace so far goes to the play log as one line, and the link stops.
    private func flush() {
        link?.invalidate()
        link = nil
        guard !ticks.isEmpty || !sides.isEmpty else { return }
        PlayLog.shared.add("move trace \(name): seq \(seq), clocked \(clocked ? "yes" : "no"), length \(Self.ms(length)) ms, "
            + "ticks \(ticks.count), sides \(sides.count)")
        for (part, text) in [("ticks", ticks), ("sides", sides)] {
            let chunks = Self.chunks(text)
            for (i, chunk) in chunks.enumerated() {
                PlayLog.shared.add("move trace \(name) seq \(seq) \(part) \(i + 1) of \(chunks.count): \(chunk)")
            }
        }
        ticks = []
        sides = []
        lastSides = [:]
        lastDrawn = [:]
    }

    /// CLA-393 (log only): "screen out 8 -0.60, screen in 9 0.40", sorted by name; "none" before
    /// any side ran in this trace.
    nonisolated static func lastText(_ sides: [String: Double]) -> String {
        sides.isEmpty ? "none" : sides.sorted { $0.key < $1.key }.map { "\($0.key) \(f2($0.value))" }.joined(separator: ", ")
    }

    /// The entries in lines of at most `width` characters, so no log line is cut.
    nonisolated static func chunks(_ entries: [String], width: Int = 800) -> [String] {
        var out: [String] = [], line = ""
        for entry in entries {
            if !line.isEmpty, line.count + entry.count + 2 > width {
                out.append(line)
                line = ""
            }
            line += line.isEmpty ? entry : "; " + entry
        }
        if !line.isEmpty { out.append(line) }
        return out
    }

    nonisolated static func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }
    nonisolated static func f2(_ x: Double) -> String { String(format: "%.2f", x) }
    nonisolated static func places(_ xs: [CGFloat]) -> String {
        xs.isEmpty ? "none" : xs.map { String(format: "%.1f", Double($0)) }.joined(separator: " ")
    }
}

/// CLA-375 (log only): a 1 x 1 clear UIKit view at the list box's top right
/// (`EnvironmentValues.paneEdgeMarker`). It draws nothing, takes no touch and is not in the
/// accessibility tree. Apart from `MoveMarkerView`, so the move line's drawn steps stay as they are.
final class PaneEdgeMarkerView: UIView {
    @MainActor static let all = NSHashTable<PaneEdgeMarkerView>.weakObjects()
}

struct PaneEdgeMarker: UIViewRepresentable {
    func makeUIView(context: Context) -> PaneEdgeMarkerView {
        let view = PaneEdgeMarkerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        PaneEdgeMarkerView.all.add(view)
        return view
    }

    func updateUIView(_ view: PaneEdgeMarkerView, context: Context) {}
}
