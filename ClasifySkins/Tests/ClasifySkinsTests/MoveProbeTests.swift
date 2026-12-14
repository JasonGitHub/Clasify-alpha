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
            let report: (@MainActor @Sendable (String, [Double]) -> Void)? = probe ? { _, _ in } : nil
            let skin = PocketSkin(state: state, interactive: false, phone: true)
                .environment(\.phoneSafeArea, phone.safe)
                .environment(\.animationTime, 1)
                .environment(\.moveFrames, report)
                .frame(width: phone.size.width, height: phone.size.height)
            let renderer = ImageRenderer(content: skin)
            renderer.scale = 3
            return try #require(NSBitmapImageRep(cgImage: try #require(renderer.cgImage)).representation(using: .png, properties: [:]))
        }
        #expect(try pixels(probe: true) == pixels(probe: false))
    }
}
