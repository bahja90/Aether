import AppKit
import AVFoundation
import CoreImage
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class WallpaperLibrary: ObservableObject {
    @Published private(set) var wallpapers: [Wallpaper] = [] { didSet { revision &+= 1 } }
    /// Changes with every change to `wallpapers`, so views can tell cheaply whether to filter again.
    private(set) var revision = 0
    @Published var selection: Wallpaper?
    /// The wallpaper the pointer rests on (its card plays, the window takes its colors). Kept in
    /// its own small object since 0.65 (#49): it changes on every hover and when scrolling starts,
    /// and as a library property each change redrew the whole gallery, its rows and the sidebar.
    let previewFocus = PreviewFocus()
    var previewedWallpaper: Wallpaper? {
        get { previewFocus.wallpaper }
        set { if previewFocus.wallpaper != newValue { previewFocus.wallpaper = newValue } }
    }
    @Published var presentImporter = false
    @Published var searchText = ""
    @Published var importError: String?
    @Published private(set) var isImporting = false
    @Published private(set) var importingName: String?
    @Published var operationError: String?
    /// A friendly note (not an error), such as "already in your library".
    @Published var notice: String?
    /// Opens the full-size preview (space bar on a card).
    @Published var quickLook: Wallpaper?
    /// Selecting several wallpapers for one action; nil when not selecting.
    @Published var multiSelection: Set<UUID>? {
        didSet { if multiSelection == nil { selectionAnchor = nil } }
    }
    /// The order of the wallpapers on screen, for Shift-click ranges while selecting.
    var selectionOrder: [UUID] = []
    private var selectionAnchor: UUID?

    /// Click on a card while selecting: toggles it, or with Shift adds everything between the last click and this one.
    func toggleSelection(_ id: UUID, extendingRange: Bool) {
        guard let picked = multiSelection else { return }
        multiSelection = Self.selection(after: id, in: picked, order: selectionOrder,
                                        anchor: extendingRange ? selectionAnchor : nil)
        selectionAnchor = id
    }

    nonisolated static func selection(after id: UUID, in picked: Set<UUID>, order: [UUID], anchor: UUID?) -> Set<UUID> {
        var result = picked
        if let anchor, let from = order.firstIndex(of: anchor), let to = order.firstIndex(of: id) {
            result.formUnion(order[min(from, to)...max(from, to)])
        } else if result.contains(id) {
            result.remove(id)
        } else {
            result.insert(id)
        }
        return result
    }

    @Published private(set) var isRefreshingCatalog = false
    /// A short note shown in Discover only when new wallpapers could not be loaded; nil otherwise.
    @Published private(set) var catalogProblem: String?
    @Published private(set) var downloadingID: UUID?
    @Published private(set) var downloadProgress: Double = 0
    /// Waiting downloads, oldest first; the running one is `downloadingID`.
    @Published private(set) var downloadQueue: [UUID] = []
    /// Asks the main window to show a section (e.g. an author's page from wallpaper details).
    @Published var navigationRequest: SidebarSection?
    /// Catalog wallpapers that appeared in the latest refresh (for notifications).
    @Published private(set) var newlyArrived: [Wallpaper] = []
    @Published private(set) var isDownloadQueuePaused = false
    @Published private(set) var finishedDownloads: [UUID] = []
    @Published private(set) var failedDownloads: [UUID: String] = [:]
    private var queueWorker: Task<Void, Never>?
    private var runningDownload: Task<Wallpaper?, Never>?
    private let downloadDatesKey = "Aether.CatalogDownloadDates.v1"

    @Published private(set) var viewedCatalogIDs: Set<UUID> = []
    @Published private(set) var firstSeenCatalogDates: [String: Date] = [:]

    func isNew(_ wallpaper: Wallpaper) -> Bool {
        wallpaper.remoteAsset != nil && !viewedCatalogIDs.contains(wallpaper.id)
    }

    var recentCatalog: [Wallpaper] {
        wallpapers.filter { $0.remoteAsset != nil }.sorted {
            let left = firstSeenCatalogDates[$0.id.uuidString] ?? .distantPast
            let right = firstSeenCatalogDates[$1.id.uuidString] ?? .distantPast
            return left == right ? $0.title.localizedStandardCompare($1.title) == .orderedAscending : left > right
        }
    }

    private func registerCatalogEntries(now: Date = Date()) {
        for item in wallpapers where item.remoteAsset != nil && firstSeenCatalogDates[item.id.uuidString] == nil {
            firstSeenCatalogDates[item.id.uuidString] = now
        }
    }

    private var protectedCache: ProtectedCatalogCache {
        ProtectedCatalogCache(root: stateURL.deletingLastPathComponent(), keys: catalogKeys)
    }
    private let catalogKeys: any CatalogKeyStore
    /// Downloaded catalog wallpapers whose protected copy is opened after launch (#37), with the
    /// record saved for each, so a save in the meantime keeps them.
    private var unopenedDownloads: [UUID: Wallpaper] = [:]

    /// Downloaded catalog wallpapers that `openDownloadedWallpapers()` has not opened yet.
    var hasUnopenedDownloads: Bool { !unopenedDownloads.isEmpty }

    /// Opens downloaded catalog wallpapers. Decrypting them needs the catalog key from the keychain,
    /// so it runs off the main thread after launch instead of in `init` (#37): a keychain prompt or
    /// a slow keychain can no longer hold up the window or the desktop. A wallpaper that can't be
    /// opened keeps its record and encrypted copy and is tried again on the next launch.
    func openDownloadedWallpapers() async {
        let cache = protectedCache
        let owner = try? catalogFolder().resolvingSymlinksInPath()
        for (id, record) in unopenedDownloads.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            guard let published = record.remoteAsset else { unopenedDownloads[id] = nil; continue }
            // The clean file first: whoever has it bought it, and until Apple's records were read
            // the watermark is drawn over it. `matchCopies` then puts the right version in place.
            let asset = [published.cleanVersion, published].compactMap { $0 }.first(where: cache.contains) ?? published
            let legacyCopy = record.sourceURL
            do {
                let url = try await Task.detached(priority: .userInitiated) { () throws -> URL in
                    if cache.contains(asset) { return try cache.materialize(asset) }
                    // Migrate only Aether-owned legacy catalog copies, never personal files.
                    guard let old = legacyCopy, let owner, FileManager.default.fileExists(atPath: old.path),
                          old.resolvingSymlinksInPath().deletingLastPathComponent() == owner else {
                        throw CocoaError(.fileNoSuchFile)
                    }
                    let stored = try cache.store(old, asset: asset)
                    try FileManager.default.removeItem(at: old)
                    return stored
                }.value
                unopenedDownloads[id] = nil
                if let current = wallpaper(id: id),
                   let marked = current.remoteAsset?.hasBurnedInMark(inFileWithHash: asset.sha256) {
                    if current.sourceURL == nil { update(id: id) { $0.sourceURL = url; $0.hasBurnedInMark = marked } }
                    else { try? FileManager.default.removeItem(at: url); save() }
                } else {
                    // Removed from the catalog meanwhile; the next save drops it, as before 0.65.
                    try? FileManager.default.removeItem(at: url)
                    save()
                }
            } catch {
                operationError = "A downloaded wallpaper could not be opened: \(error.localizedDescription). Its protected copy was kept; retry the download."
            }
        }
    }

    /// Looks for exact copies of Aether wallpapers among the imports: files imported before this
    /// check existed, or whose record in Library.json was edited or lost. They count as Aether
    /// wallpapers (watermark until Support This Art). The file and everything else about it stays
    /// as it is, and a file that is not a copy counts as the person's own again.
    /// Returns the wallpapers whose state changed.
    func recheckCatalogCopies() async -> Set<UUID> {
        let assets = CatalogArtMatcher.assets(in: wallpapers)
        let files = wallpapers.compactMap { item -> CatalogArtMatcher.Candidate? in
            guard item.remoteAsset == nil, item.contentOrigin != .downloadedPack, let url = item.sourceURL else { return nil }
            return .init(id: item.id, url: url)
        }
        guard !files.isEmpty, !assets.isEmpty else { return [] }
        let result = await Task.detached(priority: .utility) { CatalogArtMatcher.check(files, among: assets) }.value
        var changed: Set<UUID> = []
        for file in files {
            guard let item = wallpaper(id: file.id), item.remoteAsset == nil, item.sourceURL == file.url else { continue }
            if let original = result.copies[file.id],
               !item.requiresWatermark || item.hasBurnedInMark != original.hasBurnedInMark {
                let artist = wallpaper(id: original.id)?.author
                update(id: file.id) {
                    $0.contentOrigin = .catalog
                    $0.hasBurnedInMark = original.hasBurnedInMark
                    if ($0.author ?? "").isEmpty { $0.author = artist }
                }
                changed.insert(file.id)
            } else if result.ownFiles.contains(file.id), item.contentOrigin == .catalog {
                update(id: file.id) { $0.contentOrigin = .personal; $0.hasBurnedInMark = false }
                changed.insert(file.id)
            }
        }
        return changed
    }

    /// Removes this session's decrypted playback copies (when Aether quits).
    func finishProtectedSession() { protectedCache.finishSession() }

    private var catalogCacheURL: URL { stateURL.deletingLastPathComponent().appendingPathComponent("Catalog-cache.json") }

    /// Returns false when the check failed (no network, server error), so the caller can try
    /// again soon. A check already running or a cancelled one counts as fine.
    @discardableResult
    func refreshCatalog() async -> Bool {
        guard !isRefreshingCatalog else { return true }
        isRefreshingCatalog = true
        defer { isRefreshingCatalog = false }
        do {
            let (_, data) = try await RemoteWallpaperCatalog.fetch()
            try acceptCatalog(data)
            return true
        } catch is CancellationError {
            return true
        } catch {
            catalogProblem = String(localized: "Can’t check for new wallpapers right now. Everything you have still works.")
            return false
        }
    }

    /// Validate completely before changing either the on-disk cache or visible library.
    func acceptCatalog(_ data: Data) throws {
        let manifest = try RemoteWallpaperCatalog.decode(data)
        let personalIDs = Set(wallpapers.filter { $0.remoteAsset == nil && $0.sourceURL != nil }.map(\.id))
        guard !manifest.wallpapers.contains(where: { personalIDs.contains($0.id) }) else {
            throw RemoteWallpaperCatalog.Failure.invalidCatalog
        }
        try data.write(to: catalogCacheURL, options: .atomic)
        let known = Set(firstSeenCatalogDates.keys)
        mergeCatalog(manifest.wallpapers)
        // Only report arrivals after the first catalog this Mac has seen.
        newlyArrived = known.isEmpty ? [] : manifest.wallpapers.filter { !known.contains($0.id.uuidString) }
        catalogProblem = nil
        registerCatalogEntries()
        save()
    }

    /// Publisher tags bundled in this release fill legacy tagless manifests only for identical assets.
    private func publisherMetadata(_ items: [Wallpaper]) -> [Wallpaper] {
        guard let url = AppResources.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url), let bundled = try? RemoteWallpaperCatalog.decode(data) else { return items }
        let known = Dictionary(uniqueKeysWithValues: bundled.wallpapers.map { ($0.id, $0) })
        return items.map { item in
            var result = item
            if result.tags == nil, let original = known[item.id],
               let bundledFile = original.remoteAsset?.sha256,
               item.remoteAsset?.hasBurnedInMark(inFileWithHash: bundledFile) != nil {
                result.tags = original.tags
            }
            return result
        }
    }

    /// Keep personal media and local edits, but never retain removed catalog entries in Discover.
    private func mergeCatalog(_ catalog: [Wallpaper]) {
        let previous = Dictionary(uniqueKeysWithValues: wallpapers.map { ($0.id, $0) })
        let personal = wallpapers.filter { $0.remoteAsset == nil && $0.sourceURL != nil }
        let merged = publisherMetadata(catalog).map { item -> Wallpaper in
            guard let old = previous[item.id] else { return item }
            var item = item
            item.isFavorite = old.isFavorite
            item.playbackRate = old.effectivePlaybackRate
            item.sceneEffect = old.sceneEffect; item.sceneLayers = old.sceneLayers; item.colorLook = old.colorLook
            item.cropPosition = old.cropPosition; item.loopStart = old.loopStart; item.loopEnd = old.loopEnd
            // The downloaded file stays when it is either version of the entry: a catalog that moves
            // to watermarked copies must not throw away what is already on this Mac.
            if let hash = old.downloadedFileHash, let marked = item.remoteAsset?.hasBurnedInMark(inFileWithHash: hash),
               let url = old.sourceURL, FileManager.default.fileExists(atPath: url.path) {
                item.sourceURL = url; item.hasBurnedInMark = marked
            }
            return item
        }
        wallpapers = personal + merged
        if let id = selection?.id { selection = wallpaper(id: id) }
        if let id = previewedWallpaper?.id { previewedWallpaper = wallpaper(id: id) ?? wallpapers.first }
    }

    /// True when the shown download progress moves to another whole percent (or finishes).
    nonisolated static func progressStepChanged(from old: Double, to new: Double) -> Bool {
        new >= 1 || new < old || Int(new * 100) != Int(old * 100)
    }

    @discardableResult
    func downloadWallpaper(_ wallpaper: Wallpaper) async -> Wallpaper? {
        guard let asset = wallpaper.remoteAsset else { return wallpaper }
        guard downloadingID == nil else { return nil }
        downloadingID = wallpaper.id; downloadProgress = 0
        defer { downloadingID = nil; downloadProgress = 0 }
        do {
            let report: @Sendable (Double) async -> Void = { [self] progress in
                // Whole percents only: every change redraws the gallery, so a stream of tiny
                // steps made scrolling stutter during downloads (0.65, #49).
                await MainActor.run {
                    if Self.progressStepChanged(from: self.downloadProgress, to: progress) { self.downloadProgress = progress }
                }
            }
            let wantsClean = asset.clean != nil && signedPurchase() != nil
            var clean = wantsClean
            let playbackURL: URL
            do { playbackURL = try await openCopy(of: wallpaper, clean: clean, progress: report) }
            catch let error where clean && !(error is CancellationError) && !Task.isCancelled {
                // Aether's server can't be reached or refused: the wallpaper still works, with its
                // watermark, and `matchCopies` replaces it later.
                clean = false
                playbackURL = try await openCopy(of: wallpaper, clean: false, progress: report)
            }
            guard !Task.isCancelled, let current = self.wallpaper(id: wallpaper.id), current.remoteAsset == asset else {
                try? FileManager.default.removeItem(at: playbackURL)
                return nil
            }
            update(id: wallpaper.id) {
                $0.sourceURL = playbackURL; $0.contentOrigin = .catalog
                $0.hasBurnedInMark = asset.clean != nil && !clean
            }
            if wantsClean, !clean { cleanCopyMissing?() }
            Task { await countDownload(wallpaper.id) }
            markDownloaded(wallpaper.id)
            return self.wallpaper(id: wallpaper.id)
        } catch is CancellationError { return nil }
        catch {
            if !Task.isCancelled { operationError = error.localizedDescription }
            return nil
        }
    }

    // MARK: With or without the watermark (0.66)

    /// The purchase Apple signed, or nil without Support This Art. Tests replace these three.
    var signedPurchase: () -> String? = { PurchaseStore.shared.signedPurchase }
    var downloadClean: (RemoteWallpaperAsset, UUID, String, URL, @escaping @Sendable (Double) async -> Void) async throws -> URL
        = { try await CleanFileService.shared.download($0, wallpaperID: $1, purchase: $2, to: $3, progress: $4) }
    /// Adds one to the public download count on the website.
    var countDownload: (UUID) async -> Void = { await CommunityStore.shared.recordDownload($0) }
    /// Called when a supporter's download fell back to the watermarked copy.
    var cleanCopyMissing: (() -> Void)?

    /// One version of a catalog wallpaper as a checked file for playback: from the protected cache,
    /// or downloaded into it. The original only comes from Aether's server.
    private func openCopy(of wallpaper: Wallpaper, clean: Bool,
                          progress: @escaping @Sendable (Double) async -> Void = { _ in }) async throws -> URL {
        guard let asset = clean ? wallpaper.remoteAsset?.cleanVersion : wallpaper.remoteAsset else {
            throw RemoteWallpaperCatalog.Failure.invalidCatalog
        }
        let cache = protectedCache
        let url: URL
        if cache.contains(asset) {
            url = try await Task.detached { try cache.materialize(asset) }.value
        } else {
            let folder = try catalogFolder()
            let file: URL
            if clean {
                guard let purchase = signedPurchase() else { throw CleanFileService.Failure.refused }
                file = try await downloadClean(asset, wallpaper.id, purchase, folder, progress)
            } else {
                file = try await RemoteWallpaperCatalog.download(asset, to: folder, progress: progress)
            }
            defer { try? FileManager.default.removeItem(at: file) }
            url = try await Task.detached(priority: .userInitiated) { try cache.store(file, asset: asset) }.value
        }
        do {
            var candidate = wallpaper; candidate.sourceURL = url
            var playable = url
            if candidate.kind == .animated {
                playable = try await VideoCompatibility.prepare(candidate, in: url.deletingLastPathComponent())
                if playable != url { try? FileManager.default.removeItem(at: url) }
            } else { _ = try await WallpaperAssetInspector.inspect(candidate) }
            do { try Task.checkCancellation() }
            catch { try? FileManager.default.removeItem(at: playable); throw error }
            return playable
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    enum CopyMatch { case done, tryAgainSoon, tryAgainLater }

    /// True when a downloaded wallpaper is not the version this person should have.
    func needsCopyMatch(isSupporter: Bool) -> Bool {
        wallpapers.contains { $0.needsOtherCopy(isSupporter: isSupporter) }
    }

    /// Gives every downloaded Aether wallpaper the version that fits the purchase: the original for
    /// supporters, the copy with the watermark for everyone else (after a refund). `first` are the
    /// wallpapers on a display. Until a version has arrived the old one keeps playing, and the
    /// watermark is drawn over an original that is no longer paid for.
    func matchCopies(isSupporter: Bool, first: Set<UUID> = [], fileChanged: (UUID) -> Void) async -> CopyMatch {
        let waiting = wallpapers.filter { $0.needsOtherCopy(isSupporter: isSupporter) }.map(\.id)
        var result = CopyMatch.done
        for id in waiting.filter(first.contains) + waiting.filter({ !first.contains($0) }) {
            guard !Task.isCancelled else { return .done }
            guard let item = wallpaper(id: id), item.needsOtherCopy(isSupporter: isSupporter), downloadingID != id,
                  let asset = item.remoteAsset, let oldURL = item.sourceURL, let oldHash = item.downloadedFileHash else { continue }
            do {
                let url = try await openCopy(of: item, clean: isSupporter)
                guard !Task.isCancelled, let current = wallpaper(id: id),
                      current.remoteAsset == asset, current.sourceURL == oldURL else {
                    try? FileManager.default.removeItem(at: url)
                    continue
                }
                update(id: id) { $0.sourceURL = url; $0.hasBurnedInMark = !isSupporter }
                forgetCached(oldHash, of: asset)
                fileChanged(id)
                // A display may still be fading from the old file.
                Task {
                    try? await Task.sleep(for: .seconds(30))
                    try? FileManager.default.removeItem(at: oldURL)
                }
            } catch is CancellationError {
                return .done
            } catch CleanFileService.Failure.refused {
                return .tryAgainLater
            } catch {
                // One bad file must not hold up the others, but an unreachable server ends the round.
                result = .tryAgainSoon
                if error is CleanFileService.Failure || error is URLError { return result }
            }
        }
        // Something downloaded or changed meanwhile gets another round.
        return needsCopyMatch(isSupporter: isSupporter) ? .tryAgainSoon : result
    }

    /// Removes one version from the protected cache unless another wallpaper still uses that file.
    private func forgetCached(_ hash: String, of asset: RemoteWallpaperAsset) {
        guard !wallpapers.contains(where: { $0.downloadedFileHash?.lowercased() == hash.lowercased() }) else { return }
        for version in [asset, asset.cleanVersion].compactMap({ $0 }) where version.sha256.lowercased() == hash.lowercased() {
            try? protectedCache.remove(version)
        }
    }

    // MARK: Download queue

    var hasDownloadActivity: Bool { downloadingID != nil || !downloadQueue.isEmpty }

    /// Queues catalog wallpapers that are not downloaded yet; they download one after another.
    func enqueueDownloads(_ items: [Wallpaper]) {
        let fresh = items.filter { $0.remoteAsset != nil && $0.playableURL == nil
            && $0.id != downloadingID && !downloadQueue.contains($0.id) }.map(\.id)
        guard !fresh.isEmpty else { return }
        downloadQueue.append(contentsOf: fresh)
        for id in fresh { failedDownloads[id] = nil }
        startQueueIfNeeded()
    }

    func cancelDownload(_ id: UUID) {
        if downloadingID == id, queueWorker != nil { runningDownload?.cancel() }
        downloadQueue.removeAll { $0 == id }
    }

    func cancelAllDownloads() {
        downloadQueue.removeAll()
        if queueWorker != nil { runningDownload?.cancel() }
    }

    /// Stops after cancelling the running download, which goes back to the front of the queue.
    func pauseDownloads() {
        guard !isDownloadQueuePaused else { return }
        isDownloadQueuePaused = true
        if let current = downloadingID, queueWorker != nil {
            downloadQueue.insert(current, at: 0)
            runningDownload?.cancel()
        }
    }

    func resumeDownloads() {
        isDownloadQueuePaused = false
        startQueueIfNeeded()
    }

    func clearFinishedDownloads() { finishedDownloads.removeAll(); failedDownloads.removeAll() }

    private func startQueueIfNeeded() {
        guard queueWorker == nil, !isDownloadQueuePaused, !downloadQueue.isEmpty else { return }
        queueWorker = Task { [weak self] in
            var completedInRun = 0
            while let self, !self.isDownloadQueuePaused, !self.downloadQueue.isEmpty {
                // A single download started from the detail view runs first.
                while self.downloadingID != nil { try? await Task.sleep(for: .milliseconds(300)) }
                guard !self.isDownloadQueuePaused, !self.downloadQueue.isEmpty else { break }
                let id = self.downloadQueue.removeFirst()
                guard let item = self.wallpaper(id: id), item.playableURL == nil else { continue }
                self.operationError = nil
                let task = Task { await self.downloadWallpaper(item) }
                self.runningDownload = task
                let result = await task.value
                self.runningDownload = nil
                if result?.playableURL != nil {
                    completedInRun += 1
                    self.finishedDownloads.insert(id, at: 0)
                    if self.finishedDownloads.count > 50 { self.finishedDownloads.removeLast() }
                } else if !task.isCancelled, let message = self.operationError {
                    self.failedDownloads[id] = message
                }
            }
            self?.queueWorker = nil
            if let self, self.downloadQueue.isEmpty, !self.isDownloadQueuePaused {
                NotificationService.shared.announceDownloadsFinished(count: completedInRun)
            }
        }
    }

    // MARK: Storage cleanup

    private func downloadDates() -> [String: Date] {
        (UserDefaults.standard.dictionary(forKey: downloadDatesKey) as? [String: Date]) ?? [:]
    }

    private func markDownloaded(_ id: UUID, at date: Date = Date()) {
        var dates = downloadDates(); dates[id.uuidString] = date
        UserDefaults.standard.set(dates, forKey: downloadDatesKey)
    }

    /// Catalog downloads that can be removed safely: re-downloadable, not shown now, not a favourite
    /// and not used recently. Personal imports are never included.
    func unusedCatalogDownloads(applied: Set<UUID>, lastUsed: [UUID: Date], olderThanDays days: Int,
                                now: Date = Date()) -> [Wallpaper] {
        var dates = downloadDates(); var changed = false
        for item in wallpapers where item.remoteAsset != nil && item.sourceURL != nil && dates[item.id.uuidString] == nil {
            dates[item.id.uuidString] = now; changed = true // first seen: keep for a full period
        }
        if changed { UserDefaults.standard.set(dates, forKey: downloadDatesKey) }
        return StorageCleanup.candidates(wallpapers, applied: applied, lastUsed: lastUsed,
                                         downloadedAt: dates, olderThanDays: days, now: now)
    }

    @discardableResult
    func removeDownloads(_ items: [Wallpaper]) -> Int {
        var removed = 0
        for item in items where item.remoteAsset != nil {
            if (try? delete(item)) != nil { removed += 1 }
        }
        return removed
    }

    /// Partial downloads are kept so they can resume; forget ones untouched for a week.
    func removeStalePartialDownloads(olderThanDays days: Int = 7, now: Date = Date()) {
        guard let folder = try? catalogFolder(),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for file in files where file.pathExtension == "partial" {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? now
            if now.timeIntervalSince(modified) > Double(days) * 86_400 { try? FileManager.default.removeItem(at: file) }
        }
    }

    private func catalogFolder() throws -> URL {
        let folder = stateURL.deletingLastPathComponent().appendingPathComponent("CatalogMedia", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private let supportedVideoExtensions = VideoCompatibility.extensions
    private let supportedImageExtensions = ["jpg", "jpeg", "png", "heic", "tiff", "webp"]
    private let stateURL: URL
    private var canSaveState = true
    /// Rediscovered imports receive placeholder metadata at launch; exact values are filled in off the main thread.
    private var pendingMetadataRefresh: [UUID] = []

    init(storageDirectory: URL? = nil, catalogKeys: (any CatalogKeyStore)? = nil) {
        self.catalogKeys = catalogKeys ?? ProtectedCatalogCache.sharedKeys
        let folder = storageDirectory ?? AppDataLocation.supportFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        stateURL = folder.appendingPathComponent("Library.json")
        do { try protectedCache.beginSession() }
        catch { operationError = "Protected playback storage could not be prepared: \(error.localizedDescription)" }
        load()
        registerCatalogEntries()
        save()
        previewedWallpaper = wallpapers.first
        if !pendingMetadataRefresh.isEmpty {
            Task { [weak self] in await self?.refreshRediscoveredMetadata() }
        }
    }

    /// Replace placeholder dimensions/palettes of rediscovered imports without blocking launch.
    func refreshRediscoveredMetadata() async {
        let ids = pendingMetadataRefresh
        pendingMetadataRefresh = []
        for id in ids {
            guard let item = wallpaper(id: id), let url = item.sourceURL else { continue }
            let kind = item.kind
            let report = try? await WallpaperAssetInspector.inspect(item)
            let palette = await Self.mediaPalette(for: url, kind: kind)
            guard wallpaper(id: id) != nil else { continue }
            update(id: id) { current in
                current.palette = palette
                if let report, report.pixelWidth > 0, report.pixelHeight > 0 {
                    current.variants = [.init(
                        pixelWidth: report.pixelWidth,
                        pixelHeight: report.pixelHeight,
                        label: Self.resolutionLabel(width: report.pixelWidth, height: report.pixelHeight)
                    )]
                }
            }
        }
    }

    var filtered: [Wallpaper] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return wallpapers }
        let colour = ColorFamily.matching(query)
        return wallpapers.filter { item in
            if let colour, ColorFamily.families(of: item.palette).contains(colour) { return true }
            return item.title.localizedCaseInsensitiveContains(query)
                || item.collection.localizedCaseInsensitiveContains(query)
                || item.displayAuthor.localizedCaseInsensitiveContains(query)
                || item.displayTags.contains(where: { $0.localizedCaseInsensitiveContains(query) })
                || item.category.searchTerms.contains(where: { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    var libraryStorageBytes: Int64 {
        wallpapers.compactMap(\.sourceURL).reduce(0) { total, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            return total + size
        }
    }

    func wallpaper(id: UUID) -> Wallpaper? {
        wallpapers.first { $0.id == id }
    }

    @discardableResult
    func importWallpaper(from url: URL, contentOrigin: WallpaperOrigin = .personal) async -> Wallpaper? {
        guard !isImporting else {
            importError = "An import is already in progress. Please wait for it to finish."
            return nil
        }
        isImporting = true
        importingName = url.lastPathComponent
        defer { isImporting = false; importingName = nil }
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        if url.pathExtension.lowercased() == SceneArchive.fileExtension {
            return await importScene(from: url, contentOrigin: contentOrigin)
        }
        // The real file behind a link, so every check below and the copy see the same bytes.
        let file: URL
        do {
            file = try UntrustedMedia.regularFile(url)
            // A copy of an Aether wallpaper opens the original, with its artist and its watermark.
            let assets = CatalogArtMatcher.assets(in: wallpapers)
            let original = try await Task.detached(priority: .userInitiated) {
                try CatalogArtMatcher.match(file, among: assets)
            }.value
            if let original, let existing = wallpaper(id: original.id) {
                previewedWallpaper = existing
                selection = existing
                notice = String(localized: "“\(existing.title)” is an Aether wallpaper, so it opens from Aether’s gallery instead of being imported again.")
                return existing
            }
        } catch {
            importError = error.localizedDescription
            return nil
        }
        // The same file twice wastes space and clutters the gallery: open the existing one instead.
        if let existing = DuplicateFinder.match(for: file, among: wallpapers) {
            previewedWallpaper = existing
            selection = existing
            notice = String(localized: "“\(existing.title)” is already in your library, so it wasn’t imported again.")
            return existing
        }

        do {
            let contentType = try? file.resourceValues(forKeys: [.contentTypeKey]).contentType
            // Decide the kind from the file itself; anything that is neither image nor video is refused
            // here, before the video converter can report a misleading codec error.
            let kind = try ImportFileType.classify(file, contentType: contentType)
            let candidate = Wallpaper(
                title: url.deletingPathExtension().lastPathComponent,
                collection: "My Wallpapers", category: .unspecified, kind: kind,
                sourceURL: file,
                palette: .init(primary: "222632", secondary: "58667A", accent: "B9C8D8"),
                variants: []
            )
            let conversionFolder = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-Import-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: conversionFolder) }
            var prepared = candidate
            if kind == .animated { prepared.sourceURL = try await VideoCompatibility.prepare(candidate, in: conversionFolder) }
            let report = try await WallpaperAssetInspector.inspect(prepared)
            let input = prepared.sourceURL ?? file
            let folder = try wallpaperFolder()
            let safeName = url.deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: "/", with: "-")
            let destination = folder
                .appendingPathComponent("\(safeName)-\(UUID().uuidString.prefix(8))")
                .appendingPathExtension(input.pathExtension)
            try await Task.detached(priority: .userInitiated) {
                try FileManager.default.copyItem(at: input, to: destination)
            }.value
            let palette = await Self.mediaPalette(for: destination, kind: kind)

            let variant = WallpaperVariant(
                pixelWidth: report.pixelWidth,
                pixelHeight: report.pixelHeight,
                label: Self.resolutionLabel(width: report.pixelWidth, height: report.pixelHeight)
            )
            let item = Wallpaper(
                title: safeName,
                collection: "My Wallpapers",
                category: .unspecified,
                kind: kind,
                sourceURL: destination,
                palette: palette,
                variants: [variant],
                importedAt: Date(), contentOrigin: contentOrigin
            )
            wallpapers.insert(item, at: 0)
            previewedWallpaper = item
            selection = item
            save()
            return item
        } catch {
            importError = error.localizedDescription
            return nil
        }
    }

    /// Imports an `.aetherscene`: the picture or video joins the library with the author's effects,
    /// clock design and credit. The package is checked completely before anything is kept.
    private func importScene(from url: URL, contentOrigin: WallpaperOrigin) async -> Wallpaper? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-Scene-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let extracted: SceneArchive.Extracted
        do {
            extracted = try await Task.detached(priority: .userInitiated) {
                try SceneArchive.extract(url, to: folder)
            }.value
        } catch {
            importError = error.localizedDescription
            return nil
        }
        isImporting = false
        guard let item = await importWallpaper(from: extracted.media, contentOrigin: contentOrigin) else { return nil }
        // A Scene around a copy of an Aether wallpaper opened that wallpaper; its details stay the publisher's.
        guard item.remoteAsset == nil else { return item }
        let manifest = extracted.manifest
        update(id: item.id) { wallpaper in
            let title = manifest.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty { wallpaper.title = String(title.prefix(200)) }
            let author = manifest.author.trimmingCharacters(in: .whitespacesAndNewlines)
            if !author.isEmpty { wallpaper.author = String(author.prefix(100)) }
            if let link = UntrustedMedia.artistLink(manifest.authorURL.flatMap(URL.init(string:))) { wallpaper.authorURL = link }
            wallpaper.collection = "Scenes"
            wallpaper.sceneLayers = SceneLayer.normalized(manifest.layers)
            wallpaper.clockDesign = manifest.clock
        }
        if wallpaper(id: item.id)?.kind == .staticImage, !manifest.depth {
            LivingSceneSettings.setDepth(false, for: item.id)
        }
        return wallpaper(id: item.id)
    }

    /// Saves the author's clock design with a wallpaper you made (Studio).
    func setClockDesign(_ clock: ClockSettings?, for wallpaper: Wallpaper) {
        update(id: wallpaper.id) { if $0.canEditMetadata { $0.clockDesign = clock } }
    }

    /// Credit for a wallpaper you made (Studio); shown in details and written into exported scenes.
    func setAuthor(_ name: String, for wallpaper: Wallpaper) {
        update(id: wallpaper.id) {
            guard $0.canEditMetadata else { return }
            let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            $0.author = clean.isEmpty ? nil : String(clean.prefix(100))
        }
    }

    /// Favourites from a backup or iCloud. Unknown IDs (wallpapers this Mac doesn't have) are ignored.
    func setFavorites(_ ids: Set<UUID>) {
        var changed = false
        for index in wallpapers.indices {
            let wanted = ids.contains(wallpapers[index].id)
            if wallpapers[index].isFavorite != wanted { wallpapers[index].isFavorite = wanted; changed = true }
        }
        if changed { save() }
    }

    var favoriteIDs: Set<UUID> { Set(wallpapers.filter(\.isFavorite).map(\.id)) }

    /// Effects per wallpaper, for backups.
    var sceneLayersByID: [String: [SceneLayer]] {
        Dictionary(uniqueKeysWithValues: wallpapers.compactMap { item in item.sceneLayers.map { (item.id.uuidString, $0) } })
    }

    func applySceneLayers(_ layers: [String: [SceneLayer]]) {
        var changed = false
        for index in wallpapers.indices {
            guard let value = layers[wallpapers[index].id.uuidString] else { continue }
            wallpapers[index].sceneLayers = SceneLayer.normalized(value)
            changed = true
        }
        if changed { save() }
    }

    /// Colours per wallpaper, for backups.
    var colorLooksByID: [String: ColorLook] {
        Dictionary(uniqueKeysWithValues: wallpapers.compactMap { item in item.activeLook.map { (item.id.uuidString, $0) } })
    }

    func applyColorLooks(_ looks: [String: ColorLook]) {
        var changed = false
        for index in wallpapers.indices {
            guard let look = looks[wallpapers[index].id.uuidString] else { continue }
            wallpapers[index].colorLook = look.isNeutral ? nil : look.normalized
            changed = true
        }
        if changed { save() }
    }

    /// Moves extra copies to the Trash, keeping the first wallpaper of each group.
    @discardableResult
    func removeDuplicates(_ groups: [[Wallpaper]]) -> Int {
        var removed = 0
        for group in groups {
            for extra in group.dropFirst() {
                do { try delete(extra); removed += 1 } catch { operationError = error.localizedDescription }
            }
        }
        return removed
    }

    func setImportMetadata(_ wallpaper: Wallpaper, title: String, collection: String, category: WallpaperCategory) {
        update(id: wallpaper.id) { item in
            guard item.canEditMetadata else { return }
            item.title = String(title.prefix(200))
            item.collection = String(collection.prefix(200))
            item.category = category
        }
    }

    func toggleFavorite(_ wallpaper: Wallpaper) {
        update(id: wallpaper.id) { $0.isFavorite.toggle() }
    }

    func setSceneEffect(_ effect: SceneEffect, for wallpaper: Wallpaper) {
        update(id: wallpaper.id) { $0.sceneEffect = effect; $0.sceneLayers = nil }
    }

    func setSceneLayers(_ layers: [SceneLayer], for wallpaper: Wallpaper) {
        update(id: wallpaper.id) { $0.sceneLayers = SceneLayer.normalized(layers) }
    }

    /// Colours for one wallpaper; a neutral look is stored as none.
    func setColorLook(_ look: ColorLook?, for wallpaper: Wallpaper) {
        update(id: wallpaper.id) { $0.colorLook = look.flatMap { $0.isNeutral ? nil : $0.normalized } }
    }

    func setLoopRange(start: Double?, end: Double?, for wallpaper: Wallpaper) {
        update(id: wallpaper.id) {
            guard let start, let end, start.isFinite, end.isFinite, start >= 0, end > start else {
                $0.loopStart = nil
                $0.loopEnd = nil
                return
            }
            $0.loopStart = start
            $0.loopEnd = end
        }
    }

    func setPlaybackRate(_ rate: Float, for wallpaper: Wallpaper) {
        update(id: wallpaper.id) { $0.playbackRate = Wallpaper.safePlaybackRate(rate) }
    }

    func setTags(_ tags: [String], for wallpaper: Wallpaper) {
        update(id: wallpaper.id) {
            guard $0.canEditMetadata else { return }
            $0.tags = Wallpaper.normalizedTags(tags)
        }
    }

    func setCategory(_ category: WallpaperCategory, for wallpaper: Wallpaper) {
        update(id: wallpaper.id) {
            guard $0.canEditMetadata else { return }
            $0.category = category
        }
    }

    func rename(_ wallpaper: Wallpaper, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        update(id: wallpaper.id) { if $0.canEditMetadata { $0.title = String(clean.prefix(200)) } }
    }

    func delete(_ wallpaper: Wallpaper) throws {
        guard wallpaper.sourceURL != nil else { return }
        if let url = wallpaper.sourceURL, FileManager.default.fileExists(atPath: url.path) {
            let owner = try wallpaper.remoteAsset == nil ? wallpaperFolder() : protectedCache.session
            guard url.resolvingSymlinksInPath().deletingLastPathComponent() == owner.resolvingSymlinksInPath() else {
                throw ImportFailure.notLibraryOwned
            }
            if wallpaper.remoteAsset != nil {
                try FileManager.default.removeItem(at: url)
            } else {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            }
        }
        if let asset = wallpaper.remoteAsset {
            if !wallpapers.contains(where: { $0.id != wallpaper.id && $0.sourceURL != nil && $0.remoteAsset?.sha256 == asset.sha256 }) {
                try protectedCache.remove(asset)
                if let clean = asset.cleanVersion { try protectedCache.remove(clean) }
            }
            update(id: wallpaper.id) { $0.sourceURL = nil; $0.hasBurnedInMark = false }
        } else {
            wallpapers.removeAll { $0.id == wallpaper.id }
        }
        if selection?.id == wallpaper.id { selection = nil }
        if previewedWallpaper?.id == wallpaper.id { previewedWallpaper = wallpapers.first }
        save()
        let event = "Deleted imported wallpaper \(DiagnosticsService.token(wallpaper.id.uuidString, kind: "wallpaper"))"
        Task { await DiagnosticsService.shared.record(event) }
    }

    func select(_ wallpaper: Wallpaper) {
        if wallpaper.remoteAsset != nil { viewedCatalogIDs.insert(wallpaper.id); save() }
        previewedWallpaper = wallpaper
        selection = wallpaper
    }

    private func update(id: UUID, mutation: (inout Wallpaper) -> Void) {
        guard let index = wallpapers.firstIndex(where: { $0.id == id }) else { return }
        mutation(&wallpapers[index])
        if selection?.id == id { selection = wallpapers[index] }
        if previewedWallpaper?.id == id { previewedWallpaper = wallpapers[index] }
        save()
    }

    private func load() {
        var samples = bundledCatalog()
        guard FileManager.default.fileExists(atPath: stateURL.path) else {
            wallpapers = discoverExistingImports() + samples
            if wallpapers.contains(where: { $0.sourceURL != nil }) { save() }
            return
        }
        let state: LibraryState
        do {
            state = try JSONDecoder().decode(LibraryState.self, from: Data(contentsOf: stateURL))
            let ids = state.imported.map(\.id)
            let personalIDs = Set(state.imported.filter { $0.remoteAsset == nil }.map(\.id))
            // A decodable but corrupt library must not reach unique-key dictionaries.
            guard Set(ids).count == ids.count,
                  personalIDs.isDisjoint(with: Set(samples.map(\.id))) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        } catch {
            // Never silently overwrite an unreadable library; retain the exact original first.
            let backup = stateURL.deletingLastPathComponent()
                .appendingPathComponent("Library-recovery-\(UUID().uuidString).json")
            do {
                try FileManager.default.copyItem(at: stateURL, to: backup)
                operationError = "Aether could not read the saved library. A recovery copy was preserved as \(backup.lastPathComponent). Imported files were rediscovered; names and favorites may need to be restored."
            } catch {
                canSaveState = false
                operationError = "The saved library could not be read or backed up. To protect it, library saving is disabled for this session. Check the Aether folder’s permissions before reopening the app."
            }
            wallpapers = discoverExistingImports() + samples
            if canSaveState { save() }
            return
        }
        viewedCatalogIDs = state.viewedCatalogIDs ?? []
        firstSeenCatalogDates = state.firstSeenCatalogDates ?? [:]
        for index in samples.indices {
            samples[index].sceneEffect = state.sceneEffects?[samples[index].id.uuidString]
            samples[index].sceneLayers = state.sceneLayers?[samples[index].id.uuidString]
            samples[index].colorLook = state.colorLooks?[samples[index].id.uuidString]
            samples[index].isFavorite = state.favoriteIDs.contains(samples[index].id)
            samples[index].playbackRate = Wallpaper.safePlaybackRate(state.playbackRates[samples[index].id.uuidString] ?? 1)
        }
        let imported = state.imported.compactMap { item -> Wallpaper? in
            var item = item
            if let asset = item.remoteAsset {
                // Opened by `openDownloadedWallpapers()` after launch, off the main thread: this
                // needs the keychain, which must never hold up launch (#37).
                if protectedCache.contains(asset) || asset.cleanVersion.map(protectedCache.contains) == true {
                    unopenedDownloads[item.id] = item
                } else if let old = item.sourceURL, FileManager.default.fileExists(atPath: old.path) {
                    // Migrate only Aether-owned legacy catalog copies, never personal files.
                    guard let owner = try? catalogFolder().resolvingSymlinksInPath(),
                          old.resolvingSymlinksInPath().deletingLastPathComponent() == owner else { return nil }
                    unopenedDownloads[item.id] = item
                } else { return nil }
                item.sourceURL = nil
                return item
            }
            guard let url = item.sourceURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
            return item
        }
        wallpapers = imported.map { item in var normal = item; normal.playbackRate = normal.effectivePlaybackRate; return normal } + samples.filter { sample in !imported.contains(where: { $0.id == sample.id }) }
        mergeCatalog(samples)
    }

    private func bundledCatalog() -> [Wallpaper] {
        let bundled = AppResources.url(forResource: "catalog", withExtension: "json")
        for url in [catalogCacheURL, bundled].compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url),
               let manifest = try? RemoteWallpaperCatalog.decode(data) { return publisherMetadata(manifest.wallpapers) }
        }
        return []
    }

    /// Runs at launch on the main actor, so it only reads image headers; video
    /// dimensions and palettes are refreshed asynchronously afterwards.
    private func discoverExistingImports() -> [Wallpaper] {
        guard let folder = try? wallpaperFolder(),
              let files = try? FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
              ) else { return [] }
        let found: [Wallpaper] = files.compactMap { url in
            let ext = url.pathExtension.lowercased()
            guard supportedVideoExtensions.contains(ext) || supportedImageExtensions.contains(ext) else { return nil }
            let kind: WallpaperKind = supportedVideoExtensions.contains(ext) ? .animated : .staticImage
            let dimensions = (kind == .staticImage ? Self.imageDimensions(for: url) : nil) ?? (3840, 2160)
            var title = url.deletingPathExtension().lastPathComponent
            if let range = title.range(of: #"-[A-F0-9]{8}$"#, options: .regularExpression) {
                title.removeSubrange(range)
            }
            return Wallpaper(
                title: title,
                collection: "My Wallpapers",
                category: .unspecified,
                kind: kind,
                sourceURL: url,
                palette: Self.placeholderPalette,
                variants: [.init(
                    pixelWidth: dimensions.width,
                    pixelHeight: dimensions.height,
                    label: Self.resolutionLabel(width: dimensions.width, height: dimensions.height)
                )],
                importedAt: (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            )
        }
        .sorted { ($0.importedAt ?? .distantPast) > ($1.importedAt ?? .distantPast) }
        pendingMetadataRefresh.append(contentsOf: found.map(\.id))
        return found
    }

    private func save() {
        guard canSaveState else { return }
        let state = LibraryState(
            // Downloads still being opened after launch keep the record they were saved with.
            imported: wallpapers.compactMap { $0.sourceURL != nil ? $0 : unopenedDownloads[$0.id] },
            viewedCatalogIDs: viewedCatalogIDs,
            firstSeenCatalogDates: firstSeenCatalogDates,
            tagsByID: Dictionary(uniqueKeysWithValues: wallpapers.map { ($0.id.uuidString, $0.displayTags) }),
            favoriteIDs: Set(wallpapers.filter(\.isFavorite).map(\.id)),
            playbackRates: Dictionary(uniqueKeysWithValues: wallpapers.map { ($0.id.uuidString, $0.playbackRate) }),
            sceneEffects: Dictionary(uniqueKeysWithValues: wallpapers.compactMap { item in
                item.sceneEffect.map { (item.id.uuidString, $0) }
            }),
            sceneLayers: Dictionary(uniqueKeysWithValues: wallpapers.compactMap { item in
                item.sceneLayers.map { (item.id.uuidString, $0) }
            }),
            colorLooks: colorLooksByID.isEmpty ? nil : colorLooksByID
        )
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            operationError = "Your changes could not be saved: \(error.localizedDescription)"
        }
    }

    private func wallpaperFolder() throws -> URL {
        let folder = stateURL.deletingLastPathComponent().appendingPathComponent("Wallpapers", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    nonisolated static let placeholderPalette = WallpaperPalette(primary: "222632", secondary: "58667A", accent: "B9C8D8")

    /// Pixel size from the image header (orientation-aware) without decoding the bitmap.
    nonisolated static func imageDimensions(for url: URL) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? (height, width) : (width, height)
    }

    nonisolated static func resolutionLabel(width: Int, height: Int) -> String {
        let long = max(width, height)
        if long >= 7600 { return "8K" }
        if long >= 6000 { return "6K" }
        if long >= 5000 { return "5K" }
        if long >= 3800 { return "4K" }
        return "\(width) × \(height)"
    }

    /// Samples a downscaled frame; never decodes full-resolution media for three average colours.
    nonisolated static func mediaPalette(for url: URL, kind: WallpaperKind) async -> WallpaperPalette {
        let maxPixelSize = 512
        let cgImage: CGImage?
        if kind == .staticImage {
            // A nonisolated async function already runs off the main actor.
            cgImage = CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { source in
                CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
                ] as CFDictionary)
            }
        } else {
            let generator = AVAssetImageGenerator(asset: UntrustedMedia.video(url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
            cgImage = try? await generator.image(at: CMTime(seconds: 0.15, preferredTimescale: 600)).image
        }
        guard let cgImage else { return placeholderPalette }
        return palette(from: CIImage(cgImage: cgImage))
    }

    nonisolated private static func palette(from image: CIImage) -> WallpaperPalette {
        guard !image.extent.isEmpty else { return placeholderPalette }
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        let extent = image.extent
        let samples = [
            CGRect(x: extent.minX, y: extent.midY, width: extent.width / 2, height: extent.height / 2),
            CGRect(x: extent.midX - extent.width / 4, y: extent.midY - extent.height / 4, width: extent.width / 2, height: extent.height / 2),
            CGRect(x: extent.midX, y: extent.minY, width: extent.width / 2, height: extent.height / 2)
        ]
        let hex = samples.map { averageHex(image: image, extent: $0, context: context) }
        return .init(primary: hex[0], secondary: hex[1], accent: hex[2])
    }

    nonisolated private static func averageHex(image: CIImage, extent: CGRect, context: CIContext) -> String {
        guard let filter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: image,
            kCIInputExtentKey: CIVector(cgRect: extent)
        ]), let output = filter.outputImage else { return "58667A" }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            guard let address = buffer.baseAddress else { return }
            context.render(
                output,
                toBitmap: address,
                rowBytes: 4,
                bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                format: .RGBA8,
                colorSpace: nil
            )
        }
        return String(format: "%02X%02X%02X", pixel[0], pixel[1], pixel[2])
    }
}

