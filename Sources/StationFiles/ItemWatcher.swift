#if canImport(Darwin)
import Foundation

/// Watches one open item so the screen can reload when another device (or
/// another app) changes it, and follow it when it is moved or renamed.
///
/// `onChange` also fires after your own saves: compare the new data with
/// what you last wrote and ignore it when they match. Call `stop()` when
/// the item closes.
public final class ItemWatcher: NSObject, NSFilePresenter, @unchecked Sendable {
    private let lock = NSLock()
    private var url: URL
    private let onChange: @Sendable (URL) -> Void
    private let onMove: @Sendable (URL) -> Void
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    public init(url: URL, onChange: @escaping @Sendable (URL) -> Void, onMove: @escaping @Sendable (URL) -> Void = { _ in }) {
        self.url = url
        self.onChange = onChange
        self.onMove = onMove
        super.init()
        NSFileCoordinator.addFilePresenter(self)
    }

    public func stop() {
        NSFileCoordinator.removeFilePresenter(self)
    }

    public var presentedItemURL: URL? {
        lock.lock(); defer { lock.unlock() }
        return url
    }

    public var presentedItemOperationQueue: OperationQueue { queue }

    public func presentedItemDidChange() {
        if let url = presentedItemURL { onChange(url) }
    }

    /// A conflicting copy arrived from iCloud; the library merges it, then
    /// the merged file changes, so this just reports a change.
    public func presentedItemDidGain(_ version: NSFileVersion) {
        presentedItemDidChange()
    }

    public func presentedItemDidMove(to newURL: URL) {
        lock.lock(); url = newURL; lock.unlock()
        onMove(newURL)
    }
}
#endif
