import AppKit
import CoreGraphics
import Foundation
import SwiftUI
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

    static func plain(side: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(srgbRed: 0.85, green: 0.35, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }

    /// A fresh folder with the 252 pixel file of a detailed picture, as the app writes it.
    static func folderWithFile() throws -> (URL, String) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cla356-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let picture = try #require(LockThumbTests.picture(side: 640))
        let written = try #require(LockCoverFile.write(picture, coverID: "cover", in: folder))
        return (folder, written.name)
    }


    /// The inline thumbnail goes up to 120 pixels: capped too.

    /// A missing file falls back to the thumbnail; a thumbnail under 66 pixels is not made larger.

    /// Real-size pictures (1x, 2x) of the 22 point item on the island's black: a normal and a
    /// detailed cover, from the file and from the thumbnail. `cla356-island-<cover>-<from>[-1x].png`.
}
