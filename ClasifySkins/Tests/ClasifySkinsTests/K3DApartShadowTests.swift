import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-105 (Jason's take-apart picture, 17:45 JST 11-16): the closed body's shadow fades out
/// as the device opens, and back in as it closes. Closed, it is exactly today's shadow.
@MainActor struct K3DApartShadowTests {
    func bytes<V: View>(_ view: V) throws -> [UInt8] {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        return try #require(K3DTextures.picture(image))
    }

    let ground = Color(.sRGB, red: 0.9, green: 0.9, blue: 0.9)
    let margin = EdgeInsets(top: 5, leading: 60, bottom: 90, trailing: 60)


    /// Closed (ex 0), the shadow is today's, pixel for pixel, at rest and turned.

    /// Open (ex from 0.15 to 1), at any turn or tilt a drag gives, no shadow shows: only the ground.
}
