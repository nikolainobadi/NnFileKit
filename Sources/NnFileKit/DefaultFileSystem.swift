import Foundation

/// A `FileManager`-backed ``FileSystem`` implementation that performs real file system operations.
public struct DefaultFileSystem: FileSystem, Sendable {
    public init() { }
}

// MARK: - FileSystem
extension DefaultFileSystem {
    public var homeDirectory: any Directory {
        return DefaultDirectory(path: NSHomeDirectory())
    }

    public var currentDirectory: any Directory {
        return DefaultDirectory(path: FileManager.default.currentDirectoryPath)
    }

    public func directory(at path: String) throws -> any Directory {
        var isDir: ObjCBool = false

        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
            throw FileSystemError.directoryNotFound(path)
        }

        return DefaultDirectory(path: path)
    }

    @discardableResult
    public func createDirectory(at path: String) throws -> any Directory {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)

        return DefaultDirectory(path: path)
    }

    public func desktopDirectory() throws -> any Directory {
        let desktopPath = (FileManager.default.homeDirectoryForCurrentUser.path as NSString).appendingPathComponent("Desktop")
        
        return try directory(at: desktopPath)
    }

    public func readFile(at path: String) throws -> String {
        guard FileManager.default.fileExists(atPath: path) else {
            throw FileSystemError.fileNotFound(path)
        }

        return try String(contentsOfFile: path, encoding: .utf8)
    }

    public func writeFile(at path: String, contents: String) throws {
        try contents.write(toFile: path, atomically: true, encoding: .utf8)
    }

    @available(*, noasync, message: "Blocks the calling thread; use withExclusiveLockAsync(at:_:) from async code")
    public func withExclusiveLock<T>(at path: String, _ body: () throws -> T) throws -> T {
        let fd = try openLockFile(at: path)

        defer { close(fd) }

        var result = flock(fd, LOCK_EX)

        while result != 0 && errno == EINTR {
            result = flock(fd, LOCK_EX)
        }

        guard result == 0 else {
            throw lockFailure(at: path, code: errno)
        }

        defer { flock(fd, LOCK_UN) }

        return try body()
    }

    public nonisolated(nonsending) func withExclusiveLockAsync<T>(
        at path: String,
        _ body: nonisolated(nonsending) () async throws -> T
    ) async throws -> T {
        let fd = try openLockFile(at: path)

        defer { close(fd) }

        var delay = Self.initialLockPollInterval

        while flock(fd, LOCK_EX | LOCK_NB) != 0 {
            let code = errno

            if code == EINTR {
                continue
            }

            guard code == EWOULDBLOCK else {
                throw lockFailure(at: path, code: code)
            }

            try await Task.sleep(for: delay, tolerance: delay / 2)
            delay = min(delay * 2, Self.maxLockPollInterval)
        }

        defer { flock(fd, LOCK_UN) }

        return try await body()
    }

    public func moveToTrash(at path: String) throws {
        try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
    }
}

// MARK: - Private Methods
private extension DefaultFileSystem {
    /// First wait between async lock attempts while another holder has the lock; doubles up to the max.
    static let initialLockPollInterval: Duration = .milliseconds(5)
    static let maxLockPollInterval: Duration = .milliseconds(100)

    /// Opens (creating if needed) the lock file at `path`, throwing `lockFailed` on failure.
    func openLockFile(at path: String) throws -> Int32 {
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)

        guard fd >= 0 else {
            throw lockFailure(at: path, code: errno)
        }

        return fd
    }

    func lockFailure(at path: String, code: Int32) -> FileSystemError {
        return .lockFailed(path: path, reason: String(cString: strerror(code)))
    }
}
