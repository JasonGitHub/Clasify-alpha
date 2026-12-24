import Foundation
#if canImport(Glibc)
import Glibc
#endif

/// TEMP diagnostic (set #1314 Core failure), never merged: CPU time of the calling thread.
func threadCPU() -> Double {
    var ts = timespec()
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts)
    return Double(ts.tv_sec) + Double(ts.tv_nsec) / 1e9
}
