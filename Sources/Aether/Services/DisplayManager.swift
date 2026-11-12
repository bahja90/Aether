import AppKit
import SwiftUI

@MainActor
final class DisplayManager: ObservableObject {
    @Published private(set) var displays: [DisplayProfile] = []
    private var observer: NSObjectProtocol?

    init() {
        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func refresh() {
        displays = NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let mode = CGDisplayCopyDisplayMode(CGDirectDisplayID(number.uint32Value))
            let pixels = DisplayProfile.orientedPixels(
                width: mode?.pixelWidth ?? Int(screen.frame.width * screen.backingScaleFactor),
                height: mode?.pixelHeight ?? Int(screen.frame.height * screen.backingScaleFactor),
                portrait: screen.frame.height > screen.frame.width
            )
            return DisplayProfile(
                id: number.stringValue,
                name: screen.localizedName,
                pixelWidth: pixels.width,
                pixelHeight: pixels.height,
                scaleFactor: screen.backingScaleFactor,
                isMain: screen == NSScreen.main,
                maximumFramesPerSecond: screen.maximumFramesPerSecond
            )
        }
        .sorted { lhs, rhs in lhs.isMain && !rhs.isMain }
    }

    func screen(for displayID: String) -> NSScreen? {
        NSScreen.screens.first { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            return number?.stringValue == displayID
        }
    }
}
