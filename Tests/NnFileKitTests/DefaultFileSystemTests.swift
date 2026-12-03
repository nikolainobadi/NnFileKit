import Testing
import Foundation
@testable import NnFileKit

struct DefaultFileSystemTests {
    @Test
    func `Error is thrown for nonexistent directory path`() {
        let sut = makeSUT()

        #expect(throws: FileSystemError.self) {
            try sut.directory(at: "/nonexistent/path/\(UUID().uuidString)")
        }
    }

    @Test
    func `File contents are written and readable`() throws {
        let sut = makeSUT()
        let path = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString + ".txt")

        try sut.writeFile(at: path, contents: "test content")
        let contents = try sut.readFile(at: path)

        #expect(contents == "test content")
    }

    @Test
    func `Reading a missing file throws file not found with its path`() {
        let sut = makeSUT()
        let missingPath = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString + ".txt")

        let error = #expect(throws: FileSystemError.self) {
            try sut.readFile(at: missingPath)
        }

        guard case .fileNotFound(let path)? = error else {
            Issue.record("Expected fileNotFound, got \(String(describing: error))")
            return
        }

        #expect(path == missingPath)
    }
}

// MARK: - Directory Creation
extension DefaultFileSystemTests {
    @Test
    func `Every missing intermediate along a path is created`() throws {
        let sut = makeSUT()
        let parentPath = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString)

        try sut.createDirectory(at: parentPath.appendingPathComponent("child"))

        #expect(FileManager.default.fileExists(atPath: parentPath))
    }

    @Test
    func `Created directory is returned at the requested path`() throws {
        let sut = makeSUT()
        let path = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString + "/child")

        let created = try sut.createDirectory(at: path)

        #expect(created.path == path + "/")
    }

    @Test
    func `Creating an existing directory returns it without throwing`() throws {
        let sut = makeSUT()
        let path = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString)
        let first = try sut.createDirectory(at: path)

        let second = try sut.createDirectory(at: path)

        #expect(second.path == first.path)
    }

    @Test
    func `Created directory is found by path lookup`() throws {
        let sut = makeSUT()
        let path = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString + "/child")
        let created = try sut.createDirectory(at: path)

        let found = try sut.directory(at: path)

        #expect(found.path == created.path)
    }
}

// MARK: - File Locking
extension DefaultFileSystemTests {
    @Test
    func `Exclusive lock runs the body and returns its value`() throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        let value = try sut.withExclusiveLock(at: lockPath) { 42 }

        #expect(value == 42)
    }

    @Test
    func `Exclusive lock creates the lock file`() throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        try sut.withExclusiveLock(at: lockPath) { }

        #expect(FileManager.default.fileExists(atPath: lockPath))
    }

    @Test
    func `Lock is held while the body runs`() throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        let acquiredWhileHeld = try sut.withExclusiveLock(at: lockPath) {
            canAcquireLock(at: lockPath)
        }

        #expect(!acquiredWhileHeld)
    }

    @Test
    func `Lock is released after the body returns`() throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        try sut.withExclusiveLock(at: lockPath) { }

        #expect(canAcquireLock(at: lockPath))
    }

    @Test
    func `Lock is released after the body throws`() throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        _ = try? sut.withExclusiveLock(at: lockPath) {
            throw LockTestError.bodyFailed
        }

        #expect(canAcquireLock(at: lockPath))
    }

    @Test
    func `Body error passes through unchanged`() throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        #expect(throws: LockTestError.bodyFailed) {
            try sut.withExclusiveLock(at: lockPath) {
                throw LockTestError.bodyFailed
            }
        }
    }

    @Test
    func `Locking in a missing directory throws lock failed with its path`() {
        let sut = makeSUT()
        let lockPath = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString + "/missing/app.lock")

        let error = #expect(throws: FileSystemError.self) {
            try sut.withExclusiveLock(at: lockPath) { }
        }

        guard case .lockFailed(let path, _)? = error else {
            Issue.record("Expected lockFailed, got \(String(describing: error))")
            return
        }

        #expect(path == lockPath)
    }
}

