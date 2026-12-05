import Darwin
import Foundation

struct ProcessMetrics {
    var cpuSeconds: Double
    var residentBytes: UInt64
    var uptime: TimeInterval

    static func sample() -> ProcessMetrics? {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return nil }
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let cpu = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
        return .init(cpuSeconds: cpu, residentBytes: UInt64(info.resident_size), uptime: ProcessInfo.processInfo.systemUptime)
    }

    /// Memory as Activity Monitor's "Memory" column shows it (the physical footprint), which is
    /// what the 0.63 memory targets are measured against. Video decoding runs in a separate macOS
    /// process (VTDecoderXPCService) and is not included.
    static func footprintBytes() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? UInt64(info.phys_footprint) : nil
    }

    func cpuPercent(since previous: ProcessMetrics) -> Double {
        guard uptime > previous.uptime else { return 0 }
        return max(0, (cpuSeconds - previous.cpuSeconds) / (uptime - previous.uptime) * 100)
    }
}
