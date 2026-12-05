import AppKit
import SwiftUI

/// A one-line text field that confirms what you typed when you press Return or click anywhere
/// else: it stops editing (no blinking cursor left behind), tidies the text and shows a short
/// check-mark confirmation beside it. The binding still follows each keystroke, so a live preview
/// (such as the clock greeting) keeps updating while you type. Escape puts back the confirmed text.
struct CommitTextField: View {
    private let title: LocalizedStringKey
    @Binding private var text: String
    private let savedMessage: String
    private let clearedMessage: String
    private let limit: Int
    private let onCommit: (String) -> Void

    @State private var lastCommitted = ""
    @State private var confirmation: String?
    @State private var confirmationToken = 0
    @FocusState private var focused: Bool

    init(_ title: LocalizedStringKey, text: Binding<String>, savedMessage: String, clearedMessage: String,
         limit: Int = 100, onCommit: @escaping (String) -> Void = { _ in }) {
        self.title = title
        _text = text
        self.savedMessage = savedMessage
        self.clearedMessage = clearedMessage
        self.limit = limit
        self.onCommit = onCommit
    }

    /// What a typed value is saved as: trimmed, and no longer than the place it is used allows.
    nonisolated static func committedValue(_ typed: String, limit: Int) -> String {
        String(typed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
    }

    var body: some View {
        HStack(spacing: 10) {
            TextField(title, text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit {
                    commit(confirmAlways: true)
                    endEditing()
                }
                .onExitCommand {
                    text = lastCommitted
                    endEditing()
                }
            if let confirmation {
                Label {
                    Text(verbatim: confirmation)
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(AetherTheme.live)
                }
                .font(.callout)
                .lineLimit(1)
                .fixedSize()
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: confirmation)
        .onAppear { lastCommitted = text }
        .onChange(of: text) { _, value in
            // Changed from outside (another wallpaper, a preset): that is the confirmed text now.
            if !focused { lastCommitted = value }
        }
        .onChange(of: focused) { wasFocused, isFocused in
            // Clicking elsewhere ends editing: confirm what was typed.
            if wasFocused && !isFocused { commit(confirmAlways: false) }
        }
    }

    private func commit(confirmAlways: Bool) {
        let value = Self.committedValue(text, limit: limit)
        if text != value { text = value }
        let changed = value != lastCommitted
        lastCommitted = value
        if changed { onCommit(value) }
        guard changed || confirmAlways else { return }
        let message = value.isEmpty ? clearedMessage : savedMessage
        confirmation = message
        confirmationToken += 1
        let token = confirmationToken
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested,
                             userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            if confirmationToken == token { confirmation = nil }
        }
    }

    private func endEditing() {
        focused = false
        // SwiftUI on macOS can keep the field editor (and its blinking cursor) after Return.
        DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) }
    }
}

/// Clicking outside a text field that is being edited ends the editing, as in most Mac apps'
/// settings. Without this, a click on empty space leaves the cursor blinking in the field.
@MainActor
enum EndEditingOnOutsideClick {
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            MainActor.assumeIsolated { endEditingIfOutside(event) }
            return event
        }
    }

    static func endEditingIfOutside(_ event: NSEvent) {
        guard let window = event.window,
              let editor = window.firstResponder as? NSTextView, editor.isFieldEditor,
              let field = editor.delegate as? NSView, field.window === window else { return }
        guard shouldEndEditing(clickInField: field.convert(event.locationInWindow, from: nil), fieldBounds: field.bounds)
        else { return }
        window.makeFirstResponder(nil)
    }

    nonisolated static func shouldEndEditing(clickInField point: NSPoint, fieldBounds: NSRect) -> Bool {
        !fieldBounds.contains(point)
    }
}