// MARK: - Async File Locking
extension DefaultFileSystemTests {
    @Test
    func `Async exclusive lock runs an awaiting body and returns its value`() async throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        let value = try await sut.withExclusiveLockAsync(at: lockPath) {
            await Task.yield()
            return 42
        }

        #expect(value == 42)
    }

    @Test
    func `Async lock is held while the body runs`() async throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        let acquiredWhileHeld = try await sut.withExclusiveLockAsync(at: lockPath) {
            canAcquireLock(at: lockPath)
        }

        #expect(!acquiredWhileHeld)
    }

    @Test
    func `Async lock is released after the body returns`() async throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        try await sut.withExclusiveLockAsync(at: lockPath) { }

        #expect(canAcquireLock(at: lockPath))
    }

    @Test
    func `Async lock is released after the body throws`() async throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        _ = try? await sut.withExclusiveLockAsync(at: lockPath) {
            throw LockTestError.bodyFailed
        }

        #expect(canAcquireLock(at: lockPath))
    }

    @Test
    func `Async body error passes through unchanged`() async throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()

        await #expect(throws: LockTestError.bodyFailed) {
            try await sut.withExclusiveLockAsync(at: lockPath) {
                throw LockTestError.bodyFailed
            }
        }
    }

    @Test
    func `Async locking in a missing directory throws lock failed with its path`() async {
        let sut = makeSUT()
        let lockPath = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString + "/missing/app.lock")

        let error = await #expect(throws: FileSystemError.self) {
            try await sut.withExclusiveLockAsync(at: lockPath) { }
        }

        guard case .lockFailed(let path, _)? = error else {
            Issue.record("Expected lockFailed, got \(String(describing: error))")
            return
        }

        #expect(path == lockPath)
    }

    @Test
    func `Async lock is acquired once another holder releases it`() async throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()
        let heldDescriptor = try holdLock(at: lockPath)

        let task = Task {
            try await sut.withExclusiveLockAsync(at: lockPath) { 42 }
        }

        // Let the task find the lock held and start polling before it is released.
        try await Task.sleep(for: .milliseconds(30))
        releaseLock(heldDescriptor)

        #expect(try await task.value == 42)
    }

    @Test
    func `Cancelling a task that waits for a held lock throws cancellation`() async throws {
        let sut = makeSUT()
        let lockPath = try makeLockPath()
        let heldDescriptor = try holdLock(at: lockPath)
        defer { releaseLock(heldDescriptor) }

        let task = Task {
            try await sut.withExclusiveLockAsync(at: lockPath) { }
        }

        task.cancel()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }
}

// MARK: - Lock Helpers
private extension DefaultFileSystemTests {
    enum LockTestError: Error {
        case bodyFailed
        case couldNotHoldLock
    }

    func makeLockPath() throws -> String {
        let folder = NSTemporaryDirectory().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

        return folder.appendingPathComponent("app.lock")
    }

    /// Tries a non-blocking exclusive lock through a separate file descriptor, releasing it on success.
    func canAcquireLock(at path: String) -> Bool {
        let fd = open(path, O_RDWR)

        guard fd >= 0 else {
            return false
        }

        defer { close(fd) }

        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            return false
        }

        flock(fd, LOCK_UN)

        return true
    }

    /// Takes the lock through a separate file descriptor and returns it, standing in for another holder.
    func holdLock(at path: String) throws -> Int32 {
        let fd = open(path, O_CREAT | O_RDWR, 0o644)

        guard fd >= 0 else {
            throw LockTestError.couldNotHoldLock
        }

        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw LockTestError.couldNotHoldLock
        }

        return fd
    }

    func releaseLock(_ fd: Int32) {
        flock(fd, LOCK_UN)
        close(fd)
    }
}

// MARK: - SUT
private extension DefaultFileSystemTests {
    func makeSUT() -> DefaultFileSystem {
        return DefaultFileSystem()
    }
}
