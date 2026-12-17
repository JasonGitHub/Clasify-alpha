import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-304: the screen move probe draws nothing: the phone's pixels are the same with it.
extension PocketSnapshotTests {
    @Test func theMoveProbeDrawsNothing() throws {
        var state = phoneLibrary()
        state.stack = [Frame(screen: .main), Frame(screen: .now)]
        let phone = try #require(Self.phones.last)
        func pixels(probe: Bool) throws -> Data {
            var report: (@MainActor @Sendable (String, [Double], FrameRateRequest.MoveReport?) -> Void)?
            if probe { report = { _, _, _ in } }
            let skin = PocketSkin(state: state, interactive: false, phone: true)
                .environment(\.phoneSafeArea, phone.safe)
                .environment(\.animationTime, 1)
                .environment(\.moveFrames, report)
                .frame(width: phone.size.width, height: phone.size.height)
            let renderer = ImageRenderer(content: skin)
            renderer.scale = 3
            let image = try #require(renderer.cgImage)
            let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            return try #require(png)
        }
        #expect(try pixels(probe: true) == pixels(probe: false))
    }
}
