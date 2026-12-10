import ServiceManagement
import SwiftUI

/// macOS's login item state for Aether, behind a small protocol so the repair rules can be tested.
enum LoginItemStatus: Equatable {
    case enabled, notRegistered, requiresApproval, notFound
}

protocol LoginItemService {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
}

struct MainAppLoginItem: LoginItemService {
    var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notFound: .notFound
        default: .notRegistered
        }
    }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
}

@MainActor
final class LaunchAtLoginManager: ObservableObject {
    /// The person's own choice. macOS's status was the only record before 0.65, so an update that
    /// lost the login item could not tell "turned off" from "lost".
    static let wantedKey = "Aether.LaunchAtLoginWanted"

    enum Repair: Equatable {
        case nothing
        /// First run of 0.65 or later: the choice was taken from macOS's current status.
        case recorded
        case registeredAgain
        /// macOS needs the person's approval in System Settings → General → Login Items.
        case needsApproval
        case failed(String)
    }

    @Published private(set) var isEnabled = false
    /// The person wants Aether at login, but macOS waits for their approval.
    @Published private(set) var needsApproval = false
    @Published var errorMessage: String?

    private let service: LoginItemService
    private let defaults: UserDefaults

    init(service: LoginItemService = MainAppLoginItem(), defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        refresh()
    }

    /// The recorded choice; nil before the first run of 0.65.
    var isWanted: Bool? { defaults.object(forKey: Self.wantedKey) as? Bool }

    func refresh() {
        let status = service.status
        isEnabled = status == .enabled
        needsApproval = status == .requiresApproval && isWanted != false
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.wantedKey)
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            refresh()
        } catch {
            errorMessage = error.localizedDescription
            refresh()
        }
    }

    /// Run after an update. Registers the login item again when the person wanted it and macOS
    /// lost it; never turns it on for someone who did not ask for it.
    @discardableResult
    func repairAfterUpdate() -> Repair {
        defer { refresh() }
        let status = service.status
        guard let wanted = isWanted else {
            defaults.set(status == .enabled || status == .requiresApproval, forKey: Self.wantedKey)
            return .recorded
        }
        guard wanted else { return .nothing }
        switch status {
        case .enabled:
            return .nothing
        case .requiresApproval:
            return .needsApproval
        case .notRegistered, .notFound:
            do {
                try service.register()
                return service.status == .requiresApproval ? .needsApproval : .registeredAgain
            } catch {
                return .failed(error.localizedDescription)
            }
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
