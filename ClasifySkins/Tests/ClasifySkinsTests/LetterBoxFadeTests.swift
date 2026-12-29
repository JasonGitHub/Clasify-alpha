import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The big letter of a fast wheel turn (#1473, #1491) in a real window while it fades. Other tests
/// read it at rest only. In each read one letter shows, whole: never the last spin's letter with the
/// new one, and never a box with no letter.
@MainActor @Suite(.serialized, .windowTurn) struct LetterBoxFadeTests {
    final class Model: ObservableObject { @Published var letter: String? }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            ZStack {
                Color.white
                LetterBox(letter: model.letter, onList: true, soft: true)
            }
            .frame(width: 62, height: 62)
            .environment(\.pocketMeasures, .phone)
            .motionOn()
        }
    }

    static let size = CGSize(width: 62, height: 62)

    /// One read: how dark the box is over the white ground (0 = no box), and how much of the "O" and
    /// of the "I" shows on it (1 = whole, 0 = none).
    struct Read { let box: Double, o: Double, i: Double }

    /// The pixels that only the "O" covers, only the "I" covers, and neither covers, from two still pictures.
    struct Letters {
        var o: [Int] = [], i: [Int] = [], ground: [Int] = []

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
        }

        func read(_ bytes: [UInt8]) -> Read {
            func mean(_ at: [Int]) -> Double { at.reduce(0.0) { $0 + Double(bytes[$1]) } / Double(at.count) }
            let under = mean(ground), box = 255 - under
            guard box > 1 else { return Read(box: 0, o: 0, i: 0) }
            return Read(box: box, o: (mean(o) - under) / box, i: (mean(i) - under) / box)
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
        /// The box at rest.
        let full: Double

        init() async throws {
            window = TestWindow.open(size: LetterBoxFadeTests.size, Scene(model: model))
            var stills: [[UInt8]] = []
            for letter in ["O", "I"] {
                model.letter = letter
                try await BrightnessFadeTests.wait(1)
                stills.append(try LetterBoxFadeTests.bytes(window))
            }
            letters = try Letters(o: stills[0], i: stills[1])
            full = letters.read(stills[1]).box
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
                out.append(letters.read(try LetterBoxFadeTests.bytes(window)))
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

    /// A spin ended on "O". The next spin's "I" fades in alone, and fades out alone.
    @Test func theNextSpinsLetterFadesInAndOutAlone() async throws {
        let rig = try await Rig()
        defer { rig.close() }
        for (name, shows) in [("in", true), ("out", false)] {
            var mids = 0
            for _ in 0..<8 where mids < 4 {
                try await rig.rest("O")
                try await rig.rest(nil)
                if !shows { try await rig.rest("I") }
                rig.model.letter = shows ? "I" : nil
                let reads = try await rig.reads(0.6)
                print("letter box \(name): box/O/I " + Self.line(reads))
                mids += reads.filter(rig.midway).count
                #expect(reads.filter(rig.shows).allSatisfy(Self.onlyI), "fade \(name): two letters, or none: \(Self.line(reads))")
                let end = try #require(reads.last)
                #expect(shows ? end.box > 0.95 * rig.full : end.box < 0.05 * rig.full, "fade \(name) ends at \(end.box) of \(rig.full)")
            }
            #expect(mids >= 4, "fade \(name): only \(mids) reads part way: the box did not fade")
        }
    }

    /// A fast turn changes the letter each two steps, inside the 0.3 s fade: each read shows the old
    /// letter or the new one, and it does not go back.
    @Test func aLetterThatChangesInTheFadeIsNeverMixed() async throws {
        let rig = try await Rig()
        defer { rig.close() }
        var mids = 0
        for _ in 0..<8 where mids < 4 {
            try await rig.rest(nil)
            rig.model.letter = "O"
            _ = try await rig.reads(0.06)
            rig.model.letter = "I"
            let reads = try await rig.reads(0.6)
            print("letter box changes in the fade: box/O/I " + Self.line(reads))
            mids += reads.filter(rig.midway).count
            let seen = reads.filter(rig.shows)
            #expect(seen.allSatisfy { Self.onlyI($0) || Self.onlyO($0) }, "two letters, or none: \(Self.line(reads))")
            let new = seen.map(Self.onlyI)
            #expect(new.last == true && new == new.sorted { !$0 && $1 }, "the letter went back: \(Self.line(reads))")
        }
        #expect(mids >= 4, "only \(mids) reads part way: the box did not fade")
    }
}
