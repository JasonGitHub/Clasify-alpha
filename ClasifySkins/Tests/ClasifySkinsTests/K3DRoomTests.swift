import AppKit
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-119 (build 258: the top of the turned device cut off): with `K3DRoom.extra` round the
/// app's margins, the body's frame rect is never clamped at the window's edge, at any pose the
/// app can show: every turn (tilt ±35°, lift up to 70) and the take-apart (any angle, tilt ±35°).
@MainActor struct K3DRoomTests {
    /// The app's `DeviceWindow.margin` (Clasify/ClasifyApp.swift).
    static let margin = EdgeInsets(top: 5, leading: 60, bottom: 90, trailing: 60)

    func unclamped(_ pose: K3DPose, apart: Bool) -> Bool {
        let room = K3DRoom.extra, m = Self.margin, device = PocketSkin.size
        let left = m.leading + room.leading, top = m.top + room.top
        let size = CGSize(
            width: left + device.width + m.trailing + room.trailing, height: top + device.height + m.bottom + room.bottom)
        let center = CGPoint(x: left + device.width / 2, y: top + device.height / 2)
        guard let r = K3DRenderer.bodyRect(box(apart), pose: pose, size: size, center: center, pixelScale: 1) else { return false }
        return r.x > 0 && r.y > 0 && r.x + r.w < Int(size.width) && r.y + r.h < Int(size.height)
    }

    let closed = K3DRenderer.box(K3DMesh(), apart: false)
    let apartBox = K3DRenderer.box(K3DMesh(), apart: true)
    func box(_ apart: Bool) -> (min: SIMD3<Float>, max: SIMD3<Float>) { apart ? apartBox : closed }



    /// CLA-124 (Jason 15:19 JST 11-17: the device moves right at each open): the window gets no
    /// room before it is on screen, so every arrival (change 288 at the first launch and as
    /// arrive.cold "full", change 303 as "short") must fit in the app's margins alone, at every
    /// frame. The body: its box's corners, projected, plus 2 pt (`bodyRect`), conservative. The
    /// shadow: `K3DShadow`'s copy (the body's outline 20 pt lower, scaled with the body about the
    /// device's centre, its shadow 20 pt down) and its blur, 20 pt. The geometry is the same for
    /// Silver and Black (only the shadow's color differs), so one pass covers both.

    /// CLA-119 (build 269): the top room is only the space up to the screen's visible top, so
    /// macOS never moves the grown window. The sides and the bottom keep their room.

    /// CLA-122: finds the device's frame in its window.
    @MainActor final class ProbeBox {
        var view: NSView?
    }

    struct Probe: NSViewRepresentable {
        let box: ProbeBox
        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            box.view = view
            return view
        }
        func updateNSView(_ view: NSView, context: Context) {}
    }

    /// The app's tree: `DeviceRoot` (the anchor round the content and the margin) and the skin's
    /// `.padding(room)` round the device. `split` nil leaves the anchor out, as before CLA-122.
    struct Tree: View {
        let room: EdgeInsets
        let split: K3DRoomAnchor.Fraction?
        let box: ProbeBox

        var body: some View {
            let content = Color.gray.frame(width: PocketSkin.size.width, height: PocketSkin.size.height)
                .background(Probe(box: box))
                .padding(room)
                .padding(K3DRoomTests.margin)
            if let split {
                K3DRoomAnchor(fraction: split) { content }
            } else {
                content
            }
        }
    }

    /// The window's frame (AppKit, y up) with each edge moved out by `room`.
    func grown(_ frame: CGRect, by room: EdgeInsets) -> CGRect {
        CGRect(
            x: frame.minX - room.leading, y: frame.minY - room.bottom,
            width: frame.width + room.leading + room.trailing, height: frame.height + room.top + room.bottom)
    }

    /// Lays the tree out in a window with frame `window` (a hosting view that does not size the
    /// window), and returns the device's top left on the screen (AppKit: y up) and the tree's
    /// fitting size.
    func layOut(window frame: CGRect, room: EdgeInsets, split: K3DRoomAnchor.Fraction?) -> (top: CGPoint, fitting: CGSize) {
        _ = NSApplication.shared
        let box = ProbeBox()
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: frame.size), styleMask: .borderless, backing: .buffered, defer: true)
        let host = NSHostingView(rootView: Tree(room: room, split: split, box: box))
        host.sizingOptions = []
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: frame.size)
        host.layoutSubtreeIfNeeded()
        guard let view = box.view else { return (CGPoint(x: -1, y: -1), .zero) }
        let rect = view.convert(view.bounds, to: nil)
        // The size the window gets from the content (`.contentSize`), from a hosting view that
        // sizes itself as the app's does.
        let fitting = NSHostingView(rootView: Tree(room: room, split: split, box: ProbeBox())).fittingSize
        return (CGPoint(x: frame.minX + rect.minX, y: frame.minY + rect.maxY), fitting)
    }

    var small: CGRect {
        let m = Self.margin, device = PocketSkin.size
        return CGRect(x: 300, y: 200, width: device.width + m.leading + m.trailing, height: device.height + m.top + m.bottom)
    }

    /// CLA-122 (build 279: the device 45 pt too high for one frame as an About drag started):
    /// through the real SwiftUI tree in a hosting view, the device stays at the same point on
    /// the screen whichever of the window and the content has its new size, as the room comes
    /// and as it goes, with the full room, a top cut under the menu bar and no top room. The
    /// fitting size, which `.windowResizability(.contentSize)` uses, is the content's.

    /// The same tree with no anchor: the hosting view centres the old content in the new window,
    /// and the device moves 45 pt up, as Jason's clip showed. This is the defect CLA-122 fixes.

    /// The Classic cut at the window's top (#578's frame test, 7 pt near 90°): with 8 pt of room
    /// above the device (`DeviceWindow.margin` 5 + 3 pt under the menu bar), a spin shrinks just
    /// enough, eased with the angle; with the full room it keeps its size.
}
