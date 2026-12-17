import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Jason 02:34-02:35 JST 12-18 ("Like Spotify"): the Mac's About row and its list's title are
/// "Third-Party Licenses"; the iPhone's About has no such row, and its legal text sits one row
/// higher. Real-size pictures (1x and 2x) to `SNAPSHOT_DIR` as `tpl-<name>-<scale>x.png`.
extension PocketSnapshotTests {
    /// `view` at `scale`, saved; read back at that scale.
    @discardableResult
    func renderTPL(_ view: some View, _ name: String, scale: Int) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("tpl-\(name)-\(scale)x.png"))
        }
        return bitmap
    }

    func macTPL(_ s: AppState) -> some View {
        PocketSkin(state: s, interactive: false).environment(\.animationTime, 10)
    }

    func phoneTPL(_ s: AppState, _ phone: Phone) -> some View {
        PocketSkin(state: s, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, 10)
            .frame(width: phone.size.width, height: phone.size.height)
    }

    /// The Mac: the row reads "Third-Party Licenses" and fits on one line beside its arrow;
    /// the list's title says the same. The website app and the store app.
    @Test func theMacRowAndTitleSayThirdPartyLicenses() throws {
        #expect(Labels.title(.licenses, in: sampleState()) == "Third-Party Licenses")
        #expect(Labels.title(.license(0), in: sampleState()) == "Third-Party Licenses")
        // The row's text fits in the row: the 300 pt screen less its 9 pt inset and the arrow's room.
        let width = ("Third-Party Licenses" as NSString).size(withAttributes: [.font: NSFont(name: "Helvetica-Bold", size: 13) ?? .boldSystemFont(ofSize: 13)]).width
        #expect(width < Pocket.screenWidth - 9 - 30, "row text \(width) pt")
        for (app, platform) in [("mac", Platform.mac), ("store", Platform.macStore)] {
            var s = sampleState(platform: platform)
            s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .about)]
            #expect(s.features.licenses && s.aboutLastStep == AppState.aboutSteps)
            for off in [AppState.aboutLicensesStep, AppState.aboutSteps] {
                s.stack[2].off = off
                for scale in [1, 2] { try renderTPL(macTPL(s), "\(app)-about-\(off)", scale: scale) }
            }
            s.stack.append(Frame(screen: .licenses))
            for scale in [1, 2] { try renderTPL(macTPL(s), "\(app)-list", scale: scale) }
            s.stack.append(Frame(screen: .license(0)))
            for scale in [1, 2] { try renderTPL(macTPL(s), "\(app)-text", scale: scale) }
        }
    }

    /// The iPhone: About has the Version and Report a Problem rows, then the legal text, one row
    /// higher than on the Mac; its last step is 2, and nothing there is selected.
    @Test func thePhoneAboutHasNoLicensesRow() throws {
        let phoneStops = PocketAbout.stops(licenses: false), wanted: [CGFloat] = [0, 22.9, 98.6]
        #expect(phoneStops.count == wanted.count && zip(phoneStops, wanted).allSatisfy { abs($0 - $1) < 0.001 })
        #expect(abs(PocketAbout.page(licenses: false) - 304.6) < 0.001)
        #expect(PocketAbout.stops(licenses: true) == PocketAbout.stops && PocketAbout.page(licenses: true) == PocketAbout.page)
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .about)]
        #expect(!s.features.licenses && s.aboutLastStep == 2)
        for phone in Self.phones where phone.name != "16" {
            for off in 0...s.aboutLastStep {
                s.stack[2].off = off
                for scale in [1, 2] {
                    let bitmap = try renderTPL(phoneTPL(s, phone), "phone-\(phone.name)-about-\(off)", scale: scale)
                    guard off == s.aboutLastStep, scale == 2 else { continue }
                    // The end: no row is selected (no blue band across the screen's middle).
                    let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
                    let x = Int(look.screen.midX) * 2
                    let blue = stride(from: Int(look.screen.minY) * 2 + 40, to: Int(look.screen.maxY) * 2 - 4, by: 2).filter { y in
                        guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                        return c.blueComponent > 0.7 && c.redComponent < 0.4
                    }
                    #expect(blue.isEmpty, "\(phone.name): a selected row at the end of About")
                }
            }
        }
    }
}
