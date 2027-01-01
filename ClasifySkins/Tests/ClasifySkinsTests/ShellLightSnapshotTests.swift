import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408, CLA-445: the metal shells against the Mac's own drawing, on the phone body, and
/// which pictures stay in memory.
extension PocketSnapshotTests {
    /// The bytes of a picture as 8-bit sRGB: red, green, blue, unused.
    private func srgbBytes(_ image: CGImage) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }

    /// CLA-445: every shell is the Mac's SwiftUI body (`PocketSkin.device`) at the phone's size.
    /// The corners are left out: a phone's are its screen's. Two renderers never give the same
    /// single pixels: the largest differences, 3 to 8 levels of 255, were next to an edge. On
    /// average, and in every small square, the two are the same to about 1 level.
    @Test func theShellsAreTheMacsOwnDrawing() throws {
        let screens = [(CGSize(width: 375, height: 667), 2), (CGSize(width: 440, height: 956), 3), (CGSize(width: 466, height: 678), 3)]
        for (size, scale) in screens {
            for metal in ShellMetal.allCases {
                let name = "\(metal) \(Int(size.width))"
                let body = PocketSkin.device(metal == .graphite ? .black : .silver, size: size, radius: 40)
                let renderer = ImageRenderer(content: body.frame(width: size.width, height: size.height))
                renderer.scale = CGFloat(scale)
                let mac = try #require(renderer.cgImage), phone = try #require(ShellImages().picture(metal, size: size, scale: CGFloat(scale)))
                try #require(mac.width == phone.width && mac.height == phone.height, "\(name)")
                let (a, b) = (try srgbBytes(mac), try srgbBytes(phone)), (w, h) = (phone.width, phone.height), corner = 64 * scale
                var over = 0, inner = 0, most = 0, at = (0, 0), off = 0, count = 0, blocks = [Int](repeating: 0, count: (w / 48 + 1) * (h / 48 + 1))
                for y in 0..<h {
                    for x in 0..<w where !((x < corner || x >= w - corner) && (y < corner || y >= h - corner)) {
                        let i = (y * w + x) * 4
                        for c in 0..<3 {
                            let d = Int(b[i + c]) - Int(a[i + c])
                            if abs(d) > most { (most, at) = (abs(d), (x, y)) }
                            if abs(d) > 2 {
                                over += 1
                                if min(x, y, w - 1 - x, h - 1 - y) >= 8 * scale { inner = max(inner, abs(d)) }
                            }
                            off += abs(d)
                            count += 1
                            blocks[y / 48 * (w / 48 + 1) + x / 48] += d
                        }
                    }
                }
                let mean: Double = Double(off) / Double(count)
                let block: Double = Double(blocks.map { abs($0) }.max() ?? 0) / Double(48 * 48 * 3)
                print("shell against the Mac: \(name): most \(most) at \(at), mean \(mean), a 48 pixel square \(block), over 2: \(over) of \(count), most 8 points from the edges \(inner)")
                #expect(most <= 10, "\(name): \(most) at \(at)")
                #expect(mean < 1, "\(name)")
                #expect(block < 1.5, "\(name)")
            }
        }
    }

    /// CLA-445: Invisible's shell stays: pure black at every pixel, and no picture is made.
    @Test func theInvisibleShellIsPureBlack() throws {
        let images = ShellImages(), size = CGSize(width: 440, height: 956)
        let renderer = ImageRenderer(content: PhoneShell(shell: .black).environment(\.shellImages, images).frame(width: size.width, height: size.height))
        let bytes = try srgbBytes(try #require(renderer.cgImage))
        #expect(bytes.count == 440 * 956 * 4)
        let lit = bytes.indices.contains { (i: Int) -> Bool in i % 4 != 3 && bytes[i] != 0 }
        #expect(!lit)
        #expect(!images.has(.graphite) && !images.has(.silver))
    }

    /// The shell fills the phone, 1 pixel for 1 pixel, with its tones unchanged: compared on the
    /// left edge, the bottom corner and under the wheel, where no other part draws.
    @Test func theMetalShellsFillThePhone() throws {
        for phone in Self.phones {
            for (build, metal) in [(BodyBuild.graphite, ShellMetal.graphite), (.silver, .silver)] {
                var s = phoneLibrary()
                s.bodyBuild = build
                let bitmap = try renderDark(s, phone, "shell-\(metal.rawValue)", artwork: .none).bitmap
                let (w, h) = (bitmap.pixelsWide, bitmap.pixelsHigh), scale = Double(w) / phone.size.width
                let shell = try #require(ShellImages().picture(metal, size: phone.size, scale: scale)), image = try #require(bitmap.cgImage)
                for (x, y) in [(0, h / 2), (3, h / 2), (8, h / 2), (3, h - 4), (w / 2, h - 1), (w / 2, h - 8), (w - 5, h / 3)] {
                    // The sRGB bytes, as the PNG has them: `colorAt` shifts the dark greys (60 read as 77).
                    let color = try srgbPixel(image, x, y), own = try srgbPixel(shell, x, y)
                    let off: Int = max(abs(color.r - own.r), abs(color.g - own.g), abs(color.b - own.b))
                    #expect(off <= 1, "\(phone.name) \(metal) \(x),\(y)")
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
        s.bodyBuild = .custom
        for (shell, metal) in [(BodyShell.invisible, ShellMetal?.none), (.white, nil), (.graphite, .graphite), (.silver, .silver)] {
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
