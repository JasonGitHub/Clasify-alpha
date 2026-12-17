import ClasifyCore
import ClasifyShell
import Darwin
import os

/// Play log: memory line (Jason "Yes" 17:41 JST 12-17, log only). Reads the app's memory and
/// writes `MemoryLine` with the artwork loader's cover counts.
@MainActor
enum PhoneMemory {
    static func log(_ why: String, artwork: ArtworkLoader) {
        let counts = artwork.memoryCounts
        PlayLog.shared.add(MemoryLine.line(footprint: footprint(), available: os_proc_available_memory(),
                                           held: counts.held, loading: counts.loading, why: why))
    }

    /// The app's physical footprint in bytes, the number iOS judges the app's memory by; nil on failure.
    private static func footprint() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        // `task_self_trap()` gives this task's port without reading the C global `mach_task_self_`
        // (a shared mutable var to Swift 6). It adds a reference, so it is given back below.
        let task = task_self_trap()
        defer { mach_port_deallocate(task, task) }
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(task, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : nil
    }
}
