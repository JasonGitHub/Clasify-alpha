import Foundation
import Testing
@testable import ClasifyCore

/// #1425 part 2: the list shows with its names, and the covers come after them.
@MainActor @Suite struct ListFirstTests {
    typealias Reader = CatalogCoverReader

    /// A fake catalog that answers each ask only when the test says so.
    @MainActor final class LateCatalog {
        let catalog: CatalogCoverReaderTests.FakeCatalog
        private var waiting: [CheckedContinuation<Void, Never>] = []
        init(_ catalog: CatalogCoverReaderTests.FakeCatalog) { self.catalog = catalog }
        var isAsked: Bool { !waiting.isEmpty }

        func ask(_ keys: [CatalogKey]) async -> CatalogAnswer {
            await withCheckedContinuation { waiting.append($0) }
            return catalog.ask(keys)
        }
        /// Answers the ask that waits, and waits for the reader to go on.
        func answer() async {
            await until { isAsked }
            waiting.removeFirst().resume()
            for _ in 0..<20 { await Task.yield() }
        }
        func until(_ done: () -> Bool) async {
            for _ in 0..<10_000 where !done() { await Task.yield() }
        }
    }

    @MainActor final class Landed {
        var parts: [Reader.Covers] = [], last: [Bool] = []
        func land(_ part: Reader.Covers, _ last: Bool) { parts.append(part); self.last.append(last) }
    }

    /// 1,000 songs on 100 albums; the wait for covers ends at once.
    func early(_ late: LateCatalog, _ songs: [Reader.Song], _ landed: Landed, reader: Reader = Reader(),
               saved: [String: CatalogCover] = [:], wanted: [String] = []) async -> (covers: Reader.Covers, done: Bool) {
        await reader.coversEarly(for: songs, saved: { saved[$0] }, now: 0, sleep: { _ in }, wanted: { wanted },
                                 ask: { await late.ask($0) }, land: landed.land)
    }

    /// Red on main's way: the read waits for every cover, so this never got its names.
    @Test(.timeLimit(.minutes(1))) func theNamesComeBeforeTheCatalogAnswers() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(1_000)
        let late = LateCatalog(catalog), landed = Landed()
        var names: (covers: Reader.Covers, done: Bool)?
        let read = Task { names = await early(late, songs, landed) }
        await late.until { late.isAsked && names != nil }
        #expect(names?.done == false)
        #expect(names?.covers.covers.isEmpty == true && names?.covers.unknown.count == 1_000)
        #expect(landed.parts.isEmpty && catalog.requests == 0)
        while landed.last.last != true, late.isAsked { await late.answer() }
        await read.value
        let all = await Reader().covers(for: songs, saved: { _ in nil }, now: 0) { catalog.ask($0) }
        #expect(landed.last.last == true && landed.parts.last == all)
    }
}
