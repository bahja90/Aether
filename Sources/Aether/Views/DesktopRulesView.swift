import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Playlists page: what every display shows, saved under a name (0.67).
struct SavedSetupsSection: View {
    @ObservedObject var rules: DesktopRules
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager
    @State private var isNaming = false
    @State private var name = ""
    @State private var deleting: WallpaperSetup?

    var body: some View {
        AutomationSection(title: "Saved Setups", icon: "rectangle.on.rectangle") {
            Button { name = ""; isNaming = true } label: { Label("Save Current Setup…", systemImage: "plus") }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .disabled(engine.assignments.isEmpty || engine.isAppRuleShowing)
        } content: {
            if rules.setups.isEmpty {
                EmptyAutomationCard(icon: "rectangle.on.rectangle", title: "No saved setups",
                                    message: "Save what all your displays show under a name, and bring it back with one click, from the menu bar too.")
            } else {
                VStack(spacing: 0) {
                    ForEach(rules.setups) { setup in
                        row(setup)
                        if setup.id != rules.setups.last?.id { Divider() }
                    }
                }
                .padding(.horizontal, 16)
                .glassPanel(radius: 16)
            }
        }
        .alert("Save Current Setup", isPresented: $isNaming) {
            TextField("Name, for example “Work”", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { rules.saveSetup(named: name, assignments: engine.assignments) }
        } message: {
            Text("Remembers the wallpaper, crop and speed of every display. A setup with the same name is replaced.")
        }
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { setup in
            Button("Delete Setup", role: .destructive) { rules.deleteSetup(setup) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("The wallpapers stay in your library.") }
    }

    private func row(_ setup: WallpaperSetup) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 5) {
                ForEach(wallpapers(in: setup).prefix(3)) { wallpaper in
                    WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false, stillThumbnail: true)
                        .frame(width: 56, height: 35)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(setup.name).font(.headline).lineLimit(2)
                Text(setup.assignments.count == 1 ? "1 display" : "\(setup.assignments.count) displays").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Show") { engine.apply(setup, library: library, displayManager: displays) }
                .buttonStyle(RibbonButtonStyle(compact: true))
            Button { deleting = setup } label: { Image(systemName: "trash").frame(width: 14) }
                .buttonStyle(SoftButtonStyle(destructive: true))
                .help("Delete Setup…")
                .accessibilityLabel("Delete setup \(setup.name)")
        }
        .padding(.vertical, 12)
    }

    private func wallpapers(in setup: WallpaperSetup) -> [Wallpaper] {
        var seen = Set<UUID>()
        return setup.assignments.sorted { $0.key < $1.key }.compactMap { _, assignment in
            seen.insert(assignment.wallpaperID).inserted ? library.wallpaper(id: assignment.wallpaperID) : nil
        }
    }
}

/// Playlists page: what happens while a chosen app is open or in front (0.67).
struct AppRulesSection: View {
    @ObservedObject var rules: DesktopRules
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var editing: AppRule?

    var body: some View {
        AutomationSection(title: "Rules for Apps", icon: "app.badge") {
            Button { editing = AppRule(bundleID: "", appName: "") } label: { Label("New Rule", systemImage: "plus") }
                .buttonStyle(RibbonButtonStyle(compact: true))
        } content: {
            if rules.rules.isEmpty {
                EmptyAutomationCard(icon: "app.badge", title: "No rules yet",
                                    message: "While an app you choose is open, Aether can pause, or show another wallpaper or setup. Afterwards your wallpaper comes back.")
            } else {
                VStack(spacing: 0) {
                    ForEach(rules.rules) { rule in
                        row(rule)
                        if rule.id != rules.rules.last?.id { Divider() }
                    }
                }
                .padding(.horizontal, 16)
                .glassPanel(radius: 16)
                Text("If several rules fit, the app in front goes first, then the rule higher in this list. A wallpaper you choose yourself stays.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .sheet(item: $editing) { rule in AppRuleEditor(rules: rules, rule: rule) }
    }

    private func row(_ rule: AppRule) -> some View {
        HStack(spacing: 12) {
            AppIcon(bundleID: rule.bundleID).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if rules.activeRule?.id == rule.id {
                        Circle().fill(AetherTheme.live).frame(width: 7, height: 7).shadow(color: AetherTheme.live, radius: 4)
                            .accessibilityLabel(Text("Active now"))
                    }
                    Text(rule.appName).font(.headline).lineLimit(1)
                }
                Text("\(Text(LocalizedStringKey(rule.moment.rawValue))): \(effect(of: rule))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            // The style draws the label even when labels are hidden, so the name is for VoiceOver only.
            Toggle(isOn: Binding(get: { rule.isEnabled }, set: { on in
                var copy = rule; copy.isEnabled = on; rules.saveRule(copy)
            })) { EmptyView() }
            .toggleStyle(AuroraToggleStyle())
            .fixedSize()
            .accessibilityLabel(Text("\(Text("Enabled")): \(rule.appName)"))
            .fixedSize()
            Button("Edit") { editing = rule }.buttonStyle(SoftButtonStyle())
            Button { rules.deleteRule(rule) } label: { Image(systemName: "trash").frame(width: 14) }
                .buttonStyle(SoftButtonStyle(destructive: true))
                .help("Delete Rule")
                .accessibilityLabel("Delete the rule for \(rule.appName)")
        }
        .padding(.vertical, 12)
    }

    private func effect(of rule: AppRule) -> String {
        switch rule.action {
        case .pause: return String(localized: "pause the animation")
        case .wallpaper:
            guard let title = rule.wallpaperID.flatMap({ library.wallpaper(id: $0)?.title }) else {
                return String(localized: "the wallpaper is gone, choose another one")
            }
            return String(localized: "show “\(title)”")
        case .setup:
            guard let name = rules.setups.first(where: { $0.id == rule.setupID })?.name else {
                return String(localized: "the setup is gone, choose another one")
            }
            return String(localized: "show “\(name)”")
        }
    }
}

/// The icon of an installed app, or a plain one when it isn't installed.
private struct AppIcon: View {
    let bundleID: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().accessibilityHidden(true)
        } else {
            Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary).padding(3).accessibilityHidden(true)
        }
    }
}

