import Foundation

/// Provides top-level file system operations for navigating directories and managing files.
public protocol FileSystem: Sendable {
    /// The current user's home directory.
    var homeDirectory: any Directory { get }

    /// The process's current working directory.
    var currentDirectory: any Directory { get }

    /// Moves the item at the specified path to the trash.
    /// - Parameter path: The absolute path of the item to trash.
    func moveToTrash(at path: String) throws

    /// Returns the directory at the specified path.
    /// - Parameter path: The absolute path of the directory.
    /// - Returns: The directory at `path`.
    /// - Throws: ``FileSystemError/directoryNotFound(_:)`` if no directory exists at `path`.
    func directory(at path: String) throws -> any Directory

    /// Returns the directory at the specified path, creating it and any missing intermediates.
    /// The get-or-create counterpart of ``directory(at:)``.
    /// - Parameter path: The absolute path of the directory.
    /// - Returns: The existing or newly created directory.
    @discardableResult
    func createDirectory(at path: String) throws -> any Directory

    /// Returns the current user's desktop directory.
    /// - Returns: The desktop directory.
    func desktopDirectory() throws -> any Directory

    /// Reads the contents of a file as a UTF-8 string.
    /// - Parameter path: The absolute path of the file to read.
    /// - Returns: The file's contents.
    /// - Throws: ``FileSystemError/fileNotFound(_:)`` if no file exists at `path`.
    func readFile(at path: String) throws -> String

    /// Writes a string to a file, creating or overwriting as needed.
    /// - Parameters:
    ///   - path: The absolute path of the file to write.
    ///   - contents: The string to write.
    func writeFile(at path: String, contents: String) throws

    /// Runs `body` while holding an exclusive advisory lock on the file at `path`, creating the file if needed.
    /// The lock is not reentrant, and the lock file is left in place afterwards.
    /// - Parameters:
    ///   - path: The absolute path of the lock file. Its parent directory must already exist.
    ///   - body: The work to perform while the lock is held.
    /// - Returns: The value `body` returns.
    /// - Throws: ``FileSystemError/lockFailed(path:reason:)`` if the lock can't be taken, or whatever `body` throws.
    /// - Important: Blocks the calling thread while waiting, so it is unavailable from async code.
    ///   Use ``withExclusiveLockAsync(at:_:)`` there instead.
    @available(*, noasync, message: "Blocks the calling thread; use withExclusiveLockAsync(at:_:) from async code")
    func withExclusiveLock<T>(at path: String, _ body: () throws -> T) throws -> T

    /// Runs async `body` while holding an exclusive advisory lock on the file at `path`, creating the file if needed.
    /// Waits for the lock by polling, without blocking a thread, and runs `body` in the caller's isolation.
    /// The lock is not reentrant, and the lock file is left in place afterwards.
    ///
    /// - Warning: Don't take the sync ``withExclusiveLock(at:_:)`` on the same path from the same actor while this
    ///   lock is held — for example from synchronous `@MainActor` code while a `@MainActor` task is suspended
    ///   inside `body`. The sync call blocks the actor's thread, `body` can never resume to release the lock,
    ///   and both deadlock.
    /// - Parameters:
    ///   - path: The absolute path of the lock file. Its parent directory must already exist.
    ///   - body: The async work to perform while the lock is held.
    /// - Returns: The value `body` returns.
    /// - Throws: ``FileSystemError/lockFailed(path:reason:)`` if the lock can't be taken,
    ///   `CancellationError` if the task is cancelled while waiting, or whatever `body` throws.
    nonisolated(nonsending) func withExclusiveLockAsync<T>(
        at path: String,
        _ body: nonisolated(nonsending) () async throws -> T
    ) async throws -> T
}

// MARK: - Helpers
public extension FileSystem {
    /// Returns the directory at the given path, falling back to ``currentDirectory`` when `path` is `nil`.
    /// - Parameter path: An optional absolute path. Pass `nil` to use the current directory.
    /// - Returns: The resolved directory.
    func getDirectoryAtPathOrCurrent(path: String?) throws -> any Directory {
        guard let path else {
            return currentDirectory
        }

        return try directory(at: path)
    }
}
