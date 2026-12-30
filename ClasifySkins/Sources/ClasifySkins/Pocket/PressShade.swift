import Foundation

/// CLA-444 (Jason 15:29 JST 12-30; spec design-review/iphone-cx/press-shade/spec.md): the shade under
/// a press or a turn of the iPhone's wheel, one rule for every wheel color: the wheel's own color, the
/// same step darker in OKLab, in its own hue. It is drawn as a multiply over the wheel and its marks.
enum PressShade {
    /// What the shade multiplies the wheel by under the finger, red, green and blue, 0 to 1.
    /// `wheel` is the wheel's top color.
    static func factor(_ wheel: UInt32, turn: Bool = false) -> [Double] {
        let base = [16, 8, 0].map { Double((wheel >> $0) & 0xff) / 255 }
        let (light, a, b) = lab(base)
        guard light > 0 else { return [1, 1, 1] }  // pure black has nothing to darken
        // A very dark wheel takes a smaller step, so it does not turn pure black.
        let new = light - min(0.10, light / 4) * (turn ? 1.1 : 1), chroma = pow(new / light, 0.85)
        return zip(rgb(new, a * chroma, b * chroma), base).map { $1 > 0 ? min(1, $0 / $1) : 1 }
    }

    /// sRGB (0 to 1) to OKLab.
    private static func lab(_ color: [Double]) -> (Double, Double, Double) {
        let c = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        let l = cbrt(0.4122214708 * c[0] + 0.5363325363 * c[1] + 0.0514459929 * c[2])
        let m = cbrt(0.2119034982 * c[0] + 0.6806995451 * c[1] + 0.1073969566 * c[2])
        let s = cbrt(0.0883024619 * c[0] + 0.2817188376 * c[1] + 0.6299787005 * c[2])
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    /// OKLab to sRGB, each channel held in 0 to 1.
    private static func rgb(_ light: Double, _ a: Double, _ b: Double) -> [Double] {
        let l = pow(light + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(light - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(light - 0.0894841775 * a - 1.2914855480 * b, 3)
        let linear: [Double] = [
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
        ]
        return linear.map {
            let x = min(1, max(0, $0))
            return x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
        }
    }
}
