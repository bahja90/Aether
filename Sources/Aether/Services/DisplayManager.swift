import AppKit
import ColorSync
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
                id: Self.persistentID(for: number),
                name: screen.localizedName,
                pixelWidth: pixels.width,
                pixelHeight: pixels.height,
                scaleFactor: screen.backingScaleFactor,
                isMain: screen == NSScreen.main,
                maximumFramesPerSecond: screen.maximumFramesPerSecond,
                legacyID: number.stringValue,
                frame: screen.frame
            )
        }
        .sorted { lhs, rhs in lhs.isMain && !rhs.isMain }
    }

    private static func persistentID(for number: NSNumber) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(CGDirectDisplayID(number.uint32Value))?.takeRetainedValue() else {
            return number.stringValue
        }
        return CFUUIDCreateString(nil, uuid) as String
    }

    func profile(for id: String) -> DisplayProfile? {
        displays.first { $0.id == id || $0.legacyID == id }
    }

    func screen(for displayID: String) -> NSScreen? {
        NSScreen.screens.first { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            guard let number else { return false }
            return Self.persistentID(for: number) == displayID || number.stringValue == displayID
        }
    }
}

