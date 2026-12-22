import Testing
@testable import ClasifyCore

/// Trial only (not for merge): the stack each inner page test body uses, on a 1 MB thread.
@Suite struct InnerStackProbe {
    @Test func eachInnerPageTestsStack() {
        let t = InnerAlbumPageTests()
        let bodies: [(String, () -> Void)] = [
            ("aTapOnTheCoverOrBesideItClosesTheAlbumAndATapOnTheMiddleOpensItAgain", { t.aTapOnTheCoverOrBesideItClosesTheAlbumAndATapOnTheMiddleOpensItAgain() }),
            ("thePageFollowsTheFingerAndALiftClosesOrGoesBackOpen", { t.thePageFollowsTheFingerAndALiftClosesOrGoesBackOpen() }),
            ("aSongTapPlaysWithNoNowPlayingAndThePageStaysOpen", { t.aSongTapPlaysWithNoNowPlayingAndThePageStaysOpen() }),
            ("aPickOnTheInnerEndsAFrontCoverFlowStartThatWaitsForItsRead", { t.aPickOnTheInnerEndsAFrontCoverFlowStartThatWaitsForItsRead() }),
            ("aClosedAlbumTakesNoSongTap", { t.aClosedAlbumTakesNoSongTap() }),
            ("nothingPlayedTheBarShowsTheMiddleAlbumsFirstSongAndPlayStartsIt", { t.nothingPlayedTheBarShowsTheMiddleAlbumsFirstSongAndPlayStartsIt() }),
            ("afterARestartTheBarShowsTheLastSongPausedAndNotWhileLoadingOrEmpty", { t.afterARestartTheBarShowsTheLastSongPausedAndNotWhileLoadingOrEmpty() }),
            ("aTapOnTheBarsSongGoesToItsAlbumAndOpensItInTheMiddle", { t.aTapOnTheBarsSongGoesToItsAlbumAndOpensItInTheMiddle() }),
            ("aFoldAfterAPickShowsNowPlayingOverTheOuterScreenAndMenuGoesBack", { t.aFoldAfterAPickShowsNowPlayingOverTheOuterScreenAndMenuGoesBack() }),
            ("aFoldAfterAPickOverAListThatStillLoadsDropsThatList", { t.aFoldAfterAPickOverAListThatStillLoadsDropsThatList() }),
            ("aFoldWithNoPickKeepsTheOuterScreen", { t.aFoldWithNoPickKeepsTheOuterScreen() }),
            ("aFoldDuringAPageSwipeStopsAtTheNearerEnd", { t.aFoldDuringAPageSwipeStopsAtTheNearerEnd() }),
            ("theWheelsKeysDoNothingWhileTheInnerShowsAndTheLockCardsKeysAct", { t.theWheelsKeysDoNothingWhileTheInnerShowsAndTheLockCardsKeysAct() }),
            ("aResetOrALogOutClearsTheInnerScreen", { t.aResetOrALogOutClearsTheInnerScreen() }),
            ("theInnerStripFollowsTheCoverFlowSettingAsTheFrontDoes", { t.theInnerStripFollowsTheCoverFlowSettingAsTheFrontDoes() }),
        ]
        for (name, body) in bodies {
            let used = ReducerStackTests.highWater(body)
            print("PROBE \(used / 1024) KB \(name)")
        }
        let script = ReducerStackTests.highWater { ReducerStackTests.script() }
        print("PROBE \(script / 1024) KB reducerScript")
    }
}
