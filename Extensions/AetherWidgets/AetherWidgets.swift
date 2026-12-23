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
            .appendingPathComponent(WidgetSnapshot.thumbnailName)
    }

    /// Wakes Aether's handler. The notification carries no data.
    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }

    /// 0.65.4: posts, then waits (briefly) until Aether has written the new state. WidgetKit
    /// redraws the widget when the button's intent returns, so the widget then changes together
    /// with the desktop instead of showing the old wallpaper until a later reload (#48).
    static func postAndWait(_ name: String, timeout: TimeInterval = 1.5) async {
        let before = updatedStamp()
        post(name)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: 40_000_000)
            if updatedStamp() != before { return }
        }
    }

    /// The snapshot's time and the picture's file date: either changes when Aether has updated.
    private static func updatedStamp() -> [Date?] {
        let picture = thumbnailURL.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        return [defaults?.object(forKey: WidgetSnapshot.Key.updated) as? Date, picture]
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
        // Aether reloads the widget whenever the wallpaper or pause state changes, and at every
        // launch. The widget also asks again after a while, so one missed reload (for example
        // right after an update) heals by itself instead of leaving it stale (0.65).
        let entry = current()
        completion(Timeline(entries: [entry], policy: .after(WidgetSnapshot.nextRefresh(after: entry.date))))
    }

    private func current() -> NowShowingEntry {
        let snapshot = WidgetSnapshot.read(from: WidgetShared.defaults)
        // No picture without a title: an unknown or missing snapshot shows "Open Aether".
        let image = snapshot.title == nil ? nil : WidgetShared.thumbnailURL.flatMap { NSImage(contentsOf: $0) }
        return NowShowingEntry(date: Date(), title: snapshot.title, paused: snapshot.paused,
                               animated: snapshot.animated, image: image)
    }
}

struct WidgetNextWallpaperIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Wallpaper"
    static var description = IntentDescription("Shows the next wallpaper in Aether Engine.")

    func perform() async throws -> some IntentResult {
        await WidgetShared.postAndWait("com.bahja90.aether.widget.next")
        return .result()
    }
}

struct WidgetTogglePauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause or Resume Animation"
    static var description = IntentDescription("Pauses or resumes Aether Engine's animated wallpapers.")

    func perform() async throws -> some IntentResult {
        await WidgetShared.postAndWait("com.bahja90.aether.widget.pause")
        return .result()
    }
}

struct NowShowingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NowShowingEntry

    var body: some View {
        // The picture is the widget's background and macOS may not remove it (see
        // `containerBackgroundRemovable(false)` below). When an app is in front, macOS draws desktop
        // widgets in its dimmed style: it removed a removable background (the widget went black,
        // 0.64), and a picture drawn as content was tinted into one solid shape that also hid the
        // white text, so the widget looked blank grey (0.65.2, both displays). Apple's guidance for a
        // photo that fills the widget is a non-removable background, with full colour for media art.
        details
            .containerBackground(for: .widget) { background }
    }

    /// The artwork, or Aether's gradient when nothing is showing.
    ///
    /// The picture fills whatever size the widget is and never sets that size itself. Before
    /// 0.64.14 a scaled-to-fill picture made the stack as wide (or tall) as the picture, so the
    /// text and buttons were laid out past the widget's edges: "Neon Getaway" showed as
    /// "etaway", "Resume" as "ume", and "Paused" sat on top of the artwork at the top edge.
    private var background: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.36, green: 0.26, blue: 0.85), Color(red: 0.89, green: 0.42, blue: 1.0)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if let image = entry.image {
                Color.clear
                    .overlay { artwork(image) }
                    .clipped()
                    .accessibilityHidden(true)
                // Darker at the top and the bottom, where the status and the title sit.
                LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0),
                                       .init(color: .clear, location: 0.3),
                                       .init(color: .clear, location: 0.45),
                                       .init(color: .black.opacity(0.7), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    /// The wallpaper is media art (like an album cover), so it keeps its colours in the dimmed style.
    @ViewBuilder private func artwork(_ image: NSImage) -> some View {
        if #available(macOS 15.0, *) {
            Image(nsImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
        } else {
            Image(nsImage: image).resizable().scaledToFill()
        }
    }

    /// The title is the person's or an artist's text: shown as it is, never read as formatting.
    private var titleText: Text {
        if let title = entry.title { return Text(verbatim: title) }
        return Text("Open Aether to choose a wallpaper")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            // A small dark pill keeps the status readable over any artwork, and it stays on one line.
            HStack(spacing: 5) {
                Circle().fill(entry.paused ? Color.white.opacity(0.6) : Color.green).frame(width: 7, height: 7)
                Text(LocalizedStringKey(entry.title == nil ? "Not running" : (entry.paused ? "Paused" : "Now showing")))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.35), in: Capsule())
            Spacer(minLength: 0)
            titleText
                .font(family == .systemSmall ? .headline : .title3.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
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
                .controlSize(family == .systemLarge ? .regular : .small)
                .lineLimit(1)
            }
        }
        .padding(14)
        // Exactly the widget's size: the text wraps and the buttons stay inside its edges.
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
        // The wallpaper fills the widget: macOS keeps it when it dims desktop widgets (0.65.3).
        .containerBackgroundRemovable(false)
    }
}

@main
struct AetherWidgetBundle: WidgetBundle {
    var body: some Widget {
        NowShowingWidget()
    }
}
