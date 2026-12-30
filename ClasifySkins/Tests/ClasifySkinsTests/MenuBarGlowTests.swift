import AppKit
import Testing

@testable import ClasifySkins

/// CLA-163, card CE.1: the menu bar hint's glow in the icon, on a light and a dark menu bar.
@Suite @MainActor struct MenuBarGlowTests {
    /// One 30 x 22 pt status item slot: the menu bar, the template icon in its ink, and the glow
    /// at its strongest, drawn as the menu bar draws them. The icon box is at (6, 2), y up.
    func slot(dark: Bool) -> CGImage? {
        let scale = 2.0, size = CGSize(width: 30, height: 22)
        guard let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(dark ? CGColor(srgbRed: 0.16, green: 0.16, blue: 0.18, alpha: 1) : CGColor(srgbRed: 0.96, green: 0.96, blue: 0.97, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        let icon = CGRect(x: 6, y: 2, width: 18, height: 18)
        context.saveGState()
        context.translateBy(x: icon.minX, y: icon.minY)
        context.addPath(MenuBarGlow.iconPath)
        context.setFillColor(dark ? .white : .black)
        context.fillPath(using: .evenOdd)
        context.restoreGState()
        let view = MenuBarGlow(frame: NSRect(origin: .zero, size: size), icon: icon, breath: 1)
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        view.viewDidChangeEffectiveAppearance()
        view.show(animated: false)
        view.layer?.render(in: context)
        return context.makeImage()
    }

    /// An sRGB color as a plain layer of it comes out of `render(in:)`.
    static func rendered(_ rgb: (Double, Double, Double)) -> NSColor? {
        guard let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        layer.backgroundColor = CGColor(srgbRed: rgb.0 / 255, green: rgb.1 / 255, blue: rgb.2 / 255, alpha: 1)
        layer.render(in: context)
        guard let image = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: image).colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB)
    }

}
