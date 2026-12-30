import ClasifyCore
import Foundation
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// SPIKE (CLA-101): the K.3D.7 port. The textures load with their bytes as stored, the mesh
/// matches the mock's `k3d_src3.js`, and the shaders compile.
@Suite @MainActor struct K3DTests {
    func pixel(_ bytes: [UInt8], _ x: Int, _ y: Int) -> [UInt8] {
        let i = (y * K3DTextures.width + x) * 4
        return Array(bytes[i..<(i + 4)])
    }

    /// The front's alpha is a material id. One pixel of each id, with its exact color: a
    /// premultiplied or color-matched load would change them.


    /// A live screen changes only the LCD's color. Every alpha id stays.

    /// Every LCD pixel (id 251) is in `K3DTextures.lcd`, the only rect a live screen looks at.

    /// A turn to the back makes its screen picture first and starts its clock after: the
    /// snapshot's time does not come out of the turn (build 194 jumped at the turn's start).
    /// A turn to the front makes no picture.

    /// The shadow's shape follows the 3D body: straight on, it is the 2D body's own rounded
    /// rectangle (366 x 613 pt, 20 pt lower at the top for the shadow's copy). Edge-on it is as
    /// narrow as the body's depth; from the back as wide as the body, a little smaller.

    /// The back shows the app's version in place of the art's "1.0 · Build 161". Only the spec
    /// table's value changes.

    /// Counts, two vertices and some indices, checked against the mock's own code run in Node,
    /// with the Take apart parts and the hidden screen module left out: the closed device, which
    /// comes first in the mesh.

    /// The flip: 0.82 s to turn with a small overshoot, settled at 1.0 s, pushed back mid-turn.

    /// CLA-119: the flat 2D device and the 3D body hand over by angle, within 2° of the resting
    /// front, as the shader's `nearRest`. A turn that lands on the front swings past it first:
    /// the 2D device waits for the landing.

    /// CLA-119: the fade by angle is 1 at rest, smooth in degrees to 0 at 2°, and counts the tilt.

    /// Change 288 must not change the About flip: the same 1.0 s, angles and 0.1 s crossfade,
    /// at full size and opacity.

    /// Card BR, change 288 (gen.py `g1`): from -120° and 55% size, one ease-out turn to the front
    /// in 1.6 s, fading in over 0.8 s. Then the 2D device fades in over 0.35 s, with no rest.

    /// CLA-117, change 303 (cold.py `arr`): from -60° and 80% size, one ease-out turn to the
    /// front in 1.0 s, fading in over 0.25 s. The 2D device fades in over the turn's last 0.15 s.

    /// CLA-117: input during the short arrival runs the rest 4 times faster: it lands in 0.25 s
    /// at most, from where it was.

    /// CLA-117: which arrival a window plays, for each case.

    /// CLA-117 "full" and change 288: input waits until the turn lands.

    /// Card BR, changes 289 and 290 (gen.py `spin`), card BR.1 (CLA-188): a 0.15 s crossfade to
    /// 3D, a half turn with a quad in-out and no back (the old color's front to 90°, then the new
    /// color's front from −90° to 0°), and a 0.15 s crossfade back.

    /// As for a flip, the arrival and the spin start their clock after the screen picture is
    /// made, so a slow snapshot does not cut their start (Codex on #247).

    /// Change 288 (Jason, build 237: the 2D device flashed before the turn): before the
    /// arrival starts, the first frame shows nothing, at any clock.

    /// While it arrives, the 2D device stays hidden until the 3D body has drawn: no flash.

    /// Jason's recording on launch build 615: one empty frame at the arrival's end. Once the fade
    /// is over, the 3D body stops drawing (`ready` false) while the arrival still runs: the 2D
    /// device must show, for each arrival, until and after its task sets the flip at rest.

    /// The shaders compile and link, where the machine has a Metal device.
}
