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
    /// A launch build's "Get New Version" opens the launch page when its feed named no good DMG.
    static let launchPage = URL(string: "https://getmypod.app/")!

    /// Jason 12-06: a launch build has `MyPodLaunch` = true in Info.plist (see `read`).
    static var launchBuild: Bool { Bundle.main.object(forInfoDictionaryKey: "MyPodLaunch") as? Bool ?? false }

    static func read() -> BetaBuild? {
        #if E2E
        if launchBuild { return E2EConfig.beta }  // the e2e test build only: a launch build with no signature
        #endif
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
        return BetaBuild(signed: signed.timeIntervalSinceReferenceDate, number: number, launch: launchBuild)
    }
}

/// CLA-171: the newest DMG's URL from the feed, for "Get New Beta" (a launch build: "Get New
/// Version"). In memory only.
final class BetaDownloadLink: Sendable {
    private let value = Mutex<URL?>(nil)
    /// Opened when the feed named no good DMG: the beta page, or the launch page.
    let page: URL

    init(page: URL = BetaSignature.downloadPage) { self.page = page }

    var url: URL? { value.withLock { $0 } }
    func set(_ url: URL?) { value.withLock { $0 = url } }

    /// The newest DMG when the feed named a good one, else the page as before.
    var target: URL { url ?? page }
}

/// Card BV (CLA-125, change 314): reads the newest beta's build number from one small file on
/// dl.getmypod.app (Cloudflare R2, written by app-dmg.yml), `{"build": 290, ..., "url": ...}`,
/// once a launch. Offline, no answer in 5 s, an error status or a bad file give nil, with no
/// error shown. The session is ephemeral: no cache and no cookies on disk. CLA-171: it also
/// keeps the DMG's `url` in `link`, only when `BetaDownload.url` allows it.
/// A launch build reads its own feed, `launch/latest.json`, in the same shape (written by
/// app-dmg.yml with publish = true), so a beta never offers a launch build and a launch build never a beta.
struct BetaFeedLive: BetaFeed {
    static let beta = URL(string: "https://dl.getmypod.app/beta/latest.json")!
    static let launch = URL(string: "https://dl.getmypod.app/launch/latest.json")!
    let link: BetaDownloadLink
    var latest = Self.beta

    private struct Latest: Decodable { let build: Int; let url: String? }

    func latestBuild() async -> Int? {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: latest),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let latest = try? JSONDecoder().decode(Latest.self, from: data), latest.build > 0
        else { return nil }
        link.set(BetaDownload.url(latest.url))
        return latest.build
    }
}
