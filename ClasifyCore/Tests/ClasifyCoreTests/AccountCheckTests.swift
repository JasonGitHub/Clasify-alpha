import Testing
@testable import ClasifyCore

/// CLA-269: two reads that share no key, or a library with keys that reads empty twice, mean a
/// new account. Nothing else does.
@Suite struct AccountCheckTests {
    let old: Set<String> = ["p:1", "p:2", "s:1", "s:2", "s:3"]

    @Test func readsWithNoSharedKeyAreANewAccount() {
        #expect(AccountCheck(old: old, new: ["p:9", "s:9"]) == .changed)
        #expect(AccountCheck.changed.isNewAccount)
    }

    @Test func aNormalLibraryChangeIsTheSameAccount() {
        #expect(AccountCheck(old: old, new: old) == .same)
        #expect(AccountCheck(old: old, new: old.union(["s:4"])) == .same)  // a song added
        #expect(AccountCheck(old: old, new: ["p:1", "s:7", "s:8"]) == .same)  // most changed, one stays
        #expect(AccountCheck(old: old, new: ["s:3"]) == .same)  // much removed
        #expect(!AccountCheck.same.isNewAccount)
    }

    @Test func oneEmptyReadDoesNothingAndTwoAreANewAccount() {
        #expect(AccountCheck(old: old, new: []) == .emptyNow)
        #expect(!AccountCheck.emptyNow.isNewAccount)
        #expect(AccountCheck(old: old, new: [], emptyBefore: true) == .emptyTwice)
        #expect(AccountCheck.emptyTwice.isNewAccount)
        #expect(AccountCheck.emptyTwice.words == "library empty twice, treated as new account")
    }

    @Test func anEmptyLibraryWithNoBaseIsNeverANewAccount() {
        #expect(AccountCheck(old: nil, new: [], emptyBefore: true) == .emptyNow)
        #expect(AccountCheck(old: [], new: [], emptyBefore: true) == .emptyNow)
    }

    @Test func aFailedReadDoesNothing() {
        #expect(AccountCheck(old: old, new: nil) == .unread)
        #expect(AccountCheck(old: old, new: nil, emptyBefore: true) == .unread)
        #expect(!AccountCheck.unread.isNewAccount)
    }

    @Test func theFirstReadIsTheBase() {
        #expect(AccountCheck(old: nil, new: ["p:1"]) == .first)
        #expect(AccountCheck(old: [], new: ["p:1"]) == .first)
        #expect(!AccountCheck.first.isNewAccount)
    }
}
