import Foundation

/// A `FileManager`-backed ``Directory`` implementation that performs real file system operations.
///
/// Paths are normalized to always include a trailing slash.
public struct DefaultDirectory: Directory, Sendable {
    public let path: String

    /// Creates a directory reference for the given path.
    /// - Parameter path: The absolute path. A trailing slash is appended if absent.
    public init(path: String) {
        self.path = path.hasSuffix("/") ? path : path + "/"
    }
}

// MARK: - Static Helpers
public extension DefaultDirectory {
    /// A directory pointing to the system's temporary directory.
    static var temporary: DefaultDirectory {
        DefaultDirectory(path: NSTemporaryDirectory())
    }

    /// A directory pointing to the current user's home directory.
    static var home: DefaultDirectory {
        DefaultDirectory(path: NSHomeDirectory())
    }
}

// MARK: - Directory
extension DefaultDirectory {
    public var name: String {
        let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
        return (trimmed as NSString).lastPathComponent
    }

    public var `extension`: String? {
        let ext = (name as NSString).pathExtension
        return ext.isEmpty ? nil : ext
    }

    public var subdirectories: [any Directory] {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(atPath: path) else { return [] }

        return contents.compactMap { itemName in
            let fullPath = (path as NSString).appendingPathComponent(itemName)
            var isDir: ObjCBool = false
            
            guard fm.fileExists(atPath: fullPath, isDirectory: &isDir), isDir.boolValue else {
                return nil
            }
            
            return DefaultDirectory(path: fullPath)
        }
    }

    public func delete() throws {
        try FileManager.default.removeItem(atPath: path)
    }

    public func move(to parent: any Directory) throws {
        let destinationPath = (parent.path as NSString).appendingPathComponent(name)
        
        try FileManager.default.moveItem(atPath: path, toPath: destinationPath)
    }

    @discardableResult
    public func copy(to parent: any Directory, overwrite: Bool) throws -> any Directory {
        let destinationPath = (parent.path as NSString).appendingPathComponent(name)

        let sourcePath = copySourcePath
        var isDir: ObjCBool = false

        // Without a trailing slash, copyItem would also copy a regular file or a dangling symlink.
        guard FileManager.default.fileExists(atPath: sourcePath, isDirectory: &isDir), isDir.boolValue else {
            throw FileSystemError.directoryNotFound(path)
        }

        try performCopy(from: sourcePath, to: destinationPath, overwrite: overwrite)

        return DefaultDirectory(path: destinationPath)
    }

    public func containsFile(named name: String) -> Bool {
        guard isSingleComponent(name) else {
            return false
        }

        let filePath = (path as NSString).appendingPathComponent(name)
        var isDir: ObjCBool = false
        
        return FileManager.default.fileExists(atPath: filePath, isDirectory: &isDir) && !isDir.boolValue
    }

    public func subdirectory(named name: String) throws -> any Directory {
        try validateName(name)

        let subdirPath = (path as NSString).appendingPathComponent(name)
        var isDir: ObjCBool = false

        guard FileManager.default.fileExists(atPath: subdirPath, isDirectory: &isDir), isDir.boolValue else {
            throw FileSystemError.directoryNotFound(subdirPath)
        }

        return DefaultDirectory(path: subdirPath)
    }

    public func createSubdirectory(named name: String) throws -> any Directory {
        try validateName(name)

        let subdirPath = (path as NSString).appendingPathComponent(name)
        try FileManager.default.createDirectory(atPath: subdirPath, withIntermediateDirectories: false)
        
        return DefaultDirectory(path: subdirPath)
    }

    public func createSubfolderIfNeeded(named name: String) throws -> any Directory {
        try validateName(name)

        let subdirPath = (path as NSString).appendingPathComponent(name)
        var isDir: ObjCBool = false

        if FileManager.default.fileExists(atPath: subdirPath, isDirectory: &isDir), isDir.boolValue {
            return DefaultDirectory(path: subdirPath)
        }

        try FileManager.default.createDirectory(atPath: subdirPath, withIntermediateDirectories: true)
        
        return DefaultDirectory(path: subdirPath)
    }

    public func deleteFile(named name: String) throws {
        try validateName(name)

        let filePath = (path as NSString).appendingPathComponent(name)
        try FileManager.default.removeItem(atPath: filePath)
    }

