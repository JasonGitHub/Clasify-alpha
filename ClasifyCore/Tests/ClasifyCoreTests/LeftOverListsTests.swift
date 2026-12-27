import Foundation
import Testing
@testable import ClasifyCore

/// The saved lists are gone: a `lists.json` left by iPhone builds 142-143 is removed at launch.
struct LeftOverListsTests {
    func file() throws -> LeftOverLists {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lists-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return LeftOverLists(url: folder.appendingPathComponent(LeftOverLists.name))
    }

    @Test func aLeftOverFileIsRemoved() async throws {
        let disk = try file()
        #expect(await disk.remove() == nil)  // none: no line
        try Data(repeating: 7, count: 3_000).write(to: disk.url)
        let line = try #require(await disk.remove())
        #expect(line.hasPrefix("saved lists file: removed, saved lists off ("))
        #expect(!FileManager.default.fileExists(atPath: disk.url.path))
        #expect(await disk.remove() == nil)  // gone: nothing more
    }

    @Test func theFileIsTheOldName() throws {
        let file = try #require(LeftOverLists.inCaches())
        #expect(file.url.lastPathComponent == "lists.json")
    }
}
