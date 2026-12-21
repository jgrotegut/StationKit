#if canImport(Darwin)
import Foundation
import Observation

// The folder of items every Research Station app shows on its home screen,
// in iCloud Drive or on the device. See SUITE.md, "iCloud sync".
//
// - iCloud: the app's own container, `<container>/Documents`, which iCloud
//   Drive shows as a folder named after the app (set NSUbiquitousContainers
//   in Info.plist). Local: `Documents/<folderName>` in the app's sandbox.
// - "Store in iCloud" is on by default when the person is signed in.
//   Changing it moves every item across.
// - Reads and writes are coordinated, so iCloud never sees half a file, and
//   an iCloud conflict is settled with the app's own merge, never by asking.
// - Findings Hub can list another app's items by making a second library with
//   that app's container (its entitlements must list the container).

/// What a library holds and where.
public struct LibraryConfig: Sendable {
    /// The local folder name, e.g. "Evaluations".
    public var folderName: String
    /// Without the dot, e.g. "heval".
    public var fileExtension: String
    /// e.g. "iCloud.org.gutos.research.heuristiceval"; nil for local only.
    public var containerIdentifier: String?

    public init(folderName: String, fileExtension: String, containerIdentifier: String?) {
        self.folderName = folderName
        self.fileExtension = fileExtension
        self.containerIdentifier = containerIdentifier
    }
}

public enum LibraryLocation: String, Sendable {
    case iCloud, local
}

/// One item in the list.
public struct LibraryItem: Identifiable, Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case ready
        /// In iCloud only; opening it downloads it.
        case notDownloaded
        /// 0–1.
        case downloading(Double)
        /// A failed download, in words to show.
        case failed(String)
    }

    public var url: URL
    public var modified: Date?
    public var size: Int64?
    public var status: Status
    public var hasConflicts: Bool

    public var id: URL { url }
    public var name: String { url.deletingPathExtension().lastPathComponent }

    public init(url: URL, modified: Date?, size: Int64?, status: Status = .ready, hasConflicts: Bool = false) {
        self.url = url; self.modified = modified; self.size = size
        self.status = status; self.hasConflicts = hasConflicts
    }
}

public enum LibraryError: LocalizedError, Equatable {
    case iCloudUnavailable

    public var errorDescription: String? {
        switch self {
        case .iCloudUnavailable: return "iCloud isn't available. Check that you're signed in to iCloud and iCloud Drive is on."
        }
    }
}

/// Merges conflicting copies of one item: the current file's data first,
/// then each other version's. Use the same merge as for a returned file
/// (newest per author wins, nothing is lost).
public typealias LibraryMerge = @Sendable (_ current: Data, _ others: [Data]) throws -> Data

@MainActor @Observable
public final class SuiteLibrary {
    public let config: LibraryConfig
    /// Newest first.
    public private(set) var items: [LibraryItem] = []
    public private(set) var location: LibraryLocation = .local
    /// Signed in to iCloud with iCloud Drive on, and the container exists.
    public private(set) var iCloudAvailable = false
    /// Where new items go.
    public private(set) var folderURL: URL

    @ObservationIgnored private let merge: LibraryMerge
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let localRoot: URL
    @ObservationIgnored private var iCloudRoot: URL?
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var queryObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var identityObserver: NSObjectProtocol?
    @ObservationIgnored private var folderWatch: DispatchSourceFileSystemObject?
    @ObservationIgnored private var resolving: Set<URL> = []

    /// - Parameter localRoot: the folder that holds `folderName` on the
    ///   device; the app's Documents folder unless testing.
    public init(config: LibraryConfig, merge: @escaping LibraryMerge,
                defaults: UserDefaults = .standard, localRoot: URL? = nil) {
        self.config = config
        self.merge = merge
        self.defaults = defaults
        let root = localRoot ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.localRoot = root
        self.folderURL = root.appendingPathComponent(config.folderName, isDirectory: true)
    }

    private var preferenceKey: String { "SuiteLibrary.\(config.folderName).storeInICloud" }

