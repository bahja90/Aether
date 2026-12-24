import AppKit
import SwiftUI

/// Help → Report a Problem.
struct ReportProblemView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var details = ""
    @State private var includeDiagnostics = true
    @State private var preview = ""
    @State private var showingPreview = false
    @State private var message: String?
    @Environment(\.visibleScreenHeight) private var testHeight
    /// Shorter on a small MacBook screen, so Create Email stays above the Dock.
    @MainActor private var previewHeight: CGFloat {
        let visible = testHeight ?? NSScreen.main?.visibleFrame.height ?? 800
        return min(150, max(60, visible - AppLayout.windowChrome - 450))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Report a Problem").font(.title2.bold())
            Text("Tell us what happened and what you expected. Aether opens an email to contact@aetherart.app for you to check and send.")
                .font(.callout).foregroundStyle(.secondary)
                .tint(AetherTheme.link)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $details)
                .font(.body)
                .frame(minHeight: 140)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topLeading) {
                    if details.isEmpty {
                        Text("For example: “The clock disappears after the Mac wakes from sleep.”")
                            .foregroundStyle(.tertiary).padding(.horizontal, 11).padding(.vertical, 6)
                            .allowsHitTesting(false)
                    }
                }
            Toggle("Attach anonymized diagnostics", isOn: $includeDiagnostics)
            Text("Diagnostics list your Aether and macOS versions, display sizes, settings and recent events. They never include wallpaper titles, display names, file paths or your pictures.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if includeDiagnostics {
                DisclosureGroup("See what will be attached", isExpanded: $showingPreview) {
                    ScrollView {
                        Text(preview.isEmpty ? String(localized: "Preparing…") : preview)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: previewHeight)
                }
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create Email") { send() }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 520)
        .tint(AetherTheme.violet)
        .task { preview = await ProblemReporter.diagnostics(engine: engine, displays: displays, library: library) }
    }

    private func send() {
        Task {
            let diagnostics = includeDiagnostics
                ? await ProblemReporter.diagnostics(engine: engine, displays: displays, library: library) : nil
            if ProblemReporter.compose(description: details, diagnostics: diagnostics) {
                details = ""
                dismiss()
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(details + "\n\n" + (diagnostics ?? ""), forType: .string)
                message = String(localized: "No email app is set up, so the report was copied. Paste it into an email to contact@aetherart.app.")
            }
        }
    }
}
