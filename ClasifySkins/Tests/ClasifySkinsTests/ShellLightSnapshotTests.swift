import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the metal shells on the phone body, against `ShellLight`'s own pixels, and which
/// pictures stay in memory.
extension PocketSnapshotTests {
    /// The shell fills the phone, 1 pixel for 1 pixel, with its tones unchanged: compared on the
    /// left edge, the bottom corner and under the wheel, where no other part draws.
    @Test func theMetalShellsFillThePhone() throws {
        for phone in Self.phones {
            for (build, metal) in [(BodyBuild.graphite, ShellMetal.graphite), (.silver, .silver)] {
                var s = phoneLibrary()
                s.bodyBuildTest = true
                s.bodyBuild = build
                let bitmap = try renderDark(s, phone, "shell-\(metal.rawValue)", artwork: .none).bitmap
                let (w, h) = (bitmap.pixelsWide, bitmap.pixelsHigh), scale = Double(w) / phone.size.width
                let light = ShellLight(metal, width: w, height: h, scale: scale,
                                       corners: .of(width: phone.size.width, height: phone.size.height, scale: scale))
                let expected = light.pixels(), image = try #require(bitmap.cgImage)
                for (x, y) in [(0, h / 2), (3, h / 2), (8, h / 2), (3, h - 4), (w / 2, h - 1), (w / 2, h - 8), (w - 5, h / 3)] {
                    // The sRGB bytes, as the PNG has them: `colorAt` shifts the dark greys (60 read as 77).
                    let color = try srgbPixel(image, x, y), tone = Int(expected[(y * w + x) * 4])
                    #expect(abs(color.r - tone) <= 1, "\(phone.name) \(metal) \(x),\(y)")
                    #expect(color.r == color.g && color.g == color.b, "grey")
                }
            }
        }
    }

    /// The picture drawn ahead is the one that the skin shows: the size noted under today's black
    /// body is the size that a metal shell asks for, on every phone, so nothing is drawn twice.
    @Test func theBlackBodyNotesTheSizeTheMetalOneAsksFor() async throws {
        for phone in Self.phones {
            func noted(_ shell: BuildParts.Shell) async throws -> ShellImages.Place? {
                let images = ShellImages()
                let view = PhoneBody(screenHeight: 225, parts: BuildParts(shell: shell)) { Color.clear } wheel: { _, _ in Color.clear }
                let window = NSWindow(contentRect: CGRect(origin: .zero, size: phone.size), styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = NSHostingView(rootView: view.environment(\.phoneSafeArea, phone.safe).environment(\.shellImages, images))
                window.orderFrontRegardless()
                for _ in 0..<50 where images.noted == nil { try await Task.sleep(for: .milliseconds(20)) }
                window.orderOut(nil)
                window.close()
                return images.noted
            }
            let black = try await noted(.black), silver = try await noted(.silver)
            #expect(black?.size == phone.size && black == silver, "\(phone.name)")
        }
    }

    /// A custom build's shell counts as shown, so its picture stays after the menu.
    @Test func aCustomBuildKeepsItsShell() {
        var s = phoneLibrary()
        s.bodyBuildTest = true
        s.bodyBuild = .custom
        for (shell, metal) in [(BodyShell.invisible, ShellMetal?.none), (.graphite, .graphite), (.silver, .silver)] {
            s.custom.shell = shell
            #expect(ShellImages.metal(in: s) == metal)
        }
    }

    @Test func aShellPictureIsDrawnOnceAndDropped() {
        let images = ShellImages(), size = CGSize(width: 375, height: 667)
        var keep = ShellKeep()
        images.note(.init(size: size, scale: 1))
        images.run(keep.step(used: .silver, choosing: true))
        images.settle()
        #expect(images.has(.silver) && images.has(.graphite))
        let first = images.picture(.silver, size: size, scale: 1)
        #expect(first != nil && first === images.picture(.silver, size: size, scale: 1), "the same picture, not a new one")
        images.run(keep.step(used: .silver, choosing: false))
        images.settle()
        #expect(images.has(.silver) && !images.has(.graphite))
        #expect(images.picture(.silver, size: CGSize(width: 667, height: 375), scale: 1) == nil, "none for a phone on its side")
        #expect(first === images.picture(.silver, size: size, scale: 1), "and the upright one stays")
    }
}
