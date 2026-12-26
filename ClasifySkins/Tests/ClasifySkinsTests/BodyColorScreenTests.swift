import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the color screen's places, bars and marks (body-build-spec.md, "Color screen"), drawn
/// alone at 4x. Its pictures on each phone: `BodyMenuTests`.
@Suite @MainActor struct BodyColorScreenTests {
    static let blue = BodyColor(hue: 180, strength: 40, brightness: 40)

    /// The 0...255 bytes at a point under the title bar.
    struct Shot {
        let bitmap: NSBitmapImageRep

        func at(_ x: CGFloat, _ y: CGFloat) -> [Int] {
            let c = bitmap.colorAt(x: Int(x * 4), y: Int(y * 4))?.usingColorSpace(.sRGB) ?? .clear
            return [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
        }

        func isWhite(_ x: CGFloat, _ y: CGFloat) -> Bool { at(x, y).min() ?? 0 > 235 }
    }

    func draw(_ color: BodyColor, _ bar: BodyColorBar, measures: PocketMeasures = .phone, look: ScreenGlass = .dark) throws -> Shot {
        let palette = PocketPalette.set(look)
        let renderer = ImageRenderer(content: PocketBodyColor(color: color, bar: bar)
            .environment(\.pocketMeasures, measures).environment(\.pocketPalette, palette)
            .frame(width: 300, height: measures.screenHeight - 19).background(palette.glass.fill))
        renderer.scale = 4
        return Shot(bitmap: NSBitmapImageRep(cgImage: try #require(renderer.cgImage)))
    }

    @Test func theDuosFrontScreenHasItsOwnPlaces() {
        let tall = PocketBodyColor.tops(screenHeight: PocketMeasures.phone.screenHeight)
        let short = PocketBodyColor.tops(screenHeight: PocketMeasures.phone43.screenHeight)
        #expect(tall.circle == 22 && tall.bars == [88, 143, 198])
        #expect(short.circle == 12 && short.bars == [56, 103, 150])
    }

    /// The active bar has the diamond with its white line, the others the thin white mark, each at its value.
    @Test func eachBarShowsItsValue() throws {
        let share: [BodyColorBar: CGFloat] = [.color: 0.5, .strength: 0.4, .brightness: 0.4]
        for measures in [PocketMeasures.phone, .phone43] {
            let tops = PocketBodyColor.tops(screenHeight: measures.screenHeight)
            for active in BodyColorBar.allCases {
                let shot = try draw(Self.blue, active, measures: measures)
                for bar in BodyColorBar.allCases {
                    let x = 30 + 240 * (share[bar] ?? 0), y = tops.bars[bar.rawValue] + 24.6
                    #expect(shot.isWhite(x, y) == (bar != active), "\(active) \(bar): the mark")
                    #expect(shot.isWhite(x - 6.1, y) == (bar == active) && shot.isWhite(x + 6.1, y) == (bar == active), "\(active) \(bar): the diamond's line")
                }
            }
        }
    }

    @Test func theTracksStandWhereTheSpecSays() throws {
        // On White: the dark end of the Brightness bar is nearly the color of the Dark glass, as it should be.
        let shot = try draw(Self.blue, .strength, look: .white), glass = shot.at(10, 120)
        func far(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).map { abs($0 - $1) }.max() ?? 0 > 12 }
        for top in [CGFloat(88), 143, 198] {
            for x in [CGFloat(80), 220] {
                #expect(far(shot.at(x, top + 24), glass), "\(top): a track")
                #expect(!far(shot.at(x, top + 17), shot.at(10, top + 17)) && !far(shot.at(x, top + 32.4), shot.at(10, top + 32.4)), "\(top): above and under it")
            }
            #expect(!far(shot.at(29, top + 24), shot.at(10, top + 24)) && !far(shot.at(271, top + 24), shot.at(10, top + 24)), "\(top): beside it")
        }
        #expect(shot.at(150, 38) == shot.at(140, 38) && far(shot.at(150, 38), glass), "the circle")
    }

    @Test func theTracksShowWhatATurnGives() {
        let pale = BodyColor(hue: 90, strength: 4, brightness: 8)
        let hues = BodyColorBar.color.track(for: pale)
        #expect(hues.map(\.hue) == [0, 60, 120, 180, 240, 300, 0] && hues.allSatisfy { $0.strength == 45 && $0.brightness == 60 })
        #expect(BodyColorBar.strength.track(for: pale) == [0, 100].map { BodyColor(hue: 90, strength: $0, brightness: 35) })
        #expect(BodyColorBar.brightness.track(for: pale) == [0, 100].map { BodyColor(hue: 90, strength: 4, brightness: $0) })
    }

    @Test func voiceOverSaysTheActiveBar() {
        let color = BodyColor(hue: 228, strength: 31.6, brightness: 31)
        #expect(BodyColorBar.allCases.map { $0.spoken(color) } == ["Color 228 degrees", "Strength 32 percent", "Brightness 31 percent"])
    }
}
