import CoreGraphics
import Foundation
import ImageIO

/// CLA-240 step B (Jason decided 2026-12-14 10:11 JST): the lock card's sharp cover. The app
/// writes the playing song's cover to one file in the App Group container, which the "myPod
/// Lock" extension can read; the card's content names the file (`LockCardContent.coverFile`).
/// One file at a time: a new song's file replaces the last one, and no song removes it. The
/// small thumbnail in the content stays, for a file that is missing or does not read.
public enum LockCoverFile {
    /// The App Group of the app and the extension (Phone.entitlements, Lock.entitlements).
    public static let groupID = "group.com.cappyai.mypod"
    /// The card's cover is 84 points (`LockCard.cover`): 252 pixels at 3x.
    public static let side = 252
    static let prefix = "lock-cover-", suffix = ".jpg"

    /// The App Group's folder, or nil when the app is not signed with the group.
    public static func folder() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    /// The file's name for a cover: the same cover always has the same name, so the card can
    /// tell that the file is the playing song's. FNV-1a, so it is the same in every launch.
    public static func name(for coverID: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in coverID.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return prefix + String(hash, radix: 16) + suffix
    }

    /// Writes `image`, filled into a `side` square, as a JPEG, and removes every other cover
    /// file. Returns the file's name and size in bytes, or nil when it could not be written.
    public static func write(_ image: CGImage, coverID: String, in folder: URL) -> (name: String, bytes: Int)? {
        let name = name(for: coverID)
        guard let square = LockCardContent.scaled(image, side: side),
              let data = LockCardContent.jpeg(square, quality: 0.8)
        else { return nil }
        do {
            try data.write(to: folder.appendingPathComponent(name), options: .atomic)
        } catch {
            return nil
        }
        clear(in: folder, keeping: name)
        return (name, data.count)
    }

    /// The cover in the file `name`, or nil when it is missing or does not decode.
    public static func read(_ name: String, in folder: URL) -> CGImage? {
        guard name.hasPrefix(prefix), name.hasSuffix(suffix), !name.contains("/"),
              let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// CLA-356: the cover in the file `name`, decoded straight to at most `maxPixels` on its
    /// longer side (ImageIO's thumbnail: the 252 pixel image is never decoded whole), or nil.
    public static func read(_ name: String, in folder: URL, maxPixels: Int) -> CGImage? {
        guard name.hasPrefix(prefix), name.hasSuffix(suffix), !name.contains("/"),
              let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL, nil)
        else { return nil }
        return downscaled(source, maxPixels: maxPixels)
    }

    /// The image of `source` at most `maxPixels` on its longer side; a smaller one keeps its size.
    static func downscaled(_ source: CGImageSource, maxPixels: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The sharp cover for the card's content: its file in the App Group, or nil.
    public static func image(for content: LockCardContent) -> CGImage? {
        guard let name = content.coverFile, let folder = folder() else { return nil }
        return read(name, in: folder)
    }

    /// Removes the cover files, all but `keeping`.
    public static func clear(in folder: URL, keeping: String? = nil) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix(prefix) && name.hasSuffix(suffix) && name != keeping {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }
}
