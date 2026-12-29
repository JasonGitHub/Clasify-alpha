import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The big letter of a fast wheel turn (#1473, #1491) in a real window while it fades in. A new spin's
/// letter must show alone: not the last spin's letter first, turning into the new one.
///
/// `Kind` finds the cause. `.copy` is `LetterBox`'s text and fade written again here, `.identity` the
/// same with `contentTransition(.identity)` (it still mixed: first run), and `.still` the same with a
/// text that takes no animation, so only the opacity around it fades.
@MainActor @Suite(.serialized, .windowTurn) struct LetterBoxStartTests {
    final class Model: ObservableObject { @Published var letter: String? }

    enum Kind: CaseIterable, Sendable { case app, copy, identity, still }

    struct Copy: View {
        let letter: String?, kind: Kind
        @State private var last = ""
        @ViewBuilder var text: some View {
            switch kind {
            case .identity: Text(letter ?? last).contentTransition(.identity)
            case .still: Text(letter ?? last).transaction { $0.animation = nil }
            default: Text(letter ?? last)
            }
        }
        var body: some View {
            text
                .pocketFont(40, bold: true).foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .background(RoundedRectangle(cornerRadius: 10).fill(PocketPalette.set(.white).letterBox))
                .opacity(letter == nil ? 0 : 1)
                .animation(LetterBox.fade(shows: letter != nil, soft: true), value: letter == nil)
                .onChange(of: letter) { _, new in if let new { last = new } }
        }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        var kind = Kind.app
        var body: some View {
            ZStack {
                Color.white
                switch kind {
                case .app: LetterBox(letter: model.letter, onList: true, soft: true)
                default: Copy(letter: model.letter, kind: kind)
                }
            }
            .frame(width: 62, height: 62)
            .environment(\.pocketMeasures, .phone)
            .motionOn()
        }
    }

    static let size = CGSize(width: 62, height: 62)

    /// One read: how dark the box is over the white ground (0 = no box), and how much of the "O" and
    /// of the "I" shows on it (1 = as strong as the box, 0 = none).
    struct Read { let box: Double, o: Double, i: Double }

    /// The pixels that only the "O" covers, only the "I" covers, and neither covers, from two still pictures.
    struct Letters {
        var o: [Int] = [], i: [Int] = [], ground: [Int] = []
        /// The box at rest.
        var full = 0.0

        init(o a: [UInt8], i b: [UInt8]) throws {
            try #require(a.count == b.count)
            for p in stride(from: 1, to: a.count, by: 4) {  // green
                switch (a[p] > 245, b[p] > 245, a[p] < 130, b[p] < 130) {
                case (true, _, _, true): o.append(p)
                case (_, true, true, _): i.append(p)
                case (_, _, true, true): ground.append(p)
                default: break  // an edge, or a round corner
                }
            }
            try #require(o.count > 100 && i.count > 50 && ground.count > 500, "O \(o.count), I \(i.count), ground \(ground.count)")
            full = 255 - ground.reduce(0.0) { $0 + Double(b[$1]) } / Double(ground.count)
        }

        func read(_ bytes: [UInt8]) -> Read {
            func mean(_ at: [Int]) -> Double { at.reduce(0.0) { $0 + Double(bytes[$1]) } / Double(at.count) }
            let under = mean(ground), box = 255 - under
            guard box > 1 else { return Read(box: 0, o: 0, i: 0) }
            // The box and its letter fade as two layers of one opacity, so part way a whole letter is only
            // that much lighter than the box (first Mac run: box 0.52, letter 0.52).
            let whole = box * min(1, box / full)
            return Read(box: box, o: (mean(o) - under) / whole, i: (mean(i) - under) / whole)
        }
    }

    static func bytes(_ window: NSWindow) throws -> [UInt8] {
        let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        return try #require(K3DRimTests.rgba(image, image.width, image.height))
    }

    @MainActor final class Rig {
        let model = Model()
        let window: NSWindow
        let letters: Letters
        var full: Double { letters.full }

        init(_ kind: Kind = .app) async throws {
            window = TestWindow.open(size: LetterBoxStartTests.size, Scene(model: model, kind: kind))
            var stills: [[UInt8]] = []
            for letter in ["O", "I"] {
                model.letter = letter
                try await BrightnessFadeTests.wait(1)
                stills.append(try LetterBoxStartTests.bytes(window))
            }
            letters = try Letters(o: stills[0], i: stills[1])
        }

        func close() { window.orderOut(nil); window.close() }

        func rest(_ letter: String?) async throws {
            model.letter = letter
            try await BrightnessFadeTests.wait(0.7)
        }

        /// Reads for `seconds`, as fast as the window gives them.
        func reads(_ seconds: Double) async throws -> [Read] {
            let end = CACurrentMediaTime() + seconds
            var out: [Read] = []
            while CACurrentMediaTime() < end {
                try await BrightnessFadeTests.wait(1.0 / 120)
                out.append(letters.read(try LetterBoxStartTests.bytes(window)))
            }
            return out
        }

        /// Part way through a fade.
        func midway(_ read: Read) -> Bool { read.box > 0.1 * full && read.box < 0.9 * full }
        /// Dark enough to tell the letters apart.
        func shows(_ read: Read) -> Bool { read.box > 20 }
    }

    static func onlyI(_ r: Read) -> Bool { r.i > 0.85 && r.o < 0.12 }
    static func onlyO(_ r: Read) -> Bool { r.o > 0.85 && r.i < 0.12 }

    static func line(_ reads: [Read]) -> String {
        reads.map { String(format: "%.0f/%.2f/%.2f", $0.box, $0.o, $0.i) }.joined(separator: " ")
    }

    /// The control: the reads see an old letter that shows half under the new one.
    @Test func theReadsSeeTwoLettersAtOnce() async throws {
        let rig = try await Rig()
        defer { rig.close() }
        let both = TestWindow.open(size: Self.size, ZStack {
            Color.white
            LetterBox(letter: "I", onList: true, soft: true)
            Text("O").pocketFont(40, bold: true).foregroundStyle(.white).opacity(0.5)
        }.frame(width: 62, height: 62).environment(\.pocketMeasures, .phone))
        defer { both.orderOut(nil); both.close() }
        try await BrightnessFadeTests.wait(0.7)
        let read = rig.letters.read(try Self.bytes(both))
        #expect(read.o > 0.3 && !Self.onlyI(read) && !Self.onlyO(read), "\(read)")
    }

    /// A spin ended on "O". The next spin's "I" fades in alone.
    @Test(arguments: Kind.allCases)
    func theNextSpinsLetterFadesInAlone(kind: Kind) async throws {
        let rig = try await Rig(kind)
        defer { rig.close() }
        var mids = 0, mixed = 0
        for _ in 0..<8 where mids < 6 {
            try await rig.rest("O")
            try await rig.rest(nil)
            rig.model.letter = "I"
            let reads = try await rig.reads(0.6)
            print("letter box in, \(kind): box/O/I " + Self.line(reads))
            mids += reads.filter(rig.midway).count
            mixed += reads.filter { rig.shows($0) && !Self.onlyI($0) }.count
            let end = try #require(reads.last)
            #expect(end.box > 0.95 * rig.full && Self.onlyI(end), "\(kind): the fade ends at \(end)")
        }
        #expect(mids >= 4, "\(kind): only \(mids) reads part way: the box did not fade")
        #expect(mixed == 0, "\(kind): the last spin's letter shows in \(mixed) reads of the new letter's fade")
    }

    /// A fast turn changes the letter inside the 0.3 s fade: each read shows the old letter or the new
    /// one, and it does not go back.
    @Test(arguments: Kind.allCases)
    func aLetterThatChangesInTheFadeIsNeverMixed(kind: Kind) async throws {
        let rig = try await Rig(kind)
        defer { rig.close() }
        var mids = 0, mixed = 0
        for _ in 0..<8 where mids < 6 {
            try await rig.rest("O")  // so that no letter of an earlier spin is in the way
            try await rig.rest(nil)
            rig.model.letter = "O"
            _ = try await rig.reads(0.06)
            rig.model.letter = "I"
            let reads = try await rig.reads(0.6)
            print("letter box changes in the fade, \(kind): box/O/I " + Self.line(reads))
            mids += reads.filter(rig.midway).count
            let seen = reads.filter(rig.shows)
            mixed += seen.filter { !Self.onlyI($0) && !Self.onlyO($0) }.count
            let new = seen.map(Self.onlyI)
            #expect(new.last == true && new == new.sorted { !$0 && $1 }, "\(kind): the letter went back: \(Self.line(reads))")
        }
        #expect(mids >= 4, "\(kind): only \(mids) reads part way: the box did not fade")
        #expect(mixed == 0, "\(kind): two letters, or none, in \(mixed) reads")
    }
}
