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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) copiesComeBackWithTheirKeysSizesAndPixels") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDamagedFileIsAsAbsent") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyCopiesThatFitAndAtMost2000") }

        let bad = TinyCoverPack.Copy(key: "big", width: 200, height: 200, bytesPerRow: 800, pixels: Data(count: 160_000))
        let short = TinyCoverPack.Copy(key: "short", width: 2, height: 2, bytesPerRow: 8, pixels: Data(count: 3))
        let empty = TinyCoverPack.Copy(key: "", width: 1, height: 1, bytesPerRow: 4, pixels: Data(count: 4))
        #expect(try #require(entries(TinyCoverPack.encode([bad, Self.copy("a", 1, 1), short, empty]))).map(\.key) == ["a"])
        let many = (0..<2003).map { Self.copy("k\($0)", 1, 1) }
        let read = try #require(entries(TinyCoverPack.encode(many)))
        #expect(read.count == TinyCoverPack.maxCopies && read.last?.key == "k1999")
    }

    /// CTO on #1070: the streamed write gives the same bytes as `encode`, one copy at a time; a
    /// copy whose pixels do not come stops it.
    @Test func theStreamedFileIsTheSameAsTheWholeOne() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStreamedFileIsTheSameAsTheWholeOne") }

        let copies = [Self.copy("a", fill: 1), Self.copy("b", 96, 128, fill: 2), Self.copy("big", 1, 1, fill: 3)]
            + [TinyCoverPack.Copy(key: "", width: 1, height: 1, bytesPerRow: 4, pixels: Data(count: 4))]
        let heads = TinyCoverPack.kept(copies.map {
            TinyCoverPack.Head(key: $0.key, width: $0.width, height: $0.height, bytesPerRow: $0.bytesPerRow)
        })
        var out = Data()
        var pieces = 0, largest = 0
        let written = try TinyCoverPack.stream(heads, pixels: { head in copies.first { $0.key == head.key }?.pixels }) {
            out.append($0)
            pieces += 1
            largest = max(largest, $0.count)
        }
        #expect(out == TinyCoverPack.encode(copies) && written == out.count)
        #expect(pieces == 4 && largest == 128 * 4 * 128)  // the index, then one copy at a time
        let many = (0..<2003).map { TinyCoverPack.Head(key: "k\($0)", width: 1, height: 1, bytesPerRow: 4) }
        #expect(TinyCoverPack.kept(many).count == TinyCoverPack.maxCopies)
        #expect(throws: TinyCoverPack.StreamFault.self) {
            try TinyCoverPack.stream(heads, pixels: { $0.key == "b" ? nil : Data(count: $0.length) }) { _ in }
        }
        #expect(throws: TinyCoverPack.StreamFault.self) {
            try TinyCoverPack.stream(heads, pixels: { _ in Data(count: 3) }) { _ in }
        }
    }

    /// The rules of the writes: changed copies only, never during a build, once a minute while
    /// nothing moves on screen, at once when the app leaves the front.
    @Test func theFileIsWrittenWhenTheCopiesChangedAndTheScreenIsStill() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFileIsWrittenWhenTheCopiesChangedAndTheScreenIsStill") }

        var w = TinyCoverWrites()
        func step(_ version: Int, _ now: Double, building: Bool = false, still: Bool = true, leaving: Bool = false) -> Bool {
            w.step(version: version, now: now, building: building, still: still, leaving: leaving)
        }
        #expect(!step(0, 0))  // nothing changed
        #expect(!step(3, 1, building: true))  // a build runs
        #expect(!step(3, 2, still: false))  // a glide or a move runs
        #expect(!step(3, 20))  // CTO on #1070: copies came 19 s ago, more may still come
        #expect(step(3, 31))
        #expect(!step(3, 100))  // written
        #expect(!step(4, 62))  // within a minute
        #expect(!step(4, 91))  // a minute, but the copies changed 29 s ago
        #expect(step(4, 92))
        #expect(step(5, 93, still: false, leaving: true))  // leaving: at once
        w.removed()  // a sign-out removed the file
        #expect(!step(5, 94))
        #expect(step(5, 124))
    }
}