    /// The person's choice; on unless they turned it off.
    public var storeInICloud: Bool { defaults.object(forKey: preferenceKey) as? Bool ?? true }

    /// Finds iCloud, picks the folder and starts watching it. Call once at
    /// launch; it is safe to call again (e.g. after an iCloud sign-in change).
    public func start() async {
        let root = await Self.findContainer(config.containerIdentifier)
        iCloudRoot = root
        iCloudAvailable = root != nil
        if let root, storeInICloud {
            location = .iCloud
            folderURL = root
        } else {
            location = .local
            folderURL = localRoot.appendingPathComponent(config.folderName, isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        watch()
        if identityObserver == nil {
            identityObserver = NotificationCenter.default.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    Task { await self.start() }
                }
            }
        }
    }

    /// Stops watching. The library still reads and writes.
    public func stop() {
        stopWatching()
        if let identityObserver { NotificationCenter.default.removeObserver(identityObserver) }
        identityObserver = nil
    }

    /// Reloads the list now (e.g. right after saving a new item).
    public func refresh() {
        if location == .iCloud, let query {
            readQuery(query)
        } else {
            items = Self.listFolder(folderURL, fileExtension: config.fileExtension)
        }
    }

    /// A free file URL for a new item called `name`: "Name.ext", then
    /// "Name 2.ext", and so on. Counts items still in iCloud too.
    public func newItemURL(named name: String) -> URL {
        Self.uniqueURL(named: name, fileExtension: config.fileExtension, in: folderURL)
    }

    /// Turns "Store in iCloud" on or off and moves every item across.
    /// Returns how many moved. Ask the person first, saying how many
    /// (`items.count`).
    @discardableResult
    public func setStoreInICloud(_ on: Bool) async throws -> Int {
        if on {
            guard let iCloudRoot else { throw LibraryError.iCloudUnavailable }
            defaults.set(true, forKey: preferenceKey)
            guard location == .local else { return 0 }
            let urls = Self.listFolder(folderURL, fileExtension: config.fileExtension).map(\.url)
            let moved = try await Self.moveAll(urls, to: iCloudRoot, ubiquitous: true, fileExtension: config.fileExtension)
            await start()
            return moved
        } else {
            defaults.set(false, forKey: preferenceKey)
            guard location == .iCloud else { return 0 }
            let target = localRoot.appendingPathComponent(config.folderName, isDirectory: true)
            try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            let moved = try await Self.moveAll(items.map(\.url), to: target, ubiquitous: false, fileExtension: config.fileExtension)
            await start()
            return moved
        }
    }

    /// Starts downloading an item that is only in iCloud.
    public func download(_ item: LibraryItem) {
        try? FileManager.default.startDownloadingUbiquitousItem(at: item.url)
    }

    /// Settles an iCloud conflict with the app's merge. The library does this
    /// by itself when it sees one; call it to retry after a failure.
    public func resolveConflicts(at url: URL) async throws {
        guard !resolving.contains(url) else { return }
        resolving.insert(url)
        defer { resolving.remove(url) }
        try await Self.resolveConflicts(at: url, merge: merge)
        refresh()
    }

    // MARK: Reading and writing (any thread)

