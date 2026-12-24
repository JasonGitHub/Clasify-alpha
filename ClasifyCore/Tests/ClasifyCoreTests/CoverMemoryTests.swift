import Testing
@testable import ClasifyCore

/// CLA-308: the phone's NSCache counts bytes, the Mac's counts covers.
struct CoverMemoryTests {
    @Test func thePhoneCountsBytesAndTheMacCountsCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneCountsBytesAndTheMacCountsCovers") }

        let phone = CoverMemory.limits(phone: true), mac = CoverMemory.limits(phone: false)
        #expect(phone.count == 0)
        #expect(phone.bytes == 80_000_000)
        #expect(mac.count == 50)
        #expect(mac.bytes == 0)
    }

    @Test func aCoverCostsItsDecodedBytes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverCostsItsDecodedBytes") }

        #expect(CoverMemory.cost(bytesPerRow: 300 * 4, height: 300) == 360_000)
        #expect(CoverMemory.cost(bytesPerRow: 640 * 4, height: 640) == 1_638_400)
        #expect(CoverMemory.cost(bytesPerRow: -1, height: 300) == 0)
    }

    @Test func aboutTwoHundredSmallCoversFitOnThePhone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aboutTwoHundredSmallCoversFitOnThePhone") }

        let small = CoverMemory.cost(bytesPerRow: 300 * 4, height: 300)
        #expect(CoverMemory.phoneBytes / small == 222)
        // More than the ring (61), the drawn small covers (15) and the menus together.
        #expect(CoverMemory.phoneBytes / small > 2 * (2 * AppState.coverFlowPreloadNear + 1))
    }
}
