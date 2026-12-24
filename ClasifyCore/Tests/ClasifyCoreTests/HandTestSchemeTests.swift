import Foundation
import Testing

/// Hand test mode (Jason's OK 01:49 JST 12-24): the shared scheme "myPod iPhone (fake music)"
/// runs the iPhone app in the Simulator with `-FakeMusic`. These checks read the project files:
/// the new scheme is shared and passes the argument, the normal scheme does not, and the fake
/// music code is compiled out of every device, TestFlight (Release) and store (Store) build.
@Suite struct HandTestSchemeTests {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let schemes = root.appendingPathComponent("Clasify.xcodeproj/xcshareddata/xcschemes")
    static let condition = "#if SIM_WALK || (DEBUG && targetEnvironment(simulator))"

    static func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    @Test func theHandSchemeIsSharedAndPassesFakeMusic() throws {
        let scheme = try Self.read(Self.schemes.appendingPathComponent("myPod iPhone (fake music).xcscheme"))
        #expect(scheme.contains(#"BlueprintName = "myPod iPhone""#))
        #expect(scheme.contains(#"<LaunchAction buildConfiguration = "Debug""#))
        #expect(scheme.contains(#"argument = "-FakeMusic" isEnabled = "YES""#))
        #expect(!scheme.contains("-SimWalk"))
    }

    @Test func theNormalSchemeHasNoFakeMusicAndArchivesRelease() throws {
        let scheme = try Self.read(Self.schemes.appendingPathComponent("myPod iPhone.xcscheme"))
        #expect(!scheme.contains("FakeMusic"))
        #expect(!scheme.contains("CommandLineArgument"))
        #expect(scheme.contains(#"<ArchiveAction buildConfiguration = "Release""#))
    }

    /// DEBUG comes only from the project's Debug configuration: Release (TestFlight) and Store
    /// build without it, and no target sets its own conditions.
    @Test func onlyTheDebugConfigurationSetsDebug() throws {
        let project = try Self.read(Self.root.appendingPathComponent("Clasify.xcodeproj/project.pbxproj"))
        let lines = project.split(separator: "\n").filter { $0.contains("SWIFT_ACTIVE_COMPILATION_CONDITIONS") }
        #expect(lines.count == 2)
        #expect(lines.filter { $0.contains("DEBUG") }.count == 1)
        #expect(lines.contains { $0.contains(#""STORE $(inherited)""#) })
    }

    /// The fake music files and every place that uses them sit behind the one condition.
    @Test func theFakeMusicCodeIsBehindTheCondition() throws {
        let phone = Self.root.appendingPathComponent("ClasifyPhone")
        for file in ["SimWalk.swift", "SimHand.swift"] {
            let text = try Self.read(phone.appendingPathComponent(file))
            let firstIf = text.split(separator: "\n").first { $0.hasPrefix("#if") }
            #expect(firstIf.map(String.init) == Self.condition, "\(file)")
        }
        let model = try Self.read(phone.appendingPathComponent("PhoneModel.swift"))
        #expect(!model.contains("#if SIM_WALK\n"))
        #expect(model.components(separatedBy: Self.condition).count - 1 == 7)
    }

    /// Real covers in hand mode (Jason 02:26-02:29 JST 12-24): the table holds text only. Every
    /// cover address is https on Apple's image server with no size part (the library adds 300
    /// and 1200), one album has no cover, and the short test song is there. covers.py takes only
    /// albums and tracks that Apple marks "notExplicit" (public repo, shown screens; CTO 12-24).
    @Test func theHandAlbumsHoldOnlyAppleCoverAddresses() throws {
        let text = try Self.read(Self.root.appendingPathComponent("ClasifyPhone/SimHand.swift"))
        let addresses = text.split(separator: "\"").filter { $0.hasPrefix("https://") }
        #expect(addresses.count >= 20)
        for address in addresses {
            let host = URL(string: String(address))?.host ?? ""
            #expect(host.hasSuffix(".mzstatic.com"), "\(address)")
            #expect(!address.hasSuffix("bb.jpg"), "\(address)")
        }
        #expect(text.contains(#"("Pell", "Odo", nil, ["#))
        #expect(text.contains(#"("Her Majesty (2019 Mix)", 25)"#))
    }
}
