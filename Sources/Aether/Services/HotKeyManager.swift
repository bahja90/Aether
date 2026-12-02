import AppKit
import Carbon.HIToolbox

/// System-wide shortcuts (Next / Previous / Pause) that work while Aether is in the background.
/// Uses Carbon's RegisterEventHotKey, which is permitted in the App Store sandbox and needs no
/// Accessibility permission (it only receives the registered key combinations).
@MainActor
final class HotKeyManager: ObservableObject {
    static let shared = HotKeyManager()

    enum Action: String, CaseIterable, Identifiable, Codable {
        case next, previous, pause
        var id: String { rawValue }
        var title: String {
            switch self {
            case .next: String(localized: "Next Wallpaper")
            case .previous: String(localized: "Previous Wallpaper")
            case .pause: String(localized: "Pause or Resume Animation")
            }
        }
        var hotKeyID: UInt32 { switch self { case .next: 1; case .previous: 2; case .pause: 3 } }
    }

    struct Shortcut: Codable, Equatable {
        var keyCode: UInt32
        var carbonModifiers: UInt32
        var keyLabel: String

        var display: String { HotKeyManager.symbols(carbonModifiers) + keyLabel }

        static let defaults: [Action: Shortcut] = [
            .next: Shortcut(keyCode: UInt32(kVK_RightArrow), carbonModifiers: UInt32(controlKey | optionKey | cmdKey), keyLabel: "→"),
            .previous: Shortcut(keyCode: UInt32(kVK_LeftArrow), carbonModifiers: UInt32(controlKey | optionKey | cmdKey), keyLabel: "←"),
            .pause: Shortcut(keyCode: UInt32(kVK_ANSI_P), carbonModifiers: UInt32(controlKey | optionKey | cmdKey), keyLabel: "P"),
        ]
    }

    @Published var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey); registerAll() }
    }
    @Published private(set) var shortcuts: [Action: Shortcut]
    /// Actions whose combination another app already uses.
    @Published private(set) var conflicts: Set<Action> = []

    var handler: ((Action) -> Void)?
    private var references: [Action: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?
    private static let enabledKey = "Aether.GlobalHotKeys.Enabled"
    private static let shortcutsKey = "Aether.GlobalHotKeys.v1"
    nonisolated private static let signature: OSType = 0x41455448 // "AETH"

    private init() {
        isEnabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        if let data = UserDefaults.standard.data(forKey: Self.shortcutsKey),
           let saved = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            shortcuts = Dictionary(uniqueKeysWithValues: saved.compactMap { key, value in Action(rawValue: key).map { ($0, value) } })
        } else {
            shortcuts = Shortcut.defaults
        }
    }

    func start(handler: @escaping (Action) -> Void) {
        self.handler = handler
        if eventHandler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hotKey = EventHotKeyID()
                let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                               nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
                guard status == noErr, hotKey.signature == HotKeyManager.signature else { return OSStatus(eventNotHandledErr) }
                let id = hotKey.id
                Task { @MainActor in HotKeyManager.shared.fire(id) }
                return noErr
            }, 1, &spec, nil, &eventHandler)
        }
        registerAll()
    }

    func set(_ shortcut: Shortcut?, for action: Action) {
        if let shortcut {
            // One combination can only trigger one action.
            for (other, existing) in shortcuts where other != action && existing.keyCode == shortcut.keyCode
                && existing.carbonModifiers == shortcut.carbonModifiers { shortcuts[other] = nil }
            shortcuts[action] = shortcut
        } else { shortcuts[action] = nil }
        save(); registerAll()
    }

    func resetToDefaults() { shortcuts = Shortcut.defaults; save(); registerAll() }

    private func fire(_ id: UInt32) {
        guard isEnabled, let action = Action.allCases.first(where: { $0.hotKeyID == id }) else { return }
        handler?(action)
    }

    private func registerAll() {
        for reference in references.values { UnregisterEventHotKey(reference) }
        references.removeAll(); conflicts.removeAll()
        guard isEnabled, eventHandler != nil else { return }
        for (action, shortcut) in shortcuts {
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers,
                                             EventHotKeyID(signature: Self.signature, id: action.hotKeyID),
                                             GetApplicationEventTarget(), 0, &reference)
            if status == noErr, let reference { references[action] = reference } else { conflicts.insert(action) }
        }
    }

    private func save() {
        let raw = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(raw) { UserDefaults.standard.set(data, forKey: Self.shortcutsKey) }
    }

    // MARK: Conversion helpers (pure, tested)

    nonisolated static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var value: UInt32 = 0
        if flags.contains(.command) { value |= UInt32(cmdKey) }
        if flags.contains(.option) { value |= UInt32(optionKey) }
        if flags.contains(.control) { value |= UInt32(controlKey) }
        if flags.contains(.shift) { value |= UInt32(shiftKey) }
        return value
    }

    /// A global shortcut needs ⌘, ⌥ or ⌃ so it never swallows ordinary typing.
    nonisolated static func isAcceptable(_ carbonModifiers: UInt32) -> Bool {
        carbonModifiers & UInt32(cmdKey | optionKey | controlKey) != 0
    }

    nonisolated static func symbols(_ modifiers: UInt32) -> String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text
    }

    nonisolated static func keyLabel(keyCode: UInt16, characters: String?) -> String {
        switch Int(keyCode) {
        case kVK_LeftArrow: "←"
        case kVK_RightArrow: "→"
        case kVK_UpArrow: "↑"
        case kVK_DownArrow: "↓"
        case kVK_Space: String(localized: "Space")
        case kVK_Return: "↩"
        case kVK_Escape: "⎋"
        case kVK_Delete: "⌫"
        case kVK_Tab: "⇥"
        default: (characters?.uppercased()).flatMap { $0.isEmpty ? nil : $0 } ?? "#\(keyCode)"
        }
    }
}
