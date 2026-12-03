# NnFileKit

![Swift 6.2](https://img.shields.io/badge/Swift-6.2-orange.svg)
![macOS](https://img.shields.io/badge/macOS-15.0+-blueviolet.svg)
![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey.svg)

## Overview

A lightweight Swift package providing protocol-based abstractions for file system operations and JSON configuration management. NnFileKit decouples your code from `FileManager` through the `FileSystem` and `Directory` protocols, making file operations easy to test with the included mock implementations. The `NnConfigKit` module builds on these protocols to provide generic, testable JSON configuration file management.

## Features

- **Protocol-driven design** — `FileSystem` and `Directory` protocols abstract all file operations
- **Full directory management** — create nested paths, copy, move, delete, and traverse directories
- **File operations** — read, write, create, copy, compare, delete, and search files by extension
- **Exclusive file locking** — run work while holding an advisory lock with `FileSystem.withExclusiveLock(at:_:)` from synchronous code, or `withExclusiveLockAsync(at:_:)` when the work needs to `await`
- **Recursive file search** — find files with optional extension filtering across nested directories
- **Desktop and home directory access** — convenient accessors for common locations
- **Trash support** — move items to trash instead of permanent deletion
- **Generic config management** — `NnConfigManager<Config: Codable>` for type-safe JSON configuration files
- **Nested config files** — create, append, remove, and delete files within config directory hierarchies
- **Sendable conformance** — `FileSystem` and `Directory` require `Sendable`, including their default implementations and mocks, for Swift 6 strict concurrency
- **Shared test doubles** — `MockFileSystem` and `MockDirectory` ship as a separate `NnFileTesting` library
- **Error injection** — a single `throwError` flag makes every throwing mock operation fail, for exercising error paths

## Requirements

- Swift 6.2+
- macOS 15.0+

## Installation

### Swift Package Manager

Add the package to your `Package.swift`:

```swift
.package(url: "https://github.com/nikolainobadi/NnFileKit.git", from: "0.11.0")
```

Then include the libraries you need in your target:

```swift
.target(
    name: "YourTarget",
    dependencies: [
        .product(name: "NnFileKit", package: "NnFileKit"),
        .product(name: "NnConfigKit", package: "NnFileKit"),
    ]
)
```

For test targets, add the testing library:

```swift
.testTarget(
    name: "YourTests",
    dependencies: [
        .product(name: "NnFileTesting", package: "NnFileKit")
    ]
)
```

## Usage

### Working with the File System

```swift
import NnFileKit

let fileSystem = DefaultFileSystem()

// Access directories
let home = fileSystem.homeDirectory
let desktop = try fileSystem.desktopDirectory()
let projectDir = try fileSystem.directory(at: "/path/to/project")
let outputDir = try fileSystem.createDirectory(at: "/path/to/project/build/output")

// Read and write files
let contents = try fileSystem.readFile(at: "/path/to/file.txt")
try fileSystem.writeFile(at: "/path/to/output.txt", contents: "Hello, world!")

// Move to trash
try fileSystem.moveToTrash(at: "/path/to/unwanted-file.txt")
```

`DefaultFileSystem.readFile(at:)` throws `FileSystemError.fileNotFound` with the requested path when the file does not exist.

Use `try fileSystem.withExclusiveLock(at: lockPath) { /* synchronous work */ }` to run work under an exclusive advisory lock. The lock file's parent directory must already exist. `DefaultFileSystem` creates the lock file if needed and leaves it in place after releasing the lock, including when the closure throws. The lock is not reentrant. Failure to open or lock the file throws `FileSystemError.lockFailed(path:reason:)`; errors from the closure pass through unchanged. Custom `FileSystem` conformers must implement `withExclusiveLock(at:_:)` and `withExclusiveLockAsync(at:_:)`.

`withExclusiveLock(at:_:)` blocks the calling thread while it waits, so it is marked `noasync`: calling it from an `async` function is a compile error. From async code, use `try await fileSystem.withExclusiveLockAsync(at: lockPath) { /* async work */ }`. It takes the same lock, runs the closure in the caller's isolation, and lets the closure `await` while the lock is held. It waits without blocking a thread by retrying the lock with backoff from 5 ms up to 100 ms. Sleep tolerance and task scheduling can delay the next attempt further, and a waiter can lose to callers blocked in the synchronous method. Cancelling the task while it waits throws `CancellationError`. On one actor, don't take the synchronous lock on a path while a task on that actor holds the async lock on the same path; the two calls deadlock.

### Working with Directories

```swift
let dir = DefaultDirectory(path: "/path/to/directory")

// File operations
try dir.createFile(named: "config.json", contents: "{}")
let data = try dir.readFile(named: "config.json")

// Subdirectory management
let sub = try dir.createSubdirectory(named: "output")
let existing = try dir.createSubfolderIfNeeded(named: "cache")
let nested = try dir.createSubdirectory(atRelativePath: "build/reports")

// Copy and compare files
try dir.copyFile(named: "config.json", to: sub, overwrite: true)
let matches = try dir.fileContentsEqual(named: "config.json", in: sub)
try dir.deleteFile(named: "config.json")

// Search
let swiftFiles = try dir.findFiles(withExtension: "swift", recursive: true)
```

### Managing JSON Configurations

```swift
import NnConfigKit

struct AppConfig: Codable {
    var theme: String
    var maxRetries: Int
}

// Create a manager (configs stored at ~/.config/NnConfigList/MyApp/)
let manager = NnConfigManager<AppConfig>(projectName: "MyApp")

// Save and load
try manager.saveConfig(AppConfig(theme: "dark", maxRetries: 3))
let config = try manager.loadConfig()

// Nested config files within the config directory
try manager.saveNestedConfigFile(contents: "key=value", nestedFilePath: "settings/overrides.txt")
try manager.appendTextToNestedConfigFileIfNeeded(text: "new_key=new_value", nestedFilePath: "settings/overrides.txt")
try manager.removeTextFromNestedConfigFile(text: "key=value", nestedFilePath: "settings/overrides.txt")
try manager.deletedNestedConfigFile(nestedFilePath: "settings/overrides.txt")
```

### Testing with Mocks

`NnFileTesting` re-exports `NnFileKit`, so `import NnFileTesting` also makes core types such as `FileSystem` and `Directory` available without a separate `import NnFileKit`.

`MockFileSystem` and `MockDirectory` are `Sendable` structs. Copies of a mock share lock-protected state, so calls recorded through one copy are visible through the others.

Missing directory lookups through `MockFileSystem.directory(at:)` and `MockDirectory.subdirectory(named:)` throw `FileSystemError.directoryNotFound` with the missing directory's path. Explicit error-injection flags still throw their mock errors.

Missing file reads through `MockFileSystem.readFile(at:)` and `MockDirectory.readFile(named:)` throw `FileSystemError.fileNotFound` with the missing file's full path.

`MockFileSystem.withExclusiveLock(at:_:)` records the path in `lockedPaths` and runs the closure without taking a real file lock. The closure can call other mock methods. `withExclusiveLockAsync(at:_:)` behaves the same and awaits the closure. With `throwError: true`, either method throws before recording the path or running the closure.

```swift
import NnFileTesting

let mockDir = MockDirectory(path: "/fake/path", containedFiles: ["data.json"])
mockDir.fileContents["data.json"] = "{\"key\": \"value\"}"

let mockFS = MockFileSystem(
    homeDirectory: MockDirectory(path: "/Users/Test"),
    currentDirectory: mockDir
)

// Use mockFS anywhere a FileSystem is expected
// NnConfigManager accepts a FileSystem for testability
let manager = NnConfigManager<MyConfig>(
    projectName: "TestProject",
    configFolderPath: "/Users/Test/configs",
    fileSystem: mockFS
)
```

Writes are recorded without any directory wiring, and reads can be stubbed by absolute path:

```swift
let fs = MockFileSystem(fileContentsToRead: ["/etc/app.conf": "debug=1"])

#expect(try fs.readFile(at: "/etc/app.conf") == "debug=1")

try fs.writeFile(at: "/out/report.txt", contents: "done")
#expect(fs.writtenFilePath == "/out/report.txt")
#expect(fs.writtenFileContents == "done")
```

Pass `throwError: true` to either mock to make every throwing operation fail:

```swift
let failing = MockDirectory(path: "/broken", throwError: true)

#expect(throws: (any Error).self) {
    try failing.createFile(named: "x.txt", contents: "")
}
```

## Architecture

NnFileKit is organized into three library products:

| Module | Purpose |
|--------|---------|
| **NnFileKit** | Core protocols (`FileSystem`, `Directory`) and their `FileManager`-backed implementations (`DefaultFileSystem`, `DefaultDirectory`) |
| **NnConfigKit** | Generic JSON configuration management (`NnConfigManager<Config>`) built on `NnFileKit` protocols |
| **NnFileTesting** | Shared test doubles (`MockFileSystem`, `MockDirectory`) for consumer test targets |

## License

MIT License. See [LICENSE](LICENSE) for details.

## Contributing

Contributions are welcome. Please open an issue or submit a pull request.
