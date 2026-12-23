import SwiftUI

/// An explicit button, separate from opening the preview/details.
struct WallpaperDownloadButton: View {
    let wallpaper: Wallpaper
    var displayID: String? = nil
    var scalingMode: WallpaperScalingMode = .fill
    var crop: CropPosition? = nil
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var task: Task<Void, Never>?
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }
    private var downloading: Bool { library.downloadingID == wallpaper.id }
    private var ready: Bool { current.playableURL != nil }
    private var targetDisplay: DisplayProfile? {
        if let displayID { return displays.displays.first { $0.id == displayID } }
        return displays.displays.first
    }

    var body: some View {
        Button {
            if ready, let display = targetDisplay {
                engine.apply(current, to: display, scalingMode: scalingMode, displayManager: displays, cropPosition: crop, byUser: true)
            } else if task == nil {
                task = Task { _ = await library.downloadWallpaper(current); task = nil }
            }
        } label: {
            Group {
                if downloading {
                    ProgressView(value: library.downloadProgress)
                        .progressViewStyle(.circular).controlSize(.small)
                } else {
                    // "Apply" is a desktop, not a play symbol: on a still it read as a video badge (#45).
                    Image(systemName: ready ? "desktopcomputer" : "arrow.down")
                        .contentTransition(.identity)
                }
            }
            .frame(width: 30, height: 30)
            .background(.regularMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(downloading || (!ready && library.downloadingID != nil) || (ready && targetDisplay == nil))
        .help(ready ? "Downloaded · Apply to \(targetDisplay?.name ?? "display")" : "Download wallpaper for offline use")
        .accessibilityLabel(downloading ? "Downloading \(Int(library.downloadProgress * 100)) percent" : ready ? "Apply \(wallpaper.title)" : "Download \(wallpaper.title)")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: ready)
    }
}

struct PlaybackSpeedControl: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }
    var body: some View {
        GroupBox("Playback Speed") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Speed", value: String(format: "%.2f×", current.effectivePlaybackRate))
                AetherSlider("Playback speed", value: Binding(get: { Double(current.effectivePlaybackRate) }, set: {
                    library.setPlaybackRate(Float($0), for: current)
                    engine.setPlaybackRate(Float($0), for: current.id)
                }), in: 0.5...2, step: 0.05)
                .accessibilityLabel("Playback speed")
                .accessibilityValue(String(format: "%.2f times", current.effectivePlaybackRate))
                HStack {
                    Text("0.5×")
                    Spacer()
                    Button("Reset to 1×") {
                        library.setPlaybackRate(1, for: current)
                        engine.setPlaybackRate(1, for: current.id)
                    }
                    Spacer()
                    Text("2×")
                }
                Text("Uses the video’s original frames. Slower playback can look less fluid with low-frame-rate sources.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.top, 4)
        }
    }
}

struct WallpaperTagsEditor: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var draft = ""
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }
    var body: some View {
        GroupBox("Tags · up to 5") {
            VStack(alignment: .leading, spacing: 8) {
                if !current.displayTags.isEmpty {
                    Text(current.displayTags.map { "#\($0)" }.joined(separator: "  "))
                        .font(.caption).textSelection(.enabled)
                }
                TextField("Tags, separated by commas", text: $draft)
                    .onSubmit { save() }
                HStack {
                    Text("\(current.displayTags.count)/5 · Searchable in your library")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Save Tags") { save() }
                }
            }.padding(.top, 4)
        }
        .onAppear { draft = current.displayTags.joined(separator: ", ") }
        .onChange(of: wallpaper.id) { _, _ in draft = current.displayTags.joined(separator: ", ") }
    }
    private func save() {
        library.setTags(draft.components(separatedBy: ","), for: current)
        draft = current.displayTags.joined(separator: ", ")
    }
}

struct FooterPurchaseButton: View {
    @ObservedObject private var store = PurchaseStore.shared
    @State private var showMessage = false
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack {
                Button {
                    Task {
                        if store.product == nil { await store.loadProduct() }
                        if store.product != nil { await store.purchase() }
                        showMessage = store.message != nil
                    }
                } label: {
                    if store.isWatermarkRemoved {
                        Label("Thank You for Your Support", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else if store.isBusy {
                        HStack { ProgressView().controlSize(.small); Text("Processing…") }
                    } else {
                        if let product = store.product { Text("Support This Art · \(product.displayPrice)") } else { Text("Support This Art") }
                    }
                }
                .disabled(store.isBusy || store.isWatermarkRemoved)
                .help("One-time purchase to remove the watermark from Aether wallpapers")
                Button("Restore Purchases") {
                    Task { await store.restore(); showMessage = store.message != nil }
                }
                .disabled(store.isBusy)
                .controlSize(.small)
            }
            if !store.isWatermarkRemoved {
                Text("One-time purchase · No subscription")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .task { await store.start() }
        .alert("Support This Art", isPresented: $showMessage) {
            Button("OK", role: .cancel) { }
        } message: { Text(store.message ?? "") }
    }
}

struct WallpaperRatingSummary: View {
    let wallpaper: Wallpaper
    var compact = false
    @ObservedObject private var community = CommunityStore.shared
    var body: some View {
        if wallpaper.remoteAsset != nil {
            Group {
                if let summary = community.summaries[wallpaper.id] {
                    Label(compact ? String(format: "%.1f (%d)", summary.average, summary.count)
                                  : String(format: "%.1f · %d ratings", summary.average, summary.count), systemImage: "star.fill")
                        .accessibilityLabel(String(format: "%.1f out of 5 stars, %d ratings", summary.average, summary.count))
                        .foregroundStyle(.secondary)
                } else { Label(community.hasLoaded ? "Not rated" : (compact ? "Unavailable" : "Ratings unavailable"), systemImage: "star").foregroundStyle(.secondary) }
            }
            .font(.caption)
            .task { await community.refresh() }
        }
    }
}

/// Compact rating shown right under Apply: the average and your own five stars.
struct WallpaperQuickRating: View {
    let wallpaper: Wallpaper
    @ObservedObject private var community = CommunityStore.shared

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { stars in
                    Button { Task { await community.rate(wallpaper, stars: stars) } } label: {
                        Image(systemName: stars <= (community.ownRatings[wallpaper.id.uuidString] ?? 0) ? "star.fill" : "star")
                            .foregroundStyle(.yellow)
                    }
                    .buttonStyle(.plain)
                    .help("Rate \(stars) out of 5 stars")
                    .accessibilityLabel("Rate \(stars) out of 5 stars")
                    .disabled(community.busy)
                }
            }
            Text((community.ownRatings[wallpaper.id.uuidString] ?? 0) > 0 ? "Your rating" : "Rate this wallpaper")
                .font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            WallpaperRatingSummary(wallpaper: wallpaper, compact: true)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize()
        }
    }
}