    @discardableResult
    public func createFile(named name: String, contents: String) throws -> String {
        try validateName(name)

        let filePath = (path as NSString).appendingPathComponent(name)
        try contents.write(toFile: filePath, atomically: true, encoding: .utf8)
        
        return filePath
    }

    @discardableResult
    public func copyFile(named name: String, to destination: any Directory, overwrite: Bool) throws -> String {
        try validateName(name)

        let sourcePath = (path as NSString).appendingPathComponent(name)
        let destinationPath = (destination.path as NSString).appendingPathComponent(name)

        try performCopy(from: sourcePath, to: destinationPath, overwrite: overwrite)

        return destinationPath
    }

    public func fileContentsEqual(named name: String, in other: any Directory) throws -> Bool {
        try validateName(name)

        let filePath = (path as NSString).appendingPathComponent(name)

        guard containsFile(named: name) else {
            throw FileSystemError.fileNotFound(filePath)
        }

        let otherPath = (other.path as NSString).appendingPathComponent(name)

        return FileManager.default.contentsEqual(atPath: filePath, andPath: otherPath)
    }

    public func readFile(named name: String) throws -> String {
        try validateName(name)

        let filePath = (path as NSString).appendingPathComponent(name)

        guard FileManager.default.fileExists(atPath: filePath) else {
            throw FileSystemError.fileNotFound(filePath)
        }

        return try String(contentsOfFile: filePath, encoding: .utf8)
    }

    public func findFiles(withExtension ext: String?, recursive: Bool) throws -> [String] {
        let fm = FileManager.default

        if recursive {
            guard let enumerator = fm.enumerator(atPath: path) else {
                return []
            }
            
            var results: [String] = []

            while let item = enumerator.nextObject() as? String {
                let fullPath = (path as NSString).appendingPathComponent(item)
                var isDir: ObjCBool = false
                fm.fileExists(atPath: fullPath, isDirectory: &isDir)

                if !isDir.boolValue {
                    if let ext {
                        if (item as NSString).pathExtension == ext {
                            results.append(fullPath)
                        }
                    } else {
                        results.append(fullPath)
                    }
                }
            }

            return results
        } else {
            let contents = try fm.contentsOfDirectory(atPath: path)

            return contents.compactMap { itemName in
                let fullPath = (path as NSString).appendingPathComponent(itemName)
                var isDir: ObjCBool = false
                fm.fileExists(atPath: fullPath, isDirectory: &isDir)
                guard !isDir.boolValue else { return nil }

                if let ext {
                    guard (itemName as NSString).pathExtension == ext else { return nil }
                }

                return fullPath
            }
        }
    }
}

// MARK: - Internal Helpers
extension DefaultDirectory {
    /// The source path `copy(to:overwrite:)` hands to `FileManager.copyItem`.
    ///
    /// It must not end in `/`. When the running app is built for macOS 26 or later,
    /// `copyItem` from a slash-ending folder path also writes each top-level item
    /// beside the copy as `<name><item>`. Resolving symlinks drops the trailing slash
    /// while still copying a linked folder's contents rather than the link itself,
    /// and leaves `/` as `/`.
    ///
    /// The OS picks that behavior from the main executable's deployment target, so the
    /// test runner can't reproduce it; tests check this path directly instead.
    var copySourcePath: String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }
}

// MARK: - Private Methods
private extension DefaultDirectory {
    /// Returns whether `name` is a single path component.
    func isSingleComponent(_ name: String) -> Bool {
        return !name.contains("/")
    }

    /// Throws ``FileSystemError/invalidName(_:)`` when `name` is not a single path component.
    func validateName(_ name: String) throws {
        guard isSingleComponent(name) else {
            throw FileSystemError.invalidName(name)
        }
    }

    /// Copies an item, removing an existing destination first when `overwrite` is `true`.
    /// The existence check matters: `removeItem` throws when the path is absent.
    func performCopy(from sourcePath: String, to destinationPath: String, overwrite: Bool) throws {
        let fm = FileManager.default

        if overwrite, fm.fileExists(atPath: destinationPath) {
            try fm.removeItem(atPath: destinationPath)
        }

        try fm.copyItem(atPath: sourcePath, toPath: destinationPath)
    }
}