private struct LibraryState: Codable {
    var imported: [Wallpaper]
    var viewedCatalogIDs: Set<UUID>?
    var firstSeenCatalogDates: [String: Date]?
    var tagsByID: [String: [String]]?
    var favoriteIDs: Set<UUID>
    var playbackRates: [String: Float]
    var sceneEffects: [String: SceneEffect]?
    var sceneLayers: [String: [SceneLayer]]?
    /// Colours per wallpaper (0.67). Optional: earlier versions ignore it.
    var colorLooks: [String: ColorLook]?
}

private enum ImportFailure: LocalizedError {
    case unsupportedFormat
    case notLibraryOwned
    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: String(localized: "Aether cannot import this file format yet.")
        case .notLibraryOwned: String(localized: "Aether will not move a file outside its own wallpaper library to Trash. Your source file was preserved.")
        }
    }
}



/// Decides whether a file can become a wallpaper, before any decoding is attempted.
enum ImportFileType {
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tiff", "tif", "webp"]
    static let videoExtensions: Set<String> = Set(VideoCompatibility.extensions)

    enum Failure: LocalizedError, Equatable {
        case unsupported(String)
        var errorDescription: String? {
            switch self {
            case .unsupported(let name):
                String(localized: "“\(name)” isn’t a supported wallpaper file. Choose an image (PNG, JPEG, HEIC, WebP) or a video (MP4, MOV). Your current wallpaper is unchanged.")
            }
        }
    }

