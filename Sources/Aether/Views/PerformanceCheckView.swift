import AppKit
import SwiftUI

/// Help → Measure Performance (0.64.3): three minutes of memory, processor and smoothness
/// figures, shown as a plain report the person can paste into a message.
struct PerformanceCheckView: View {
    @ObservedObject private var check = PerformanceCheck.shared
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Measure Performance").font(.title2.bold())
            switch check.state {
            case .idle: intro
            case .recording: recording
            case .finished: result
            }
        }
        .padding(22)
        .frame(width: 520)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("For two minutes, Aether measures its own memory, processor use and how smoothly it draws. Nothing is sent anywhere.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                Label("Press Start, then scroll through Discover for one minute.", systemImage: "1.circle")
                Label("When asked, close the Aether window and leave your Mac alone for another minute.", systemImage: "2.circle")
                Label("The result appears here and is copied, ready to paste into a message.", systemImage: "3.circle")
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Start") { copied = false; check.start() }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var recording: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProgressView(value: check.progress, total: PerformanceCheck.duration)
                .tint(AetherTheme.violet)
            switch check.stage {
            case .scrolling:
                Text("Recording… \(timeLeft) left").font(.headline).monospacedDigit()
                Text("Scroll through Discover now.")
                    .foregroundStyle(.secondary)
            case .closeWindow:
                Text("Now close the Aether window. The check continues on its own.")
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            case .settling, .wallpaperOnly:
                Text("Recording… \(timeLeft) left").font(.headline).monospacedDigit()
                Text("Window closed: measuring the wallpaper on its own.")
                    .foregroundStyle(.secondary)
            }
            if let latest = check.latest {
                Text("Memory now: \(Int((Double(latest.memoryBytes) / Double(PerformanceSummary.megabyte)).rounded())) MB")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            HStack {
                Spacer()
                Button("Stop and Show Result") { check.stop() }
            }
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The report below is on the clipboard. Paste it into a message or an email to support.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(check.report)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(height: 260)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Button("Measure Again") { copied = false; check.start() }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(check.report, forType: .string)
                    copied = true
                } label: {
                    if copied { Text("Copied") } else { Text("Copy Report") }
                }
                Button("Done") { dismiss() }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var timeLeft: String {
        let seconds = check.secondsLeft
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
