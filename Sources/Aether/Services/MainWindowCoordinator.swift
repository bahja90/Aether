import AppKit
import SwiftUI

/// Share one reopen route between Dock events and the native status menu.
@MainActor
final class MainWindowCoordinator {
    static let shared = MainWindowCoordinator()
    private weak var window: NSWindow?
    var registeredWindow: NSWindow? { window }
    private var createWindow: (() -> Void)?
    /// Opens the main window without needing one to exist first. Set by the app's menu
    /// commands, which SwiftUI builds at launch even when no window opens (at login). Before
    /// 0.64.14 the only opener came from the window itself, so after a login launch a Dock click
    /// found nothing to open and the window never appeared until Aether was quit and reopened.
    private var launchOpener: (() -> Void)?
    private var closeObserver: NSObjectProtocol?
    private var closedWindow: ObjectIdentifier?

    func register(_ window: NSWindow, create: @escaping () -> Void) {
        createWindow = create
        guard self.window !== window else { return }
        // A window that has started closing is never registered again.
        guard closedWindow != ObjectIdentifier(window) || window.isVisible else { return }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        self.window = window
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] note in
            let closing = (note.object as? NSWindow).map(ObjectIdentifier.init)
            // Notification is delivered synchronously on the main queue.
            MainActor.assumeIsolated {
                self?.closedWindow = closing
                self?.window = nil
                // With the window gone, its previews are no longer needed: free them.
                PreviewImageCache.clear()
            }
        }
    }

    func setLaunchOpener(_ open: @escaping () -> Void) {
        launchOpener = open
    }

    deinit {
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
    }

    @discardableResult
    func show() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        if let window, NSApp.windows.contains(where: { $0 === window }) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            return true
        }
        // A main window that is showing or in the Dock but never registered. A closed window can
        // linger in NSApp.windows while it is freed, so only live ones are brought back.
        if let existing = NSApp.windows.first(where: { Self.isMainWindow($0) && ($0.isVisible || $0.isMiniaturized) }) {
            if existing.isMiniaturized { existing.deminiaturize(nil) }
            existing.makeKeyAndOrderFront(nil)
            return true
        }
        guard let open = createWindow ?? launchOpener else { return false }
        // Do not rebuild a scene synchronously inside AppKit's reopen callback.
        DispatchQueue.main.async { open() }
        return true
    }
}

extension MainWindowCoordinator {
    /// SwiftUI names WindowGroup windows after the scene id ("aether-main-AppWindow-1").
    static func isMainWindow(_ window: NSWindow) -> Bool {
        window.identifier?.rawValue.hasPrefix("aether-main") == true
    }
}

struct MainWindowRegistration: NSViewRepresentable {
    let createWindow: () -> Void

    func makeNSView(context: Context) -> MainWindowAnchor {
        let view = MainWindowAnchor()
        view.createWindow = createWindow
        return view
    }

    func updateNSView(_ view: MainWindowAnchor, context: Context) {
        view.createWindow = createWindow
        view.registerWindow()
    }
}

final class MainWindowAnchor: NSView {
    var createWindow: (() -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        registerWindow()
    }
    /// Registers on the next turn of the main loop, never during a view update. When the window
    /// is closing, AppKit and SwiftUI may still update this view while the window is being freed;
    /// taking a weak reference to a window in that state stops the app ("Cannot form weak
    /// reference"). One turn later the window is either alive and showing, or this view has left it.
    func registerWindow() {
        Task { @MainActor [weak self] in
            guard let self, let window = self.window, let createWindow = self.createWindow else { return }
            MainWindowCoordinator.shared.register(window, create: createWindow)
        }
    }
}
