# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed
- `DefaultDirectory.copy(to:overwrite:)` no longer writes the folder's top-level items beside the copy (as `<name><item>`) in apps built for macOS 26 or later. On those targets, `FileManager.copyItem` treats a source path ending in `/` differently, and `DefaultDirectory.path` always ends in one. A directory reached through a symlink still copies the linked folder's contents. The same bug also left the copy empty when `overwrite: true` replaced an existing one

### Changed
- `DefaultDirectory.copy(to:overwrite:)` throws `FileSystemError.directoryNotFound(path)` when its source is missing, a regular file, or a broken symlink, instead of a Cocoa `NSError`

## [0.11.0] - 2026-12-03

### Added
- `FileSystem.withExclusiveLockAsync(at:_:)` takes the same advisory lock as `withExclusiveLock(at:_:)` from async code, and its closure can `await` while the lock is held. It runs in the caller's isolation (`nonisolated(nonsending)`), waits for the lock by polling instead of blocking a thread, and throws `CancellationError` if the task is cancelled while waiting. `MockFileSystem` implements it by recording `lockedPaths`, like the sync version

### Changed
- **Breaking:** `withExclusiveLock(at:_:)` is now `noasync`: calling it from an `async` function is a compile error. Replace async calls with `try await withExclusiveLockAsync(at:_:)`. Calls from synchronous code are unaffected
- **Breaking:** Custom `FileSystem` conformers must implement `withExclusiveLockAsync(at:_:)`
- **Breaking:** `swift-tools-version` is now 6.2. Upgrade to a Swift 6.2+ compiler (Xcode 26 or later) to build the package

## [0.10.1] - 2026-11-27

### Changed
- Rename the Claude Code plugin and skill from `NnFileKit` to `nn-file-kit`, now located at `Skills/nn-file-kit/`. Use `nn-file-kit` when referencing the plugin or invoking the skill

## [0.10.0] - 2026-11-11

### Added
- `FileSystem.withExclusiveLock(at:_:)` runs a closure while holding an exclusive `flock` on a lock file. `MockFileSystem` records the locked paths in `lockedPaths` without taking a real lock
- `FileSystemError.lockFailed(path:reason:)`

### Changed
- `DefaultFileSystem.readFile(at:)` now throws `FileSystemError.fileNotFound(path)` for a missing file instead of a Foundation `CocoaError`, matching `MockFileSystem` and `DefaultDirectory`. The throw is now documented on `FileSystem.readFile(at:)`
- **Breaking:** Custom `FileSystem` conformers must implement `withExclusiveLock(at:_:)`, and exhaustive `FileSystemError` switches must handle `lockFailed(path:reason:)`

### Fixed
- `MockDirectory.readFile(named:)` now throws `FileSystemError.fileNotFound` for an unconfigured file, matching `DefaultDirectory`. Tests that matched the previous undocumented `NSError` (code 3) should match `FileSystemError.fileNotFound` instead

## [0.9.2] - 2026-11-07

### Fixed
- `MockFileSystem.directory(at:)` and `MockDirectory.subdirectory(named:)` now throw `FileSystemError.directoryNotFound` for a missing directory, matching `DefaultFileSystem` and `DefaultDirectory`. Tests that matched the previous undocumented `NSError` codes (`MockFileSystem` code 1, `MockDirectory` code 2) should match `FileSystemError.directoryNotFound` instead

## [0.9.1] - 2026-10-20

### Added
- `NnFileTesting` now re-exports `NnFileKit`, making its public APIs available with just `import NnFileTesting`

## [0.9.0] - 2026-10-15

### Added
- Add `Sendable` conformance to `CopiedDirectory` and `CopiedFile` so recorded copy operations can cross concurrency boundaries

