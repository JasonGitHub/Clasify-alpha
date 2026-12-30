import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the pictures for Designer 2's check of the builds (plan section 6), real size at 3x,
/// with made-up songs and flat covers: `build-<phone>-<build>-<what>.png` in `SNAPSHOT_DIR`.
extension PocketSnapshotTests {
    static let metalBuilds = [BodyBuild.graphite, .silver]

    func saveBuildPicture(_ state: AppState, _ phone: Phone, _ build: BodyBuild, _ what: String, system: ColorScheme = .light,
                          pressed: ClickWheel.Zone? = nil, time: Double = 1) throws {
        let shot = try buildShot(with(build, state), phone, system: system, pressed: pressed, time: time, scale: 3)
        try checkAndSave(shot, phone, build, what)
    }

    func checkAndSave(_ shot: NSBitmapImageRep, _ phone: Phone, _ build: BodyBuild, _ what: String) throws {
        #expect(shot.pixelsWide == Int(phone.size.width) * 3 && shot.pixelsHigh == Int(phone.size.height) * 3)
        try saveBuild(shot, "\(phone.name)-\(Self.buildName(build))-\(what)")
    }



    /// The center hint's light on Hello, at the bottom and at the top of its breath.


}
