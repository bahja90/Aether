import SwiftUI

/// The Screen Saver page in the main window's sidebar (moved out of Settings in 0.64.2 so people
/// find it): when Aether's screen saver starts, and what each display shows. Each display can
/// have a screen saver of its own, chosen from your wallpapers and the ones from the Aether
/// website, or show its desktop wallpaper.
struct ScreenSaverPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                PageHeader("Screen Saver", subtitle: "A screen saver for each display, and when it starts.")
                ScreenSaverSettingsView()
            }
            .padding(30)
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .navigationTitle("Screen Saver")
    }
}

struct ScreenSaverSettingsView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var choosingFor: DisplayProfile?

    var body: some View {
        SettingsCard("When to Start") {
            Toggle("Start the screen saver when the Mac is idle", isOn: $engine.idleScreen.isEnabled)
            Picker("After", selection: $engine.idleScreen.minutes) {
                ForEach(IdleScreenSettings.choices, id: \.self) { minutes in
                    if minutes == 1 { Text("1 minute").tag(minutes) } else { Text("\(minutes) minutes").tag(minutes) }
                }
            }
            .fixedSize()
            .disabled(!engine.idleScreen.isEnabled)
            SettingsNote("It plays until you move the pointer or press a key. It doesn’t start during full-screen video or while an app keeps the display awake. To see it now, choose Wallpaper → Show Wallpaper Over Everything.")
        }
        SettingsCard("On Each Display") {
            if displays.displays.isEmpty {
                Text("No displays found.").foregroundStyle(.secondary)
            }
            ForEach(displays.displays) { display in
                displayRow(display)
                if display.id != displays.displays.last?.id { Divider() }
            }
            SettingsNote("Videos play silently. If a chosen wallpaper isn’t downloaded yet, Aether downloads it, and the display shows its desktop wallpaper until then.")
        }
        SettingsCard("Lock Screen and macOS Screen Saver") {
            SettingsNote("While your Mac is locked or showing macOS’s own screen saver, a display with a screen saver of its own shows its picture there (videos as a still picture), and your wallpaper comes back when you return. While the Mac restarts and on the login screen, macOS shows your wallpaper. You can turn this off in Settings → Displays.")
        }
        .sheet(item: $choosingFor) { display in
            ScreenSaverPicker(display: display) { choosingFor = nil }
                .environmentObject(engine)
                .environmentObject(library)
        }
    }

    @ViewBuilder private func displayRow(_ display: DisplayProfile) -> some View {
        let chosen = engine.idleScreen.screenSaver(for: display.id).flatMap { library.wallpaper(id: $0) }
        HStack(spacing: 14) {
            Group {
                if let chosen {
                    WallpaperThumbnailTile(wallpaper: chosen)
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .aspectRatio(16 / 10, contentMode: .fit)
                        .overlay { Image(systemName: "photo.on.rectangle").foregroundStyle(.secondary) }
                }
            }
            .frame(width: 112)
            VStack(alignment: .leading, spacing: 3) {
                Text(display.name).font(.headline)
                if let chosen {
                    Text(chosen.title).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text("Shows its desktop wallpaper").foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Button { choosingFor = display } label: {
                if chosen == nil { Text("Choose…") } else { Text("Change…") }
            }
            .buttonStyle(SoftButtonStyle())
            if chosen != nil {
                Button("Use Desktop") { engine.idleScreen.setScreenSaver(nil, for: display.id) }
                    .buttonStyle(SoftButtonStyle())
                    .help("Show this display’s desktop wallpaper as its screen saver")
            }
        }
    }
}

/// Picks one wallpaper as the screen saver of a display.
private struct ScreenSaverPicker: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    let display: DisplayProfile
    let done: () -> Void
    @State private var selection: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Screen Saver for \(display.name)").font(.title2.bold())
                Text("Choose one wallpaper. It shows only while the screen saver runs; your desktop stays the same.")
                    .foregroundStyle(.secondary)
            }
            WallpaperPickerGrid(wallpapers: library.wallpapers, selection: single, allowsSelectAll: false)
                .frame(minHeight: 380)
            HStack {
                Spacer()
                Button("Cancel") { done() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Use as Screen Saver") { save() }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 760, height: 600)
        .onAppear {
            if let current = engine.idleScreen.screenSaver(for: display.id) { selection = [current] }
        }
    }

    /// One wallpaper at a time: picking another replaces the previous choice.
    private var single: Binding<Set<UUID>> {
        Binding(get: { selection }, set: { newValue in
            selection = newValue.subtracting(selection).first.map { [$0] } ?? newValue
        })
    }

    private func save() {
        guard let id = selection.first else { return }
        // Choosing a screen saver means wanting one: switch "start when idle" on with it (0.64.4).
        var settings = engine.idleScreen
        settings.setScreenSaver(id, for: display.id)
        settings.isEnabled = true
        engine.idleScreen = settings
        if let wallpaper = library.wallpaper(id: id), wallpaper.remoteAsset != nil, wallpaper.playableURL == nil {
            library.enqueueDownloads([wallpaper])
        }
        done()
    }
}
