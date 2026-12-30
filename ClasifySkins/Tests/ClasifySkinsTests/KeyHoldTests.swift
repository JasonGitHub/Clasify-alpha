import ClasifyCore
import Testing

@testable import ClasifySkins

/// One hold for every wheel key (Jason 08:12 JST 12-14). A key held `ClickWheel.keyHoldTime`
/// sends its `holdAction` once, while the finger is down; the lift after it sends nothing. MENU
/// always holds (CLA-278); the center only where `AppState.centerHoldAdds` (#809). The same
/// value runs the iPhone's touch and the Mac's mouse press.
@Suite struct KeyHoldTests {
    static let menuOnly = ClickWheel.holdKeys(center: false), both = ClickWheel.holdKeys(center: true)

    /// `due` at each time in turn (mutating calls stay out of `#expect`).
    func dues(_ h: inout KeyHold, _ times: [Double]) -> [ClickWheel.Zone?] { times.map { h.due(at: $0) } }





    /// The center holds only where the state says so; elsewhere it is a button only, as before.


    /// A hold clicks as the press it replaces (the lift after it sends nothing).
}
