import AppIntents
import AppKit
import SwiftUI
import WidgetKit

/// Desktop widget: the wallpaper Aether is showing, with Next and Pause buttons.
/// Reads only the small state Aether shares in its app group container.
enum WidgetShared {
    static var groupID: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "AetherAppGroup") as? String,
              !value.isEmpty, !value.contains("$(") else { return nil }
        return value
    }
    static var defaults: UserDefaults? { groupID.flatMap { UserDefaults(suiteName: $0) } }
    static var thumbnailURL: URL? {
        groupID.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }?
            .appendingPathComponent("now-showing.jpg")
    }

    /// Wakes Aether's handler. The notification carries no data.
    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }
}

struct NowShowingEntry: TimelineEntry {
    let date: Date
    let title: String?
    let paused: Bool
    let animated: Bool
    let image: NSImage?
}

struct NowShowingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowShowingEntry {
        NowShowingEntry(date: Date(), title: "Aether", paused: false, animated: true, image: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowShowingEntry) -> Void) {
        completion(current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowShowingEntry>) -> Void) {
        // Aether reloads the widget whenever the wallpaper or pause state changes.
        completion(Timeline(entries: [current()], policy: .never))
    }

    private func current() -> NowShowingEntry {
        let defaults = WidgetShared.defaults
        let image = WidgetShared.thumbnailURL.flatMap { NSImage(contentsOf: $0) }
        return NowShowingEntry(date: Date(), title: defaults?.string(forKey: "title"),
                               paused: defaults?.bool(forKey: "paused") ?? false,
                               animated: defaults?.bool(forKey: "animated") ?? false, image: image)
    }
}

struct WidgetNextWallpaperIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Wallpaper"
    static var description = IntentDescription("Shows the next wallpaper in Aether Engine.")

    func perform() async throws -> some IntentResult {
        WidgetShared.post("com.bahja90.aether.widget.next")
        return .result()
    }
}

struct WidgetTogglePauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause or Resume Animation"
    static var description = IntentDescription("Pauses or resumes Aether Engine's animated wallpapers.")

    func perform() async throws -> some IntentResult {
        WidgetShared.post("com.bahja90.aether.widget.pause")
        return .result()
    }
}

struct NowShowingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NowShowingEntry

    var body: some View {
        // The picture is part of the content, not only the background: when macOS dims desktop
        // widgets (Widget style "Automatic" while an app is in front) it removes the background,
        // which made the widget black. Content stays, shown in the dimmed style.
        ZStack {
            if let image = entry.image {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .accessibilityHidden(true)
                LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .bottom, endPoint: .center)
            }
            details
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.36, green: 0.26, blue: 0.85), Color(red: 0.89, green: 0.42, blue: 1.0)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Circle().fill(entry.paused ? Color.white.opacity(0.6) : Color.green).frame(width: 7, height: 7)
                Text(LocalizedStringKey(entry.title == nil ? "Not running" : (entry.paused ? "Paused" : "Now showing")))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            Spacer(minLength: 0)
            Text(entry.title.map { LocalizedStringKey(stringLiteral: $0) } ?? LocalizedStringKey("Open Aether to choose a wallpaper"))
                .font(family == .systemSmall ? .headline : .title3.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .shadow(color: .black.opacity(0.6), radius: 4)
            if entry.title != nil {
                HStack(spacing: 8) {
                    Button(intent: WidgetNextWallpaperIntent()) {
                        Label("Next", systemImage: "forward.fill")
                    }
                    Button(intent: WidgetTogglePauseIntent()) {
                        Label(entry.paused ? "Resume" : "Pause", systemImage: entry.paused ? "play.fill" : "pause.fill")
                    }
                }
                .labelStyle(family == .systemSmall ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon))
                .buttonStyle(.bordered)
                .tint(.white)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Lets the label style switch by widget size.
struct AnyLabelStyle: LabelStyle {
    private let make: (Configuration) -> AnyView
    init<S: LabelStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

struct NowShowingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AetherNowShowing", provider: NowShowingProvider()) { entry in
            NowShowingView(entry: entry)
        }
        .configurationDisplayName("Now Showing")
        .description("The wallpaper on your desktop, with Next and Pause.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct AetherWidgetBundle: WidgetBundle {
    var body: some Widget {
        NowShowingWidget()
    }
}