struct WallpaperCommunityControls: View {
    let wallpaper: Wallpaper
    /// The stars sit under Apply in the details panel; the Details tab keeps Report and the privacy note.
    var includesRating = true
    @ObservedObject private var community = CommunityStore.shared
    @State private var showingReport = false
    @State private var reason = "Broken playback"
    @State private var details = ""
    private let reasons = ["Broken playback", "Wrong category or tags", "Inappropriate content", "Copyright or ownership", "Other"]
    var body: some View {
        if wallpaper.remoteAsset != nil {
            GroupBox("Community") {
                VStack(alignment: .leading, spacing: 12) {
                    if includesRating { WallpaperRatingSummary(wallpaper: wallpaper) }
                    HStack {
                        if includesRating { ForEach(1...5, id: \.self) { stars in
                            Button { Task { await community.rate(wallpaper, stars: stars) } } label: {
                                Image(systemName: stars <= (community.ownRatings[wallpaper.id.uuidString] ?? 0) ? "star.fill" : "star")
                                    .foregroundStyle(.yellow)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Rate \(stars) out of 5 stars")
                            .disabled(community.busy)
                        } }
                        if includesRating { Spacer() }
                        Button("Report a Problem…") { showingReport = true }
                            .buttonStyle(SoftButtonStyle())
                        if !includesRating { Spacer(minLength: 0) }
                    }
                    Text("Ratings and reports are sent to Aether with a random installation identifier. No account is required.")
                        .font(.caption).foregroundStyle(.secondary)
                    if let message = community.message { Text(message).font(.caption).accessibilityAddTraits(.updatesFrequently) }
                }.padding(.top, 4)
            }
            .sheet(isPresented: $showingReport) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Report Wallpaper").font(.title2.bold())
                    Text(wallpaper.title).foregroundStyle(.secondary)
                    // The reason is sent in English; only its label is translated.
                    Picker("Reason", selection: $reason) { ForEach(reasons, id: \.self) { Text(LocalizedStringKey($0)) } }
                    TextField("Additional details (optional, up to 1,000 characters)", text: $details, axis: .vertical)
                        .lineLimit(4...7)
                        .onChange(of: details) { _, value in if value.count > 1000 { details = String(value.prefix(1000)) } }
                    Text("Do not include passwords or personal information. Reports are visible only to Aether’s administrator.")
                        .font(.caption).foregroundStyle(.secondary)
                    if let message = community.message { Text(message).font(.caption) }
                    HStack {
                        Button("Cancel") { showingReport = false }
                        Spacer()
                        Button {
                            Task { if await community.report(wallpaper, reason: reason, details: details) { showingReport = false; details = "" } }
                        } label: {
                            if community.busy { Text("Sending…") } else { Text("Send Report") }
                        }
                        .buttonStyle(RibbonButtonStyle(compact: true)).disabled(community.busy)
                    }
                }.padding(24).frame(width: 460).tint(AetherTheme.violet)
            }
        }
    }
}

/// The consent for the artists' download count, in the welcome and in Settings (0.66.1).
struct DownloadCountControl: View {
    @ObservedObject private var community = CommunityStore.shared
    private let isOn: Binding<Bool>?

    /// Without a binding the switch changes the stored choice at once.
    init(isOn: Binding<Bool>? = nil) { self.isOn = isOn }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Count my downloads for artists", isOn: isOn ?? $community.countsDownloads)
                .toggleStyle(AuroraToggleStyle())
            Text("When an Aether wallpaper finishes downloading, Aether tells its server which wallpaper it was, so artists can see how often their work is used. Only the wallpaper is sent, never an identifier for you or your Mac.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct CommunityPrivacyControls: View {
    @ObservedObject private var community = CommunityStore.shared
    var body: some View {
        DownloadCountControl()
        Toggle("Share usage statistics", isOn: $community.analyticsEnabled)
            .toggleStyle(AuroraToggleStyle())
            .onChange(of: community.analyticsEnabled) { _, enabled in if enabled { Task { await community.recordActiveDay() } } }
        Text("Off by default. When enabled, Aether receives a random installation identifier, active days and completed wallpaper downloads. No local filenames, wallpaper images or audio are sent. This helps measure downloads and return visits.")
            .font(.caption).foregroundStyle(.secondary)
        Link("Privacy Policy", destination: AetherLinks.privacyPolicy).aetherLink()
        Button("Delete My Community Data") { Task { await community.deleteParticipation() } }
            .disabled(community.busy)
        if let message = community.message { Text(message).font(.caption).foregroundStyle(.secondary) }
    }
}

