import SwiftUI

struct PerformanceMonitorView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @State private var sample: ProcessMetrics?
    @State private var cpu: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("CPU", value: cpu.map { String(format: "%.1f%%", $0) } ?? "Measuring…")
            LabeledContent("Resident memory", value: sample.map {
                ByteCountFormatter.string(fromByteCount: Int64($0.residentBytes), countStyle: .memory)
            } ?? "Unavailable")
            LabeledContent("Active displays", value: "\(engine.assignments.keys.filter { engine.isRendering(on: $0) }.count)")
            LabeledContent("Playback", value: engine.suspensionReason.map { "Paused: \($0)" } ?? engine.status)
            Text("Samples every 2 seconds while this panel is visible. CPU uses 100% per core. Memory excludes separate system video-decoder processes and GPU allocations; compare with Activity Monitor.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task {
            while !Task.isCancelled {
                if let next = ProcessMetrics.sample() {
                    if let previous = sample { cpu = next.cpuPercent(since: previous) }
                    sample = next
                }
                do { try await Task.sleep(for: .seconds(2)) } catch { break }
            }
        }
    }
}
