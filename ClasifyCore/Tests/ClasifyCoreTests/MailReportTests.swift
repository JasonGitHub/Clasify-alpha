import Testing
@testable import ClasifyCore

/// Card CX: on the phone, About's row at step 1 is Report a Problem. A press sends `.openMail`
/// (the iPhone shares the play log, CLA-230), and About stays.
@Suite struct MailReportTests {
    /// About on the phone, on the Report a Problem row.
    func phoneAbout() -> AppState {
        var s = ReducerTests().openAbout()
        s.platform = .phone
        send(&s, .wheel(1), now: 1005)
        return s
    }

    @Test func onlyThePhoneHasTheMailRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheMailRow") }

        #expect(Features(.phone).mailReport && !Features(.mac).mailReport)
        #expect(phoneAbout().aboutStatusOpens)
        var mac = ReducerTests().openAbout()
        mac.activated = false
        #expect(!mac.aboutStatusOpens)
    }

    @Test func aPressOpensAMailAndAboutStays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressOpensAMailAndAboutStays") }

        var s = phoneAbout()
        #expect(s.top.off == AppState.aboutStatusStep)
        let stack = s.stack
        #expect(send(&s, .select, now: 1006) == [.openMail])
        #expect(s.stack == stack)
    }

    /// The Mac keeps its Status row: no mail, as before.
    @Test func theMacStatusRowSendsNoMail() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacStatusRowSendsNoMail") }

        var s = ReducerTests().openAbout()
        s.activated = false
        send(&s, .wheel(1), now: 1005)
        #expect(!send(&s, .select, now: 1006).contains(.openMail))
    }
}
