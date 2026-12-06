import ClasifyCore
import Foundation
import Security
import Synchronization

/// Card BI v2 (CLA-96): a beta is a Developer ID build. The app reads its own signature: a
/// Team ID and a secure timestamp make it a beta that ends 30 days after that time. An ad-hoc
/// build has neither, so it is no beta and never ends. A missing or unreadable timestamp
/// counts as no beta.
enum BetaSignature {
    /// "Get New Beta" opens this page (cards BI v2 and BP): a page just for the beta.
    static let downloadPage = URL(string: "https://getmypod.app/beta")!

    static func read() -> BetaBuild? {
        var code: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess,
              let info = info as? [String: Any],
              let team = info[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty,
              let signed = info[kSecCodeInfoTimestamp as String] as? Date
        else { return nil }
        // Card BV: the build number (CFBundleVersion = the run number), to compare with the newest beta.
        let number = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap { Int($0) } ?? 0
        // Jason 12-06: a launch build has `MyPodLaunch` = true in Info.plist, put in by the signed
        // build before signing (as `PostHogKey`). Absent: a beta, as before.
        let launch = Bundle.main.object(forInfoDictionaryKey: "MyPodLaunch") as? Bool ?? false
        return BetaBuild(signed: signed.timeIntervalSinceReferenceDate, number: number, launch: launch)
    }
}

/// CLA-171: the newest DMG's URL from the beta feed, for "Get New Beta". In memory only.
final class BetaDownloadLink: Sendable {
    private let value = Mutex<URL?>(nil)

    var url: URL? { value.withLock { $0 } }
    func set(_ url: URL?) { value.withLock { $0 = url } }

    /// The newest DMG when the feed named a good one, else the beta page as before.
    var target: URL { url ?? BetaSignature.downloadPage }
}

/// Card BV (CLA-125, change 314): reads the newest beta's build number from one small file on
/// dl.getmypod.app (Cloudflare R2, written by app-dmg.yml), `{"build": 290, ..., "url": ...}`,
/// once a launch. Offline, no answer in 5 s, an error status or a bad file give nil, with no
/// error shown. The session is ephemeral: no cache and no cookies on disk. CLA-171: it also
/// keeps the DMG's `url` in `link`, only when `BetaDownload.url` allows it.
struct BetaFeedLive: BetaFeed {
    static let latest = URL(string: "https://dl.getmypod.app/beta/latest.json")!
    let link: BetaDownloadLink

    private struct Latest: Decodable { let build: Int; let url: String? }

    func latestBuild() async -> Int? {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: Self.latest),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let latest = try? JSONDecoder().decode(Latest.self, from: data), latest.build > 0
        else { return nil }
        link.set(BetaDownload.url(latest.url))
        return latest.build
    }
}
