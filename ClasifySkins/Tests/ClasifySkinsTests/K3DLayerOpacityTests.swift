import Testing

@testable import ClasifySkins

/// CLA-196 (frame test on #715: a copy of the device 31 pt up for one frame as the window shrank):
/// the Metal layer is visible only for a frame that shows the body or its shadow, so a late or
/// old frame at rest can never show.
struct K3DLayerOpacityTests {


}