    static func classify(_ url: URL, contentType: UTType?) throws -> WallpaperKind {
        let ext = url.pathExtension.lowercased()
        if let contentType {
            if contentType.conforms(to: .image) { return .staticImage }
            if contentType.conforms(to: .movie) || contentType.conforms(to: .video) { return .animated }
            // A known non-media type (text, PDF, archive…) is refused even if renamed to a media extension.
            if contentType != .data, contentType.isDeclared,
               !imageExtensions.contains(ext), !videoExtensions.contains(ext) {
                throw Failure.unsupported(url.lastPathComponent)
            }
        }
        if imageExtensions.contains(ext) { return .staticImage }
        if videoExtensions.contains(ext) { return .animated }
        throw Failure.unsupported(url.lastPathComponent)
    }
}


enum StorageCleanup {
    static func candidates(_ items: [Wallpaper], applied: Set<UUID>, lastUsed: [UUID: Date],
                           downloadedAt: [String: Date], olderThanDays days: Int, now: Date) -> [Wallpaper] {
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        return items.filter { item in
            guard item.remoteAsset != nil, item.sourceURL != nil, !applied.contains(item.id), !item.isFavorite else { return false }
            let used = max(lastUsed[item.id] ?? .distantPast, downloadedAt[item.id.uuidString] ?? now)
            return used < cutoff
        }
    }
}

/// See `WallpaperLibrary.previewFocus`. Only the views that show the hover preview observe it.
@MainActor
final class PreviewFocus: ObservableObject {
    @Published fileprivate(set) var wallpaper: Wallpaper?
}
