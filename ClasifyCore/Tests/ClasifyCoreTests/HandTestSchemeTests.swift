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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theHandSchemeIsSharedAndPassesFakeMusic") }

        let scheme = try Self.read(Self.schemes.appendingPathComponent("myPod iPhone (fake music).xcscheme"))
        #expect(scheme.contains(#"BlueprintName = "myPod iPhone""#))
        #expect(scheme.contains(#"<LaunchAction buildConfiguration = "Debug""#))
        #expect(scheme.contains(#"argument = "-FakeMusic" isEnabled = "YES""#))
        #expect(!scheme.contains("-SimWalk"))
    }

    @Test func theNormalSchemeHasNoFakeMusicAndArchivesRelease() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNormalSchemeHasNoFakeMusicAndArchivesRelease") }

        let scheme = try Self.read(Self.schemes.appendingPathComponent("myPod iPhone.xcscheme"))
        #expect(!scheme.contains("FakeMusic"))
        #expect(!scheme.contains("CommandLineArgument"))
        #expect(scheme.contains(#"<ArchiveAction buildConfiguration = "Release""#))
    }

    /// DEBUG comes only from the project's Debug configuration: Release (TestFlight) and Store
    /// build without it, and no target sets its own conditions.
    @Test func onlyTheDebugConfigurationSetsDebug() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheDebugConfigurationSetsDebug") }

        let project = try Self.read(Self.root.appendingPathComponent("Clasify.xcodeproj/project.pbxproj"))
        let lines = project.split(separator: "\n").filter { $0.contains("SWIFT_ACTIVE_COMPILATION_CONDITIONS") }
        #expect(lines.count == 2)
        #expect(lines.filter { $0.contains("DEBUG") }.count == 1)
        #expect(lines.contains { $0.contains(#""STORE $(inherited)""#) })
    }

    /// The fake music files and every place that uses them sit behind the one condition.
    @Test func theFakeMusicCodeIsBehindTheCondition() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFakeMusicCodeIsBehindTheCondition") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theHandAlbumsHoldOnlyAppleCoverAddresses") }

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

    /// #1292: hand mode's downloaded songs are a fixed set (`DownloadedRead.stand`), never the
    /// Simulator's real library. The one place that sets it is inside the Debug-Simulator
    /// condition and only for hand mode: a Release, TestFlight or store build and the walk
    /// (`-SimWalk`) keep the real read.
    @Test func theHandDownloadedSetIsSetOnlyInHandMode() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theHandDownloadedSetIsSetOnlyInHandMode") }

        var setters: [(file: String, line: Int)] = []
        let skip = ["/.build/", "/Tests/", "/vendor/", "/.git/", "/node_modules/"]
        let files = FileManager.default.enumerator(at: Self.root, includingPropertiesForKeys: nil)
        while let url = files?.nextObject() as? URL {
            guard url.pathExtension == "swift", !skip.contains(where: { url.path.contains($0) }) else { continue }
            let lines = try Self.read(url).split(separator: "\n", omittingEmptySubsequences: false)
            for (n, line) in lines.enumerated() where line.contains(".stand =") { setters.append((url.lastPathComponent, n)) }
        }
        #expect(setters.map(\.file) == ["PhoneModel.swift"])
        let model = try Self.read(Self.root.appendingPathComponent("ClasifyPhone/PhoneModel.swift"))
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let at = setters.first?.line else { return }
        #expect(model[at].contains("if SimWalk.hand {"))
        let directive = model[..<at].last { $0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        #expect(directive?.trimmingCharacters(in: .whitespaces) == Self.condition)
        // The default is no stand-in: the real read.
        let read = try Self.read(Self.root.appendingPathComponent("ClasifyAppleMusic/Sources/ClasifyAppleMusic/DownloadedRead.swift"))
        #expect(read.contains("public var stand: (@MainActor () -> DownloadedSet)?\n"))
    }

    /// #1292: the stand-in set is memory only. The downloaded read and the hand library write
    /// nothing to disk (no file, no defaults), so hand mode adds nothing stored.
    @Test func theHandDownloadedSetWritesNothing() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theHandDownloadedSetWritesNothing") }

        for path in ["ClasifyAppleMusic/Sources/ClasifyAppleMusic/DownloadedRead.swift", "ClasifyPhone/SimHand.swift"] {
            let text = try Self.read(Self.root.appendingPathComponent(path))
            for word in ["FileManager", ".write(", "UserDefaults", "createFile", "cachesDirectory", "Data(contentsOf"] {
                #expect(!text.contains(word), "\(path): \(word)")
            }
        }
    }
}
