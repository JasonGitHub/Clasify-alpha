import Testing
@testable import ClasifyCore

/// CLA-308 (Jason 01:29 JST 12-18: "yeah take it out"): during a fast spin on the phone the strip
/// shows the real neighbours of the middle album, also while the big letter shows. There is no
/// second strip with one cover per letter, so Cover Flow loads only the covers around the middle
/// (its drawn small covers and the large ones near it); none from far letters.
@Suite struct CoverFlowSpinNeighboursTests {
    @Test func aPhoneSpinLoadsOnlyTheMiddlesNeighbours() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPhoneSpinLoadsOnlyTheMiddlesNeighbours") }

        // 300 albums over 10 letters (30 each), each with its own small cover.
        let letters = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]
        var s = withCoverFlow((0..<300).map { letters[$0 / 30] + String(format: "%03d", $0) })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            return t
        }
        s.platform = .phone
        send(&s, .select, now: 150)
        s.top.sel = 40
        var t = 200.0, lettered = 0
        func check(_ when: String) {
            let list = s.coverFlowAlbums, sel = s.top.sel
            let near = max(AppState.coverFlowSmallNear, AppState.coverFlowLargeNear)
            var allowed: Set<String> = []
            for k in max(0, sel - near)...min(list.count - 1, sel + near) {
                if let id = s.albumCovers[list[k].id] { allowed.insert(id) }
                if let id = s.albumLargeCovers[list[k].id] { allowed.insert(id) }
            }
            let order = s.coverFlowLoadOrder(near: 0, ahead: 1)
            let far = order.filter { !allowed.contains($0) }
            #expect(far.isEmpty, "\(when): covers loaded away from the middle \(sel): \(far)")
            if s.coverFlowLetter != nil { lettered += 1 }
        }
        for i in 0..<40 {  // fast steps one way: the big letter shows (the phone: from the 15th, CLA-369)
            send(&s, .wheel(1), now: t)
            check("forward step \(i)")
            t += 0.05
        }
        for i in 0..<20 {  // and back
            send(&s, .wheel(-1), now: t)
            check("back step \(i)")
            t += 0.05
        }
        send(&s, .tick, now: t + 5)  // the letter ends: the stop
        check("stop")
        #expect(lettered > 20)  // the big letter stays (CLA-369)
    }
}
