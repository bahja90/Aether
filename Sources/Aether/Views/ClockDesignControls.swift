import AppKit
import SwiftUI

/// The clock's look: style, colour, position, size, lines and greeting. Shared by Settings, a
/// wallpaper's Effects tab and Studio's clock designer.
struct ClockDesignControls: View {
    @Binding var clock: ClockSettings
    var showsPlacement = true
    var showsBehindSubject = true
    @ObservedObject private var calendarLine = NextEventProvider.shared

    var body: some View {
        Picker("Style", selection: $clock.style) {
            ForEach(ClockStyle.allCases) { style in Text(LocalizedStringKey(style.rawValue)).tag(style) }
        }
        Picker("Color", selection: Binding(get: { clock.resolvedColor }, set: { clock.color = $0 })) {
            ForEach(ClockColor.allCases) { color in
                Label {
                    Text(LocalizedStringKey(color.rawValue))
                } icon: {
                    Image(systemName: "circle.fill").foregroundStyle(swatch(color))
                }
                .tag(color)
            }
        }
        if showsPlacement {
            Picker("Position", selection: $clock.placement) {
                ForEach(ClockPlacement.allCases) { place in Text(LocalizedStringKey(place.rawValue)).tag(place) }
            }
        }
        LabeledContent("Size") {
            AetherSlider("Clock size", value: $clock.size, in: 0.5...2)
                .frame(maxWidth: 240)
                .accessibilityLabel("Clock size")
        }
        Toggle("Show seconds", isOn: $clock.showsSeconds)
        Toggle("Show weekday and date", isOn: $clock.showsDate)
        Toggle("Show a greeting (“Good morning”)", isOn: $clock.showsGreeting)
        if clock.showsGreeting {
            CommitTextField("Your name (optional)", text: $clock.greetingName,
                            savedMessage: String(localized: "Name saved"),
                            clearedMessage: String(localized: "Name removed"),
                            limit: ClockSettings.greetingNameLimit)
                .frame(maxWidth: 360, alignment: .leading)
        }
        Toggle("Show my next calendar event", isOn: Binding(
            get: { clock.showsNextEvent },
            set: { on in
                clock.showsNextEvent = on
                if on { Task { await NextEventProvider.shared.start() } }
            }))
        if clock.showsNextEvent {
            if calendarLine.access == .denied {
                Text("Aether can’t read your calendar. Allow it in System Settings → Privacy & Security → Calendars.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Open Privacy Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(SoftButtonStyle())
            } else {
                Text("Only the next event’s time and title are read, on this Mac. Nothing is sent anywhere.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if showsBehindSubject {
            Toggle("Place the clock behind the main subject", isOn: $clock.behindSubject)
        }
    }

    private func swatch(_ color: ClockColor) -> AnyShapeStyle {
        let colors = color.colors.map { Color(red: Double($0.x), green: Double($0.y), blue: Double($0.z)) }
        return colors.count > 1
            ? AnyShapeStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(colors.first ?? .white)
    }
}

/// Built-in and saved clock looks, plus "Save Current Look".
struct ClockPresetMenu: View {
    @Binding var clock: ClockSettings
    @State private var saved = ClockPreset.saved()
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        Menu {
            Section("Built-in") {
                ForEach(ClockPreset.builtIn) { preset in
                    Button(preset.name) { use(preset) }
                }
            }
            if !saved.isEmpty {
                Section("Saved") {
                    ForEach(saved) { preset in Button(preset.name) { use(preset) } }
                }
                Menu("Delete Saved Look") {
                    ForEach(saved) { preset in
                        Button(preset.name, role: .destructive) {
                            saved.removeAll { $0.id == preset.id }
                            ClockPreset.save(saved)
                        }
                    }
                }
            }
            Divider()
            Button("Save Current Look…") { name = ""; naming = true }
        } label: {
            Label("Clock Presets", systemImage: "wand.and.stars")
        }
        .alert("Save Clock Look", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { return }
                saved.append(ClockPreset(name: String(clean.prefix(40)), clock: clock))
                ClockPreset.save(saved)
            }
        } message: {
            Text("Saved looks appear in this menu everywhere you set up a clock.")
        }
        .onAppear { saved = ClockPreset.saved() }
    }

    private func use(_ preset: ClockPreset) {
        var look = preset.clock
        // A preset changes the look; on/off and your greeting name stay as they are.
        look.isEnabled = clock.isEnabled
        look.greetingName = clock.greetingName
        clock = look
    }
}
