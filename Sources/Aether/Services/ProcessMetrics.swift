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

    func cpuPercent(since previous: ProcessMetrics) -> Double {
        guard uptime > previous.uptime else { return 0 }
        return max(0, (cpuSeconds - previous.cpuSeconds) / (uptime - previous.uptime) * 100)
    }
}
