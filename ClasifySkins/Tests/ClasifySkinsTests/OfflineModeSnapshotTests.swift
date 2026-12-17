import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-365 (Jason "ok approved, build this" 01:57 JST 12-18, spec offline-mode-build-spec.md;
/// empty Cover Flow and Playlists: Jason 👍 01:59 JST): the iPhone's Offline Mode look. The
/// airplane mark in the title bar while offline, the Settings row, the two toasts, and the
/// empty Cover Flow ("No Albums", full screen) and Playlists ("No Playlists", split) offline.
/// Pictures for Designer 2's MATCH: `phone-<phone>-cla365-<case>-<glass>-s<scale>.png`.
extension PocketSnapshotTests {
    /// The phone's library, offline by the setting, with only Aja's song downloaded.
    func offlinePhone(_ stack: [Screen], playing: Bool = true) -> AppState {
        var s = phoneLibrary()
        s.stack = stack.map { Frame(screen: $0) }
        s.offlineSetting = true
        if !playing { s.current = nil; s.isPlaying = false }
        return s
    }

    /// Offline with no downloaded music: the setting on and a downloaded read that found
    /// nothing (with an unknown set the lists show everything, Favorite Songs too).
    func offlineEmpty(_ stack: [Screen]) -> AppState {
        var s = emptyPhone(stack)
        s.offlineSetting = true
        _ = reduce(&s, .downloadedRead(DownloadedSet(songs: [])), Dependencies(now: { 100 }, random: { _ in 0 }))
        return s
    }

    @Test func offlineEmptyCoverFlowAndPlaylistsShowTheirMarks() throws {
        let flow = offlineEmpty([.main, .coverFlow])
        #expect(Labels.message(for: flow.top, in: flow)?.mark == .init(kind: .note, line: "No Albums"))
        let lists = offlineEmpty([.main, .playlists])
        #expect(lists.rows(for: lists.top).isEmpty, "no Favorite Songs row")
        #expect(Labels.message(for: lists.top, in: lists)?.mark == .init(kind: .note, line: "No Playlists"))
        // Online: Cover Flow keeps the built message and Playlists shows as built.
        let online = emptyPhone([.main, .playlists])
        #expect(Labels.message(for: online.top, in: online) == nil)
        let onlineFlow = emptyPhone([.main, .coverFlow])
        #expect(Labels.message(for: onlineFlow.top, in: onlineFlow)?.mark == nil)
        // The Mac never: it has no Offline Mode.
        var mac = emptyPhone([.main, .playlists], platform: .mac)
        mac.offlineSetting = true
        #expect(Labels.message(for: mac.top, in: mac) == nil)
    }

    /// The mark's box as the mock fits it: the glyph's tight box (x 0 to 8.88) plus 0.5 unit each
    /// side, 1.25 pt a unit wide, 11 pt high; the glyph's ink inside it at the play mark's scale.
    @Test func theAirplaneMarkHasTheMocksBox() throws {
        #expect(OfflineMark.size == CGSize(width: 12.35, height: 11))
        let ink = OfflineMark.shape.boundingRect
        #expect(abs(ink.minX) < 0.001 && abs(ink.maxX - 8.88) < 0.01 && abs(ink.minY - 0.45) < 0.1 && abs(ink.maxY - 8.55) < 0.1)
        let scale = 4.0
        let renderer = ImageRenderer(content: OfflineMark().background(Color.white))
        renderer.scale = scale
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla365-mark-alone-s4.png"))
        }
        #expect(bitmap.pixelsWide == Int((12.35 * scale).rounded(.up)) && bitmap.pixelsHigh == Int(11 * scale))
        var blue = 0
        var columns = [Int](repeating: 0, count: bitmap.pixelsWide)
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .white
                if c.blueComponent > 0.6 && c.redComponent < 0.4 { blue += 1; columns[x] += 1 }
            }
        }
        // Ink = columns with 2 or more blue pixels: the run on CI showed one lone pixel in the
        // last, part-covered column (12.35 pt x 4 = 49.4 px) and none in the 2 before it.
        let inkColumns = columns.indices.filter { columns[$0] >= 2 }
        let left = inkColumns.first ?? Int.max, right = inkColumns.last ?? 0
        print("CLA-365 mark alone: \(bitmap.pixelsWide)x\(bitmap.pixelsHigh) px, blue per column \(columns)")
        #expect(blue > 100, "the mark draws its blue fill")
        // The ink from 0.75 pt (0.5 unit x 11/9 + the centring) to 0.75 + 8.88 x 11/9 pt.
        #expect(abs(Double(left) / scale - 0.75) <= 0.5 && abs(Double(right + 1) / scale - (0.75 + 8.88 * 11 / 9)) <= 0.5,
                "ink \(left)-\(right) px")
    }

    /// The airplane shows only while offline, and only on the phone.
    @Test func theAirplaneShowsOnlyOffline() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        func blueInTitleBar(_ s: AppState) throws -> Int {
            let shot = try renderDark(s, phone, "cla365-probe", artwork: .none, scale: 2)
            var n = 0
            // The whole title bar, at the screen's place on the phone (2 px a point). Both states
            // draw the same play mark and battery, so the difference is the airplane.
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            let top = Int((look.screen.minY * 2).rounded(.down))
            let bottom = Int(((look.screen.minY + 19 * look.scale) * 2).rounded(.up))
            let left = Int((look.screen.minX * 2).rounded(.down)), right = Int((look.screen.maxX * 2).rounded(.up))
            for y in top..<bottom {
                for x in left..<right {
                    let c = shot.bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .white
                    if c.blueComponent > 0.6 && c.redComponent < 0.4 && c.greenComponent < 0.75 { n += 1 }
                }
            }
            return n
        }
        var online = offlinePhone([.main, .settings])
        online.offlineSetting = false
        let off = try blueInTitleBar(online)
        let on = try blueInTitleBar(offlinePhone([.main, .settings]))
        #expect(on > off + 50, "airplane pixels: offline \(on), online \(off)")
    }

    /// Designer 2's MATCH (spec "Proof"): Pro Max and SE, White and Blue, 3x, 2x and 1x.
    @Test func offlineModePicturesForTheDesignCheck() throws {
        let toastOff = "You’re offline right now", toastBack = "You’re back online"
        var cases: [(String, AppState)] = []
        var rowOff = offlinePhone([.main, .settings])
        rowOff.offlineSetting = false
        rowOff.top.sel = rowOff.rows(for: rowOff.top).firstIndex(of: .offlineMode) ?? 0
        var rowOn = offlinePhone([.main, .settings])
        rowOn.top.sel = rowOn.rows(for: rowOn.top).firstIndex(of: .offlineMode) ?? 0
        cases += [("row-off", rowOff), ("row-on", rowOn)]
        cases.append(("mark-with-play", offlinePhone([.main])))
        cases.append(("mark-no-play", offlinePhone([.main], playing: false)))
        // The toasts come from the network rule (3 s both ways), so the mark shows with the
        // "offline" toast and is gone with the "back" one, as on the phone.
        var gone = offlinePhone([.main])
        gone.offlineSetting = false
        for (action, now) in [(Action.networkPath(satisfied: true), 10.0), (.tick, 13), (.networkPath(satisfied: false), 20), (.tick, 23)] {
            _ = reduce(&gone, action, Dependencies(now: { now }, random: { _ in 0 }))
        }
        // On CI the screen was no longer the main menu after these ticks (other tick rules with no
        // touch for 20+ s). The pictures keep the main menu.
        gone.stack = [Frame(screen: .main)]
        #expect(gone.isOffline && gone.toast == toastOff)
        cases.append(("toast-offline", gone))
        var back = gone
        back.toast = ""  // the offline toast has gone by then (as in the core test)
        for (action, now) in [(Action.networkPath(satisfied: true), 30.0), (.tick, 33)] {
            _ = reduce(&back, action, Dependencies(now: { now }, random: { _ in 0 }))
        }
        #expect(!back.isOffline, "back online after 3 s")
        #expect(back.toast == toastBack, "toast \(back.toast)")
        back.stack = [Frame(screen: .main)]
        cases.append(("toast-back", back))
        cases.append(("coverflow-empty", offlineEmpty([.main, .coverFlow])))
        cases.append(("playlists-empty", offlineEmpty([.main, .playlists])))
        for phone in Self.phones where phone.name != "16" {
            for (name, state) in cases {
                for glass in [ScreenGlass.white, .blue] {
                    var s = state
                    s.screenGlass = glass
                    for scale in [3, 2, 1] {
                        _ = try renderDark(s, phone, "cla365-\(name)-\(glass.rawValue.lowercased())-s\(scale)", artwork: .none, scale: scale)
                    }
                }
            }
        }
    }

    /// Designer 2 follow-up (DO NOT MERGE): the title bar with the battery beside the airplane
    /// and the play mark, Pro Max 3x, White and Blue.
    @Test func offlineMarkBesideTheBatteryPicture() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        for glass in [ScreenGlass.white, .blue] {
            var s = offlinePhone([.main])
            s.battery = Battery(level: 0.8, charging: false, onPower: false)
            s.screenGlass = glass
            _ = try renderDark(s, phone, "cla365-battery-\(glass.rawValue.lowercased())-s3", artwork: .none, scale: 3)
        }
    }
}
