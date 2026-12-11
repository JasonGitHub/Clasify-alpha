import ClasifyCore
import ClasifySkins
import SwiftUI

/// CLA-202 (E5): the iPhone body fills the phone: all black, with the screen and the flat wheel
/// at `PhoneLook`'s places, worked out from the phone's size and safe area.
struct PhoneDevice: View {
    let store: Store
    let artwork: Artwork

    var body: some View {
        PocketSkin(phoneState: store.state) { store.send($0) }
            .environment(\.artwork, artwork)
            .background(Color.black.ignoresSafeArea())
    }
}
