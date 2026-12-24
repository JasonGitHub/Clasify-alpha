import Testing
@testable import ClasifyCore

/// CLA-321 study 2: one cover network line a minute at most, times and counts only.
@Suite struct CoverNetLogTests {
    static let fresh = CoverNetSample(dns: 40, connect: 30, tls: 60, firstByte: 200, reused: false, ipv6: true, protocolName: "h2")
    static let reused = CoverNetSample(dns: nil, connect: nil, tls: nil, firstByte: 100, reused: true, ipv6: false, protocolName: "h2")

    @Test func theFirstSampleWritesALineThenOnceAMinute() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstSampleWritesALineThenOnceAMinute") }

        var log = CoverNetLog()
        #expect(log.add(Self.fresh, now: 0)
            == "cover net: 1 loads, 0 on a reused connection, median dns 40 ms, connect 30 ms, tls 60 ms, first byte 200 ms, ipv6 1 of 1, protocols h2 1")
        #expect(log.add(Self.reused, now: 10) == nil)
        #expect(log.add(Self.reused, now: 59) == nil)
        #expect(log.add(Self.fresh, now: 60)
            == "cover net: 3 loads, 2 on a reused connection, median dns 40 ms, connect 30 ms, tls 60 ms, first byte 100 ms, ipv6 1 of 3, protocols h2 3")
    }

    @Test func onlyReusedLoadsHaveNoSetupTimes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyReusedLoadsHaveNoSetupTimes") }

        var log = CoverNetLog()
        let blank = CoverNetSample(dns: nil, connect: nil, tls: nil, firstByte: nil, reused: true, ipv6: nil, protocolName: nil)
        #expect(log.add(blank, now: 0)
            == "cover net: 1 loads, 1 on a reused connection, median dns -, connect -, tls -, first byte -, ipv6 0 of 1, protocols -")
    }
}
