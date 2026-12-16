#if canImport(Darwin)
import XCTest
@testable import StationFiles

@MainActor
final class SuiteLibraryTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: "SuiteLibraryTests.\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func library() -> SuiteLibrary {
        SuiteLibrary(config: LibraryConfig(folderName: "Evaluations", fileExtension: "heval", containerIdentifier: nil),
                     merge: { current, _ in current }, defaults: defaults, localRoot: root)
    }

    func testWithoutICloudItLivesInTheLocalFolder() async {
        let lib = library()
        await lib.start()
        XCTAssertEqual(lib.location, .local)
        XCTAssertFalse(lib.iCloudAvailable)
        XCTAssertTrue(lib.storeInICloud, "on by default; used once iCloud is there")
        XCTAssertEqual(lib.folderURL.lastPathComponent, "Evaluations")
        XCTAssertTrue(FileManager.default.fileExists(atPath: lib.folderURL.path))
    }

    func testListsOnlyItsOwnFilesNewestFirst() async throws {
        let lib = library()
        await lib.start()
        let old = lib.newItemURL(named: "Old")
        try await SuiteLibrary.write(Data("a".utf8), to: old)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: old.path)
        try await SuiteLibrary.write(Data("b".utf8), to: lib.newItemURL(named: "New"))
        try Data().write(to: lib.folderURL.appendingPathComponent("notes.txt"))
        lib.refresh()
        XCTAssertEqual(lib.items.map(\.name), ["New", "Old"])
        XCTAssertEqual(lib.items.first?.status, .ready)
    }

    func testNewNamesNeverOverwrite() async throws {
        let lib = library()
        await lib.start()
        let first = lib.newItemURL(named: "Checkout review")
        XCTAssertEqual(first.lastPathComponent, "Checkout review.heval")
        try await SuiteLibrary.write(Data(), to: first)
        XCTAssertEqual(lib.newItemURL(named: "Checkout review").lastPathComponent, "Checkout review 2.heval")
        // Still in iCloud, not downloaded: counts as taken.
        try Data().write(to: lib.folderURL.appendingPathComponent(".Draft.heval.icloud"))
        XCTAssertEqual(lib.newItemURL(named: "Draft").lastPathComponent, "Draft 2.heval")
        XCTAssertEqual(lib.newItemURL(named: "  a/b:c ").lastPathComponent, "a-b-c.heval")
        XCTAssertEqual(lib.newItemURL(named: " ").lastPathComponent, "Untitled.heval")
    }

    func testReadWriteAndDelete() async throws {
        let lib = library()
        await lib.start()
        let url = lib.newItemURL(named: "Round trip")
        try await SuiteLibrary.write(Data("hello".utf8), to: url)
        let read = try await SuiteLibrary.read(url)
        XCTAssertEqual(String(decoding: read, as: UTF8.self), "hello")
        try await SuiteLibrary.delete(url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testTurningOnICloudWithoutItSaysSo() async {
        let lib = library()
        await lib.start()
        do {
            try await lib.setStoreInICloud(true)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? LibraryError, .iCloudUnavailable)
        }
    }

    func testTurningOffWhileLocalOnlyRemembersTheChoice() async throws {
        let lib = library()
        await lib.start()
        let moved = try await lib.setStoreInICloud(false)
        XCTAssertEqual(moved, 0)
        XCTAssertFalse(lib.storeInICloud)
    }

    func testWatcherSeesCoordinatedWrites() async throws {
        let lib = library()
        await lib.start()
        let url = lib.newItemURL(named: "Watched")
        try await SuiteLibrary.write(Data("1".utf8), to: url)
        let changed = expectation(description: "change")
        changed.assertForOverFulfill = false
        let watcher = ItemWatcher(url: url) { _ in changed.fulfill() }
        defer { watcher.stop() }
        try await SuiteLibrary.write(Data("2".utf8), to: url)
        await fulfillment(of: [changed], timeout: 5)
    }
}
#endif
