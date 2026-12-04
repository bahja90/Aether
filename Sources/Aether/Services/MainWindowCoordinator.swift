import AppKit
import SwiftUI

/// Share one reopen route between Dock events and the native status menu.
@MainActor
final class MainWindowCoordinator {
    static let shared = MainWindowCoordinator()
    private weak var window: NSWindow?
    var registeredWindow: NSWindow? { window }
    private var createWindow: (() -> Void)?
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
        guard let createWindow else { return false }
        // Do not rebuild a scene synchronously inside AppKit's reopen callback.
        DispatchQueue.main.async { createWindow() }
        return true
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