### Changed
- **Breaking:** Raise the declared minimum deployment targets to macOS 15 and iOS 18. Update consuming projects' deployment targets accordingly
- **Breaking:** `Directory` and `FileSystem` now inherit `Sendable`, allowing their values to cross concurrency boundaries. Update custom conformers to satisfy `Sendable` requirements
- **Breaking:** `MockDirectory` and `MockFileSystem` are now `Sendable` structs with synchronized mutable state shared across copies. Replace class-only usage such as identity comparisons or weak references with assertions on their exposed state
- **Breaking:** Remove `DefaultFileSystem(fileManager:)`; use `DefaultFileSystem()`, which uses `FileManager.default`, or provide a custom `FileSystem` implementation when different behavior is needed

## [0.8.0] - 2026-09-13

### Added
- Add `Directory.copy(to:overwrite:)` and `copyFile(named:to:overwrite:)` for copying directory trees and files with explicit overwrite control
- Add `Directory.fileContentsEqual(named:in:)` for comparing file bytes across directories
- Add `FileSystem.createDirectory(at:)` for returning or creating an absolute directory path and any missing intermediates
- Add `Directory.subdirectory(atRelativePath:)` and `createSubdirectory(atRelativePath:)` for accessing or creating nested relative paths
- Add `MockDirectory.copiedToParents` and `copiedFiles` records for asserting copy operations

### Changed
- **Breaking:** Custom `Directory` and `FileSystem` conformers must implement the new copy, file-comparison, and absolute directory-creation requirements
- **Breaking:** `Directory` methods with `named:` parameters now accept only a single path component, throwing `FileSystemError.invalidName` for names containing `/` while predicates return `false`. Use the new `atRelativePath:` methods for nested directories
- `MockDirectory.createSubdirectory(named:)` now throws when the subdirectory already exists; use `createSubfolderIfNeeded(named:)` for get-or-create behavior

## [0.7.0] - 2026-08-16

### Added
- Add `throwError` flag to `MockFileSystem` and `MockDirectory` for exercising error paths
- Add `fileContentsToRead` to `MockFileSystem` for stubbing `readFile(at:)` by path
- Add `writtenFilePath` and `writtenFileContents` to `MockFileSystem` for verifying writes

### Changed
- `MockDirectory.createSubdirectory(named:)` now registers the new subdirectory in `subdirectories`
- **Breaking:** `MockDirectory(autoCreateSubdirectories:)` now defaults to `false`, so `subdirectory(named:)` throws for unknown names instead of synthesizing one
- The `NnFileKit` Claude Code skill now ships from this repo (`Skills/NnFileKit/`) via the `nn-swift-skills` marketplace instead of `nelix-swift-tools`. Existing installs must be reinstalled from the new marketplace

### Fixed
- Add missing `NnFileTesting` dependency to the `NnFileKitTests` target, which prevented the test suite from compiling
- `MockFileSystem.readFile(at:)` now throws `FileSystemError.fileNotFound` instead of an opaque `NSError`

## [0.6.0] - 2026-03-22

### Added
- Add NnConfigKit module for managing JSON configuration files with type-safe read/write support
- Add `JSONEncoder.prettyOutput()` convenience method for formatted JSON encoding

### Fixed
- Fix typo in README dependency name (`NnFileTesing` → `NnFileTesting`)

[Unreleased]: https://github.com/nikolainobadi/NnFileKit/compare/0.11.0...HEAD
[0.11.0]: https://github.com/nikolainobadi/NnFileKit/compare/0.10.1...0.11.0
[0.10.1]: https://github.com/nikolainobadi/NnFileKit/compare/0.10.0...0.10.1
[0.10.0]: https://github.com/nikolainobadi/NnFileKit/compare/0.9.2...0.10.0
[0.9.2]: https://github.com/nikolainobadi/NnFileKit/compare/0.9.1...0.9.2
[0.9.1]: https://github.com/nikolainobadi/NnFileKit/compare/0.9.0...0.9.1
[0.9.0]: https://github.com/nikolainobadi/NnFileKit/compare/0.8.0...0.9.0
[0.8.0]: https://github.com/nikolainobadi/NnFileKit/compare/0.7.0...0.8.0
[0.7.0]: https://github.com/nikolainobadi/NnFileKit/compare/0.6.0...0.7.0
[0.6.0]: https://github.com/nikolainobadi/NnFileKit/compare/0.5.0...0.6.0
