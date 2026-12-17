import CoreGraphics
import Foundation
import Testing

@testable import ClasifySkins

/// CLA-356 (Jason 11:06 JST 12-17): the Dynamic Island's minimal item drew a plain grey square,
/// while the expanded view showed the cover. A Live Activity image must not have more pixels
/// than its presentation (Apple engineer, forum 765871; forum 716902: "Widget archival failed due
/// to image being too large"); the compact and minimal items are 22 points, 66 pixels at 3x, and
/// they drew the 252 pixel file. The image they get is now at most 66 pixels.
@Suite struct LockIslandTests {
    static let at = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static func content(cover: Data?, file: String?) -> LockCardContent {
        LockCardContent(title: "Song", artist: "Artist", album: "Album", position: 3, count: 10, playing: true,
                        elapsed: 67, duration: 222, at: at, cover: cover, coverFile: file)
    }

    /// A fresh folder with the 252 pixel file of a detailed picture, as the app writes it.
    static func folderWithFile() throws -> (URL, String) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cla356-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let picture = try #require(LockThumbTests.picture(side: 640))
        let written = try #require(LockCoverFile.write(picture, coverID: "cover", in: folder))
        return (folder, written.name)
    }

    @Test func theFileGivesAtMost66Pixels() throws {
        let (folder, name) = try Self.folderWithFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(LockCoverFile.read(name, in: folder)?.width == LockCoverFile.side)  // the file itself stays 252
        let image = try #require(LockIslandCover.islandImage(for: Self.content(cover: nil, file: name), in: folder))
        #expect(image.width <= LockIslandCover.islandPixels && image.height <= LockIslandCover.islandPixels,
                "\(image.width) x \(image.height)")
        #expect(image.width == LockIslandCover.islandPixels)  // scaled down, not to a smaller size
    }

    /// The inline thumbnail goes up to 120 pixels: capped too.
    @Test func the120PixelThumbnailGivesAtMost66Pixels() throws {
        let picture = try #require(LockThumbTests.picture(side: 640))
        let small = try #require(LockCardContent.scaled(picture, side: 120))
        let cover = try #require(LockCardContent.jpeg(small, quality: 0.35))
        let content = Self.content(cover: cover, file: nil)
        #expect(content.coverImage?.width == 120)
        let image = try #require(LockIslandCover.islandImage(for: content, in: nil))
        #expect(image.width <= LockIslandCover.islandPixels && image.height <= LockIslandCover.islandPixels,
                "\(image.width) x \(image.height)")
    }

    /// A missing file falls back to the thumbnail; a thumbnail under 66 pixels is not made larger.
    @Test func aMissingFileGivesTheThumbnailAtItsOwnSize() throws {
        let picture = try #require(LockThumbTests.picture(side: 640))
        let small = try #require(LockCardContent.scaled(picture, side: 40))
        let cover = try #require(LockCardContent.jpeg(small, quality: 0.5))
        let folder = FileManager.default.temporaryDirectory
        let image = try #require(LockIslandCover.islandImage(for: Self.content(cover: cover, file: "lock-cover-gone.jpg"), in: folder))
        #expect(image.width == 40)
        #expect(LockIslandCover.islandImage(for: Self.content(cover: nil, file: nil), in: folder) == nil)
    }
}
