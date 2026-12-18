import ClasifyCore
import SwiftUI

/// PROBE ONLY (branch claude/hello-zoom-probe, never for main). The iPhone app shows this instead
/// of the player, so the simulator job's screenshots (3 s and 10 s after the launch, 3x) show:
/// before 6 s, the phone at the opening's 1.55 s (line drawn, screen still dark: Jason's
/// IMG_4994); from 6 s, Hello at the camera's closest zoom (0.85 s) inside the LCD scale, and
/// five straight strokes like the word's core (11 units, blur 0.35) at that zoom: built (blur at
/// base size, then scaleEffect), no blur, way a (zoom in the path, width and blur), way b (a
/// Canvas with the camera transform), and the reference (everything at its final size).
public struct HelloProbe: View {
    let start = Date()
    public init() {}

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            if context.date.timeIntervalSince(start) < 600 { opening } else { grid }
        }
        .background(Color.black)
        .ignoresSafeArea()
    }

    private var opening: some View {
        PhoneBody(screenHeight: PocketMeasures.phone.screenHeight) {
            FirstHelloView(helloAt: 0, opens: true)
        } wheel: { _, _ in
            Circle().fill(Color(hex: 0x1e1e1e))
        }
        .environment(\.pocketMeasures, .phone)
        .environment(\.firstRunOpening, FirstRunOpening(from: 0))
        .environment(\.animationTime, 1.55)
    }

    static let unit = Hello.unit
    static let lcd: CGFloat = 1.304
    static let camera: CGFloat = FirstHello.zoom * 2.35
    static let ink = Color(red: 27 / 255, green: 31 / 255, blue: 36 / 255)
    static let width = 11 * unit, blur = 0.35 * unit

    static func line(_ k: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 10 * k, y: 8 * k))
            p.addLine(to: CGPoint(x: 90 * k, y: 8 * k))
        }
    }

    private var grid: some View {
        let h = PocketMeasures.phone.screenHeight, k = Self.camera
        return VStack(alignment: .leading, spacing: 4) {
            FirstHelloView(helloAt: 0)
                .environment(\.pocketMeasures, .phone)
                .environment(\.animationTime, 0.85)
                .frame(width: Pocket.screenWidth, height: h)
                .scaleEffect(Self.lcd, anchor: .topLeading)
                .frame(width: Pocket.screenWidth * Self.lcd, height: h * Self.lcd, alignment: .topLeading)
                .clipped()
            Group {
                // built
                Self.line(1).stroke(Self.ink, style: StrokeStyle(lineWidth: Self.width, lineCap: .round)).blur(radius: Self.blur)
                    .frame(width: 100, height: 16, alignment: .topLeading)
                    .scaleEffect(k, anchor: .topLeading).scaleEffect(Self.lcd, anchor: .topLeading)
                // no blur
                Self.line(1).stroke(Self.ink, style: StrokeStyle(lineWidth: Self.width, lineCap: .round))
                    .frame(width: 100, height: 16, alignment: .topLeading)
                    .scaleEffect(k, anchor: .topLeading).scaleEffect(Self.lcd, anchor: .topLeading)
                // way a
                Self.line(k).stroke(Self.ink, style: StrokeStyle(lineWidth: Self.width * k, lineCap: .round)).blur(radius: Self.blur * k)
                    .frame(width: 100 * k, height: 16 * k, alignment: .topLeading)
                    .scaleEffect(Self.lcd, anchor: .topLeading)
                // way b
                Canvas { c, _ in
                    c.scaleBy(x: k, y: k)
                    c.addFilter(.blur(radius: Self.blur))
                    c.stroke(Self.line(1), with: .color(Self.ink), style: StrokeStyle(lineWidth: Self.width, lineCap: .round))
                }
                .frame(width: 100 * k, height: 16 * k)
                .scaleEffect(Self.lcd, anchor: .topLeading)
                // reference
                Self.line(k * Self.lcd).stroke(Self.ink, style: StrokeStyle(lineWidth: Self.width * k * Self.lcd, lineCap: .round))
                    .blur(radius: Self.blur * k * Self.lcd)
            }
            .frame(width: 100 * k * Self.lcd, height: 16 * k * Self.lcd, alignment: .topLeading)
            .background(Color.white)
        }
    }
}
