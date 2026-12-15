import Testing

@testable import ClasifySkins

/// CLA-196 (frame test on #715: a copy of the device 31 pt up for one frame as the window shrank):
/// the Metal layer is visible only for a frame that shows the body or its shadow, so a late or
/// old frame at rest can never show.
@Suite(.timed) struct K3DLayerOpacityTests {
    @Test func atRestBehindThe2DDeviceTheLayerStaysHidden() {
        #expect(K3DLayerView.opacity(for: K3DPose(hidden: true)) == 0.001)
    }

    @Test func theShadowAloneShows() {
        #expect(K3DLayerView.opacity(for: K3DPose(shadow: true, hidden: true)) == 1)
    }

    @Test func theBodyShows() {
        #expect(K3DLayerView.opacity(for: K3DPose()) == 1)
        #expect(K3DLayerView.opacity(for: K3DPose(angle: 45, shadow: true)) == 1)
    }
}
