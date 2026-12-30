import ClasifyCore
import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-272: the traced marks parse to paths inside their view boxes, and the parser draws less,
/// with no crash, on short or bad data.
@Suite struct AudioBadgeMarkTests {

}

/// #806: the mark fades in as a late cover does; it goes at once, and Reduce Motion has no fade.