    /// Reads an item, downloading it first if it is only in iCloud.
    public nonisolated static func read(_ url: URL) async throws -> Data {
        try await Task.detached {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            var coordinationError: NSError?
            var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordinationError) { url in
                result = Result { try Data(contentsOf: url) }
            }
            if let coordinationError { throw coordinationError }
            return try result.get()
        }.value
    }

    /// Writes an item in one piece.
    public nonisolated static func write(_ data: Data, to url: URL) async throws {
        try await Task.detached {
            var coordinationError: NSError?
            var failure: Error?
            NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { url in
                do { try data.write(to: url, options: .atomic) } catch { failure = error }
            }
            if let coordinationError { throw coordinationError }
            if let failure { throw failure }
        }.value
    }

    /// Deletes an item (from every device, when it is in iCloud).
    public nonisolated static func delete(_ url: URL) async throws {
        try await Task.detached {
            var coordinationError: NSError?
            var failure: Error?
            NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { url in
                do { try FileManager.default.removeItem(at: url) } catch { failure = error }
            }
            if let coordinationError { throw coordinationError }
            if let failure { throw failure }
        }.value
    }

    // MARK: Watching

    private func watch() {
        stopWatching()
        if location == .iCloud { startQuery() } else { startFolderWatch() }
        refresh()
    }

    private func stopWatching() {
        query?.stop()
        query = nil
        for observer in queryObservers { NotificationCenter.default.removeObserver(observer) }
        queryObservers = []
        folderWatch?.cancel()
        folderWatch = nil
    }

    private func startQuery() {
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE %@", NSMetadataItemFSNameKey, "*.\(config.fileExtension)")
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            queryObservers.append(NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let query = self.query else { return }
                    self.readQuery(query)
                }
            })
        }
        self.query = query
        query.start()
    }

    private func readQuery(_ query: NSMetadataQuery) {
        guard let iCloudRoot else { return }
        query.disableUpdates()
        defer { query.enableUpdates() }
        let rootPath = iCloudRoot.resolvingSymlinksInPath().path
        var list: [LibraryItem] = []
        for case let entry as NSMetadataItem in query.results {
            guard let url = entry.value(forAttribute: NSMetadataItemURLKey) as? URL,
                  url.pathExtension == config.fileExtension,
                  // The scope covers every container the app may use; keep ours.
                  url.resolvingSymlinksInPath().path.hasPrefix(rootPath) else { continue }
            let status: LibraryItem.Status
            if let error = entry.value(forAttribute: NSMetadataUbiquitousItemDownloadingErrorKey) as? NSError {
                status = .failed(error.localizedDescription)
            } else if entry.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String == NSMetadataUbiquitousItemDownloadingStatusCurrent {
                status = .ready
            } else if entry.value(forAttribute: NSMetadataUbiquitousItemIsDownloadingKey) as? Bool == true {
                status = .downloading((entry.value(forAttribute: NSMetadataUbiquitousItemPercentDownloadedKey) as? Double ?? 0) / 100)
            } else {
                status = .notDownloaded
            }
            let conflicts = entry.value(forAttribute: NSMetadataUbiquitousItemHasUnresolvedConflictsKey) as? Bool ?? false
            list.append(LibraryItem(url: url,
                                    modified: entry.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date,
                                    size: (entry.value(forAttribute: NSMetadataItemFSSizeKey) as? NSNumber)?.int64Value,
                                    status: status, hasConflicts: conflicts))
            if conflicts { Task { try? await self.resolveConflicts(at: url) } }
        }
        items = Self.sorted(list)
    }

    private func startFolderWatch() {
        let fd = open(folderURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        folderWatch = source
    }

    // MARK: Helpers (any thread)

    nonisolated static func findContainer(_ identifier: String?) async -> URL? {
        guard let identifier else { return nil }
        return await Task.detached { () -> URL? in
            guard FileManager.default.ubiquityIdentityToken != nil,
                  let container = FileManager.default.url(forUbiquityContainerIdentifier: identifier) else { return nil }
            let documents = container.appendingPathComponent("Documents", isDirectory: true)
            try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
            return documents
        }.value
    }

    nonisolated static func listFolder(_ folder: URL, fileExtension: String) -> [LibraryItem] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return sorted(urls.filter { $0.pathExtension == fileExtension }.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            return LibraryItem(url: url, modified: values?.contentModificationDate, size: values?.fileSize.map(Int64.init))
        })
    }

    /// Newest first; same date sorts by name.
    nonisolated static func sorted(_ items: [LibraryItem]) -> [LibraryItem] {
        items.sorted {
            let a = $0.modified ?? .distantPast, b = $1.modified ?? .distantPast
            return a != b ? a > b : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// A free file URL in `folder` for an item titled `name`: "Name.ext",
    /// then "Name 2.ext", and so on. Slashes and colons become hyphens, a
    /// leading dot is dropped, and long titles are cut to 100 characters.
    /// `keeping` is the item's current URL when renaming, so it doesn't count
    /// as taken. Counts items still in iCloud too.
    public nonisolated static func uniqueURL(named name: String, fileExtension: String, in folder: URL,
                                             keeping current: URL? = nil) -> URL {
        let stem = fileStem(for: name)
        var n = 1
        while true {
            let candidate = n == 1 ? stem : "\(stem) \(n)"
            let url = folder.appendingPathComponent(candidate).appendingPathExtension(fileExtension)
            if let current, url.standardizedFileURL.path == current.standardizedFileURL.path { return url }
            // A file still in iCloud may show as a hidden ".Name.ext.icloud".
            let placeholder = folder.appendingPathComponent(".\(url.lastPathComponent).icloud")
            if !FileManager.default.fileExists(atPath: url.path), !FileManager.default.fileExists(atPath: placeholder.path) {
                return url
            }
            n += 1
        }
    }

    /// The file name (without extension) for a title.
    public nonisolated static func fileStem(for title: String) -> String {
        var cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .components(separatedBy: .newlines).joined(separator: " ")
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        cleaned = String(cleaned.prefix(100)).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Untitled" : cleaned
    }

    /// Renames an item's file to match its title, if it doesn't already.
    /// Returns the new URL (the same one when nothing changed). Coordinated,
    /// so it is safe in iCloud. Call it after saving a title change.
    @discardableResult
    public nonisolated static func rename(_ url: URL, toTitle title: String) async throws -> URL {
        let target = uniqueURL(named: title, fileExtension: url.pathExtension,
                               in: url.deletingLastPathComponent(), keeping: url)
        guard target.standardizedFileURL.path != url.standardizedFileURL.path else { return url }
        try await Task.detached {
            var coordinationError: NSError?
            var failure: Error?
            let coordinator = NSFileCoordinator(filePresenter: nil)
            coordinator.coordinate(writingItemAt: url, options: .forMoving,
                                                             writingItemAt: target, options: .forReplacing,
                                                             error: &coordinationError) { from, to in
                do {
                    try FileManager.default.moveItem(at: from, to: to)
                    coordinator.item(at: from, didMoveTo: to)
                } catch { failure = error }
            }
            if let coordinationError { throw coordinationError }
            if let failure { throw failure }
        }.value
        return target
    }

    nonisolated static func moveAll(_ urls: [URL], to folder: URL, ubiquitous: Bool, fileExtension: String) async throws -> Int {
        try await Task.detached {
            var moved = 0
            for url in urls {
                if !ubiquitous {
                    // Bring it down from iCloud before taking it out.
                    var readError: NSError?
                    NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &readError) { _ in }
                    if let readError { throw readError }
                }
                let target = uniqueURL(named: url.deletingPathExtension().lastPathComponent, fileExtension: fileExtension, in: folder)
                try FileManager.default.setUbiquitous(ubiquitous, itemAt: url, destinationURL: target)
                moved += 1
            }
            return moved
        }.value
    }

    nonisolated static func resolveConflicts(at url: URL, merge: @escaping LibraryMerge) async throws {
        try await Task.detached {
            let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []
            guard !conflicts.isEmpty else { return }
            var coordinationError: NSError?
            var failure: Error?
            NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forMerging, error: &coordinationError) { url in
                do {
                    let current = try Data(contentsOf: url)
                    let others = try conflicts.map { try Data(contentsOf: $0.url) }
                    try merge(current, others).write(to: url, options: .atomic)
                    for version in conflicts { version.isResolved = true }
                    try NSFileVersion.removeOtherVersionsOfItem(at: url)
                } catch {
                    failure = error
                }
            }
            if let coordinationError { throw coordinationError }
            if let failure { throw failure }
        }.value
    }
}
#endif
