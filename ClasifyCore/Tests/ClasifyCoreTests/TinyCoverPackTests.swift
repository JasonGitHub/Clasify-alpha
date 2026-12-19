import Foundation
import Testing
@testable import ClasifyCore

/// Tiny on disk (Jason decided 2026-12-19 15:34 JST): the small copies' file layout and when the
/// phone writes it.
@Suite struct TinyCoverPackTests {
    static func copy(_ key: String, _ w: Int = 128, _ h: Int = 128, fill: UInt8 = 7) -> TinyCoverPack.Copy {
        TinyCoverPack.Copy(key: key, width: w, height: h, bytesPerRow: w * 4, pixels: Data(repeating: fill, count: w * 4 * h))
    }

    func entries(_ data: Data) -> [TinyCoverPack.Entry]? { data.withUnsafeBytes { TinyCoverPack.index($0) } }

    @Test func copiesComeBackWithTheirKeysSizesAndPixels() throws {
        let copies = [Self.copy("https://a/300x300bb.jpg", fill: 1), Self.copy("b", 96, 128, fill: 2), Self.copy("ü", 1, 1, fill: 3)]
        let data = TinyCoverPack.encode(copies)
        let read = try #require(entries(data))
        #expect(read.map(\.key) == copies.map(\.key))
        #expect(read.map(\.width) == [128, 96, 1] && read.map(\.height) == [128, 128, 1])
        for (entry, copy) in zip(read, copies) {
            #expect(data.subdata(in: entry.offset..<entry.offset + entry.length) == copy.pixels)
        }
        // The index comes first: the first copy's pixels start after every key.
        #expect(read[0].offset < 200)
        #expect(entries(TinyCoverPack.encode([])) == [])
    }

    /// Any fault: the file is as absent (the copies are built again).
    @Test func aDamagedFileIsAsAbsent() {
        let data = TinyCoverPack.encode([Self.copy("a"), Self.copy("b")])
        #expect(entries(data.dropLast()) == nil)  // cut short
        #expect(entries(data + Data([0])) == nil)  // a byte too many
        var magic = data
        magic[0] = 0
        #expect(entries(magic) == nil)
        var version = data
        version[4] = 9
        #expect(entries(version) == nil)
        var side = data
        side[6] = 96  // copies of another size
        #expect(entries(side) == nil)
        #expect(entries(Data()) == nil)
        #expect(entries(Data("MPTC".utf8)) == nil)
    }

    /// A copy whose numbers do not fit is left out; at most 2,000 copies, the first ones.
    @Test func onlyCopiesThatFitAndAtMost2000() throws {
        let bad = TinyCoverPack.Copy(key: "big", width: 200, height: 200, bytesPerRow: 800, pixels: Data(count: 160_000))
        let short = TinyCoverPack.Copy(key: "short", width: 2, height: 2, bytesPerRow: 8, pixels: Data(count: 3))
        let empty = TinyCoverPack.Copy(key: "", width: 1, height: 1, bytesPerRow: 4, pixels: Data(count: 4))
        #expect(try #require(entries(TinyCoverPack.encode([bad, Self.copy("a", 1, 1), short, empty]))).map(\.key) == ["a"])
        let many = (0..<2003).map { Self.copy("k\($0)", 1, 1) }
        let read = try #require(entries(TinyCoverPack.encode(many)))
        #expect(read.count == TinyCoverPack.maxCopies && read.last?.key == "k1999")
    }

    /// The rules of the writes: changed copies only, never during a build, once a minute while
    /// nothing moves on screen, at once when the app leaves the front.
    @Test func theFileIsWrittenWhenTheCopiesChangedAndTheScreenIsStill() {
        var w = TinyCoverWrites()
        #expect(!w.step(version: 0, now: 0, building: false, still: true, leaving: false))  // nothing changed
        #expect(!w.step(version: 3, now: 1, building: true, still: true, leaving: false))  // a build runs
        #expect(!w.step(version: 3, now: 2, building: false, still: false, leaving: false))  // a glide or a move runs
        #expect(w.step(version: 3, now: 3, building: false, still: true, leaving: false))
        #expect(!w.step(version: 3, now: 100, building: false, still: true, leaving: false))  // written
        #expect(!w.step(version: 4, now: 62, building: false, still: true, leaving: false))  // within a minute
        #expect(w.step(version: 4, now: 63, building: false, still: true, leaving: false))
        #expect(w.step(version: 5, now: 64, building: false, still: false, leaving: true))  // leaving: at once
        w.removed()  // a sign-out removed the file
        #expect(w.step(version: 5, now: 65, building: false, still: true, leaving: false))
    }
}