private struct AppRuleEditor: View {
    @ObservedObject var rules: DesktopRules
    @State var rule: AppRule
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss

    private var isNew: Bool { !rules.rules.contains { $0.id == rule.id } }

    private var wallpaperSelection: Binding<Set<UUID>> {
        Binding(get: { rule.wallpaperID.map { [$0] } ?? [] },
                set: { value in rule.wallpaperID = value.subtracting(rule.wallpaperID.map { [$0] } ?? []).first })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            (isNew ? Text("New Rule") : Text("Edit Rule")).font(.title2.bold())
            HStack(spacing: 12) {
                if rule.bundleID.isEmpty {
                    Text("Choose the app this rule is for.").foregroundStyle(.secondary)
                } else {
                    AppIcon(bundleID: rule.bundleID).frame(width: 34, height: 34)
                    Text(rule.appName).font(.headline).lineLimit(1)
                }
                Spacer(minLength: 8)
                Menu("Choose an App") {
                    ForEach(openApps, id: \.bundleID) { app in
                        Button(app.name) { rule.bundleID = app.bundleID; rule.appName = app.name }
                    }
                    Divider()
                    Button("Another App…") { chooseFromDisk() }
                }
                .fixedSize()
            }
            LabeledContent("When") {
                AetherSegmented("When", selection: $rule.moment, options: AppRule.Moment.allCases) { LocalizedStringKey($0.rawValue) }
                    .fixedSize()
            }
            LabeledContent("What happens") {
                AetherSegmented("What happens", selection: $rule.action, options: AppRule.Action.allCases) { LocalizedStringKey($0.rawValue) }
                    .fixedSize()
            }
            switch rule.action {
            case .pause:
                Text("The animation stops and saves energy. The wallpaper stays visible and moves again when the rule ends.")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            case .wallpaper:
                WallpaperPickerGrid(wallpapers: library.wallpapers.filter { $0.playableURL != nil },
                                    selection: wallpaperSelection, allowsSelectAll: false)
            case .setup:
                if rules.setups.isEmpty {
                    Text("Save a setup on the Playlists page first.").foregroundStyle(.secondary)
                } else {
                    Picker("Setup", selection: $rule.setupID) {
                        Text("Choose a setup").tag(Optional<UUID>.none)
                        ForEach(rules.setups) { setup in Text(setup.name).tag(Optional(setup.id)) }
                    }
                    .fixedSize()
                }
                Spacer(minLength: 0)
            }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save Rule") { rules.saveRule(rule); dismiss() }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!rule.isComplete)
            }
        }
        .padding(24)
        .frame(width: 700, height: rule.action == .wallpaper ? 600 : 330)
    }

    private struct OpenApp { let bundleID: String; let name: String }

    /// The apps that are open now, without Aether itself.
    private var openApps: [OpenApp] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications.compactMap { app -> OpenApp? in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                  let name = app.localizedName, seen.insert(id).inserted else { return nil }
            return OpenApp(bundleID: id, name: name)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func chooseFromDisk() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        rule.bundleID = id
        rule.appName = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
