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

    func register(_ window: NSWindow, create: @escaping () -> Void) {
        createWindow = create
        guard self.window !== window else { return }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        self.window = window
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            // Notification is delivered synchronously on the main queue.
            MainActor.assumeIsolated {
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
    func registerWindow() {
        guard let window, let createWindow else { return }
        MainWindowCoordinator.shared.register(window, create: createWindow)
    }
}
