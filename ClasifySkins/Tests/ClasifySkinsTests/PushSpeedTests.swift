import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone screen push, version 2 "Softer start" (Jason "Okay, let's do it." 15:45 JST 12-18;
/// spec `design-review/iphone-cx/push-speed/push-speed-build-spec.md`): 0.28 s on
/// cubic-bezier(0.3, 0.6, 0.3, 1). The Mac keeps 0.22 s on (0.2, 0.7, 0.3, 1).
@Suite struct PushSpeedTests {
    @Test func thePhonePushIsSlowerWithASofterStart() {
        #expect(PocketMeasures.phone.push.time == 0.28)
        #expect(PocketMeasures.phone.push.curve == [0.3, 0.6, 0.3, 1])
    }

    @Test func theMacPushIsUnchanged() {
        #expect(PocketMeasures().push.time == 0.22)
        #expect(PocketMeasures().push.curve == [0.2, 0.7, 0.3, 1])
        #expect(PocketMeasures().push == .mac)
    }

    /// The old screen stays until the slide ends: the wait follows the push's own time.
    @Test func theOldScreenStaysForThePushTime() {
        #expect(PocketScreen.stayTime(PocketMeasures.phone.push) == 0.28)
        #expect(PocketScreen.stayTime(PocketMeasures().push) == 0.22)
    }

    /// The 120 Hz request's cap (CLA-364) follows the push's time.
    @Test func theFastFramesCapFollowsThePushTime() {
        #expect(PocketScreen.pushLength(PocketMeasures.phone.push) == 0.28)
        #expect(PocketScreen.pushLength(PocketMeasures().push) == 0.22)
    }

    /// The curve: 0 at the start, 1 at the end, never back, and the spec's biggest jump per
    /// 60 Hz frame on the Pro Max's 391 point screen: about 54 points (101 today).
    @Test func theBiggestJumpAt60HzIsAbout54Points() {
        func biggest(_ push: PushTiming) -> Double {
            let frames = Int((push.time * 60).rounded(.up))
            var last = 0.0, most = 0.0
            for n in 1...frames {
                let p = push.progress(at: min(push.time, Double(n) / 60))
                #expect(p >= last)
                most = max(most, (p - last) * 391.2)
                last = p
            }
            #expect(abs(last - 1) < 1e-9)
            return most
        }
        #expect(PocketMeasures.phone.push.progress(at: 0) == 0)
        #expect(abs(biggest(PocketMeasures.phone.push) - 54) < 3)
        #expect(abs(biggest(PocketMeasures().push) - 101) < 4)
    }
}

/// Designer 2's MATCH pictures: one push forward (main menu -> Playlists) at each 60 Hz frame,
/// at real size (1x and 3x, Pro Max screen), drawn from the curve: the old screen at
/// -p x width, the new one at (1 - p) x width.
@Suite @MainActor struct PushSpeedPictures {
    static let width: CGFloat = 391.2

    func screen(_ state: AppState, scale: CGFloat) throws -> CGImage {
        let view = PocketScreen(state: state, bezel: false)
            .environment(\.pocketMeasures, .phone)
            .environment(\.animationTime, 1000)
            .scaleEffect(Self.width / Pocket.screenWidth, anchor: .topLeading)
            .frame(width: Self.width, height: PocketMeasures.phone.screenHeight * Self.width / Pocket.screenWidth, alignment: .topLeading)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

    @Test func thePushFrames() throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        var old = AppState(platform: .phone)
        old.service = .appleMusic
        old.stack = [Frame(screen: .main)]
        var new = old
        new.stack = [Frame(screen: .main), Frame(screen: .settings)]
        let push = PocketMeasures.phone.push
        for scale in [1, 3] as [CGFloat] {
            let a = try screen(old, scale: scale), b = try screen(new, scale: scale)
            let w = a.width, h = a.height
            for n in 0...Int((push.time * 60).rounded(.up)) {
                let p = push.progress(at: min(push.time, Double(n) / 60))
                let context = try #require(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: w, height: h))
                let shift = (p * Double(w)).rounded()
                context.draw(a, in: CGRect(x: -shift, y: 0, width: Double(w), height: Double(h)))
                context.draw(b, in: CGRect(x: Double(w) - shift, y: 0, width: Double(w), height: Double(h)))
                let image = try #require(context.makeImage())
                let name = String(format: "push-v2-frame%02d-%03dms-%.1fpt@%dx.png", n, Int((Double(n) / 60 * 1000).rounded()),
                                  p * Self.width, Int(scale))
                let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
    }
}
