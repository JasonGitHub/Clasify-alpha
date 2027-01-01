import ClasifyCore
import SwiftUI

/// CLA-408: the iPhone body's shell, behind the screen and the wheel, filling the phone. Black
/// is today's body and White its twin (CLA-467), each one flat color. A metal one is a still picture at the phone's own pixels (`ShellLight`).
struct PhoneShell: View {
    let shell: BuildParts.Shell
    @Environment(\.displayScale) private var displayScale
    @Environment(\.shellImages) private var images

    var body: some View {
        shape.onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
            images.note(.init(size: size, scale: displayScale))
        }
    }

    @ViewBuilder private var shape: some View {
        if let metal = shell.metal {
            GeometryReader { geo in
                if let picture = images.picture(metal, size: geo.size, scale: displayScale) {
                    Image(decorative: picture, scale: displayScale)
                } else {
                    Color.black
                }
            }
        } else {
            shell == .white ? Color(hex: 0xf8f8f9) : .black
        }
    }
}

private struct ShellImagesKey: EnvironmentKey {
    static let defaultValue = ShellImages.shared
}

extension EnvironmentValues {
    /// CLA-408: the app's one store of shell pictures; a test gives its own.
    var shellImages: ShellImages {
        get { self[ShellImagesKey.self] }
        set { self[ShellImagesKey.self] = newValue }
    }
}

extension BuildParts.Shell {
    var metal: ShellMetal? {
        switch self {
        case .black, .white: nil
        case .graphite: .graphite
        case .silver: .silver
        }
    }
}
