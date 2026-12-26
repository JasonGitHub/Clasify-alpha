import SwiftUI

/// CLA-408: the iPhone body's shell, behind the screen and the wheel, filling the phone. Every
/// shell is today's black until the metal ones are drawn.
struct PhoneShell: View {
    let shell: BuildParts.Shell

    var body: some View { Color.black }
}
