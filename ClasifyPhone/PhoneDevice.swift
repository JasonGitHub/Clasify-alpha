import ClasifyCore
import ClasifySkins
import SwiftUI

/// CLA-202 (E5): the iPhone body fills the phone: all black, with the screen and the flat wheel
/// at `PhoneLook`'s places, worked out from the phone's size and safe area.
struct PhoneDevice: View {
    let store: Store
    let artwork: Artwork
    /// The skin's inputs, by way of the model (the center button's haptic tap).
    let send: (Action) -> Void

    var body: some View {
        PocketSkin(phoneState: store.state) { send($0) }
            .environment(\.artwork, artwork)
            .background(Color.black.ignoresSafeArea())
            .background(PhoneTouchProbe())  // CLA-239: log only
    }
}
