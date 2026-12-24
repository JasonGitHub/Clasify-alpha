import Foundation
import Synchronization
import Testing

@testable import ClasifyCore

/// CLA-238: Apple Music's set of `playbackTime` runs off the main actor, one at a time.
@MainActor @Suite struct SeekOwnerTests {
    /// A fake set: it records each target, off the main actor, and can hold until let go.
    final class FakeSet: Sendable {
        let sets = Mutex<[Double]>([])
        let held = Mutex(false)
        let offMain = Mutex<[Bool]>([])
        func run(_ seconds: Double) {
            offMain.withLock { $0.append(!Thread.isMainThread) }
            while held.withLock({ $0 }) { usleep(1000) }
            sets.withLock { $0.append(seconds) }
        }
        var values: [Double] { sets.withLock { $0 } }
    }

    final class Done { var ends: [(target: Double, dropped: Bool)] = [] }

    func make(_ fake: FakeSet, _ done: Done, allow: @escaping (Double) -> Bool = { _ in true }) -> SeekOwner {
        SeekOwner(set: { fake.run($0) }, allow: allow) { target, _, dropped in done.ends.append((target, dropped)) }
    }

    /// Waits on the main actor until `ready` or about 2 s.
    func until(_ ready: () -> Bool) async {
        for _ in 0..<400 where !ready() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func aSetRunsOffTheMainActorAndReportsItsEnd() async {
        let fake = FakeSet(), done = Done(), owner = make(fake, done)
        owner.send(42)
        #expect(owner.busy)  // the main actor goes on at once
        await until { !owner.busy }
        #expect(fake.values == [42])
        #expect(done.ends.map(\.target) == [42] && done.ends.map(\.dropped) == [false])
        #expect(fake.offMain.withLock { $0 } == [true])
    }

    @Test func asksDuringASetKeepOnlyTheNewestAndRunItAfter() async {
        let fake = FakeSet(), done = Done(), owner = make(fake, done)
        fake.held.withLock { $0 = true }
        owner.send(10)
        owner.send(20)
        owner.send(30)
        #expect(owner.pending == 30)
        fake.held.withLock { $0 = false }
        await until { done.ends.count == 2 && !owner.busy }
        #expect(fake.values == [10, 30])  // 20 never runs
        #expect(owner.pending == nil)
    }

    @Test func dropDuringASetMarksItsEndAndRunsNothingMore() async {
        let fake = FakeSet(), done = Done(), owner = make(fake, done)
        fake.held.withLock { $0 = true }
        owner.send(10)
        owner.send(20)
        owner.drop()  // a load, a stop or a skip
        fake.held.withLock { $0 = false }
        await until { !owner.busy }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(fake.values == [10])
        #expect(done.ends.count == 1 && done.ends[0].dropped)
        owner.send(40)  // the next set is not dropped
        await until { done.ends.count == 2 }
        #expect(done.ends.last?.dropped == false)
    }

    @Test func aRefusedSetDoesNotRun() async {
        let fake = FakeSet(), done = Done(), owner = make(fake, done, allow: { _ in false })  // no entry of ours
        owner.send(10)
        #expect(!owner.busy)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(fake.values.isEmpty && done.ends.isEmpty)
    }
}

/// CLA-238: after a jump, the poll waits for the target, or builds the lost song's queue again once.
@Suite struct JumpWatchTests {
    let watch = JumpWatch(target: 160, track: "s1", length: 222, retried: false)

    @Test func theJumpWaitsUntilTheSongReachesTheTarget() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theJumpWaitsUntilTheSongReachesTheTarget") }

        #expect(watch.check(lost: false, now: "s1", time: 12, ms: 500) == .wait)
        #expect(watch.check(lost: false, now: "s1", time: 160.4, ms: 900) == .done)
    }

    @Test func anotherSongOrTenSecondsEndTheWatch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anotherSongOrTenSecondsEndTheWatch") }

        #expect(watch.check(lost: false, now: "s2", time: 3, ms: 500) == .done)
        #expect(watch.check(lost: false, now: "s1", time: 12, ms: 10_001) == .done)
    }

    @Test func aLostSongIsBuiltAgainOnceThenFails() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLostSongIsBuiltAgainOnceThenFails") }

        #expect(watch.check(lost: true, now: nil, time: 0, ms: 300) == .recover)
        let again = JumpWatch(target: 160, track: "s1", length: 222, retried: true)
        #expect(again.check(lost: true, now: nil, time: 0, ms: 300) == .fail)
    }

    @Test func aJumpToTheSongsLastSecondsMayEndItInTheNormalWay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aJumpToTheSongsLastSecondsMayEndItInTheNormalWay") }

        let nearEnd = JumpWatch(target: 219, track: "s1", length: 222, retried: false)
        #expect(nearEnd.check(lost: true, now: nil, time: 0, ms: 3_000) == .done)
        let noLength = JumpWatch(target: 219, track: "s1", length: nil, retried: false)
        #expect(noLength.check(lost: true, now: nil, time: 0, ms: 3_000) == .recover)
    }
}
