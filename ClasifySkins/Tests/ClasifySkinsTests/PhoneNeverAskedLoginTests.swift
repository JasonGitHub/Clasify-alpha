import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1289 (proof only, no fix): myPod is set up, but this iPhone was never asked for Apple Music
/// access (a new phone). The launch's restore never asks and fails, so the outer display shows
/// the login screen. Its words are Spotify's (`Labels.setupWords(.login)`, `Labels.row(.logIn)`
/// have no service check), though a center press asks for Apple Music access. The picture
/// `phone-pro-max-never-asked-login.png` is the proof. The words wait for the designer and Jason.
extension PocketSnapshotTests {
    @Test func theNeverAskedPhoneShowsTheLoginScreen() throws {
        var s = phoneLibrary()
        s.setupDone = true; s.signedIn = false; s.restoring = false
        s.stack = [Frame(screen: .login)]  // as `.restored` ok false leaves it after setup
        let phone = try #require(Self.phones.last)  // Jason's Pro Max
        try renderPhone(s, phone, "never-asked-login", time: 6)
        let words = try #require(Labels.setupWords(for: s.top, in: s))
        let row = Labels.row(.logIn, on: .login, in: s).label
        // Today's words, as the picture shows them.
        #expect(words.headline == "Your music is on Spotify" && row == "Log in with Spotify")
        withKnownIssue("#1289: the phone's login screen names Spotify") {
            #expect(!words.headline.contains("Spotify") && !words.line.contains("browser") && !row.contains("Spotify"))
        }
    }
}
