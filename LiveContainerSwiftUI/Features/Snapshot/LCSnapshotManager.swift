//
//  LCSnapshotManager.swift
//  LiveContainerSwiftUI
//
//  Snapshots contain host-readable container files plus a checksummed manifest.
//  Identity files (Info.plist, LCAppInfo.plist, LCContainerInfo.plist, lock
//  files) are never copied back. Restore verifies every file before overwriting
//  and requires explicit confirmation in the UI.
//

import Foundation

struct LCSnapshotFile: Codable, Identifiable {
    var path: String
    var size: Int64
    var sha256: String

    var id: String { path }
}

struct LCSnapshotManifest: Codable {
    var formatVersion: Int = 1
    var createdAt: Date
    var appKey: String
    var appName: String
    var bundleID: String
    var containerFolders: [String]
    var sharedFolders: [String: Bool] = [:]
    var files: [LCSnapshotFile]
    var excludedNote: String?
}

struct LCSnapshotAppInfo {
    var appKey: String
    var appName: String
    var bundleID: String
    var containerFolders: [String]
    var sharedFolders: [String: Bool] = [:]
}

struct LCRestoreResult {
    var restored: Int
    var skipped: Int
    var messages: [String]
}

enum LCSnapshotError: LocalizedError {
    case checksumMismatch
    case invalidManifest
    case inaccessibleData

    var errorDescription: String? {
        switch self {
        case .checksumMismatch: return "Snapshot checksum does not match. Restore was cancelled."
        case .invalidManifest: return "The snapshot manifest is missing or invalid."
        case .inaccessibleData: return "No readable container data was found for this app."
        }
    }
}

enum LCSnapshotManager {
    private static let maxFiles = 20_000
    private static let maxBytes: Int64 = 500 * 1024 * 1024
    private static let excludedNames: Set<String> = [
        "Info.plist", "LCAppInfo.plist", "LCContainerInfo.plist", "containerLock.plist"
    ]

    static var rootDirectory: URL {
        LCPath.docPath.appendingPathComponent("Snapshots", isDirectory: true)
    }

    static func create(appInfo: LCSnapshotAppInfo) async throws -> LCSnapshotRecord {
        try await Task.detached(priority: .utility) {
            try createSync(appInfo: appInfo)
        }.value
    }

    private static func createSync(appInfo: LCSnapshotAppInfo) throws -> LCSnapshotRecord {
        let fm = FileManager.default
        let id = UUID()
        let appDirectory = rootDirectory
            .appendingPathComponent(Self.safeComponent(appInfo.appKey), isDirectory: true)
        let snapshotDir = appDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
        try fm.createDirectory(at: snapshotDir, withIntermediateDirectories: true)

        var files: [LCSnapshotFile] = []
        var totalBytes: Int64 = 0
        var excluded = "Identity files and lock files are excluded."
        var truncated = false

        for folder in appInfo.containerFolders where !folder.isEmpty {
            guard let root = containerDirectory(for: folder) else { continue }
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                options: [],
                errorHandler: nil
            ) else { continue }
            for case let fileURL as URL in enumerator {
                guard files.count < maxFiles, totalBytes < maxBytes else { truncated = true; break }
                let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values?.isRegularFile == true, values?.isSymbolicLink != true else { continue }
                let relative = fileURL.path.replacingOccurrences(of: root.path + "/", with: "")
                guard !excludedNames.contains((relative as NSString).lastPathComponent) else { continue }
                let size = LCFileHelper.fileSize(at: fileURL)
                guard let hash = LCFileHelper.sha256File(at: fileURL) else { continue }
                let archivePath = "data/\(folder)/\(relative)"
                let staged = snapshotDir.appendingPathComponent(archivePath)
                try fm.createDirectory(at: staged.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: fileURL, to: staged)
                files.append(LCSnapshotFile(path: archivePath, size: size, sha256: hash))
                totalBytes += size
            }
        }

        if files.isEmpty {
            try? fm.removeItem(at: snapshotDir)
            throw LCSnapshotError.inaccessibleData
        }
        if truncated {
            excluded += " Snapshot stopped at \(maxFiles) files or \(LCFileHelper.formattedSize(maxBytes)); remaining files were not backed up."
        }

        let manifest = LCSnapshotManifest(
            createdAt: Date(),
            appKey: appInfo.appKey,
            appName: appInfo.appName,
            bundleID: appInfo.bundleID,
            containerFolders: appInfo.containerFolders,
            sharedFolders: appInfo.sharedFolders,
            files: files,
            excludedNote: excluded
        )
        let manifestURL = snapshotDir.appendingPathComponent("manifest.json")
        try JSONEncoder().encode(manifest).write(to: manifestURL, options: .atomic)

        let archiveURL = appDirectory.appendingPathComponent("\(id.uuidString).tar")
        var entries: [(String, URL)] = [("manifest.json", manifestURL)]
        for file in files {
            entries.append((file.path, snapshotDir.appendingPathComponent(file.path)))
        }
        try LCTarArchive.write(files: entries, to: archiveURL)
        guard let checksum = LCFileHelper.sha256File(at: archiveURL) else {
            throw LCSnapshotError.invalidManifest
        }

        return LCSnapshotRecord(
            id: id,
            appKey: appInfo.appKey,
            appName: appInfo.appName,
            createdAt: manifest.createdAt,
            archivePath: archiveURL.path,
            manifestPath: manifestURL.path,
            checksum: checksum,
            size: LCFileHelper.fileSize(at: archiveURL),
            itemCount: files.count,
            includesAccessibleData: true,
            excludedNote: manifest.excludedNote
        )
    }

    static func manifest(for record: LCSnapshotRecord) -> LCSnapshotManifest? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: record.manifestPath)) else { return nil }
        return try? JSONDecoder().decode(LCSnapshotManifest.self, from: data)
    }

    static func compare(lhs: LCSnapshotRecord, rhs: LCSnapshotRecord) -> [String] {
        guard let a = manifest(for: lhs), let b = manifest(for: rhs) else {
            return ["One or both manifest files are missing. Comparison is unavailable."]
        }
        var changes: [String] = []
        if a.createdAt != b.createdAt { changes.append("Created: \(a.createdAt.lcDisplayString) → \(b.createdAt.lcDisplayString)") }
        let before = Dictionary(uniqueKeysWithValues: a.files.map { ($0.path, $0.sha256) })
        let after = Dictionary(uniqueKeysWithValues: b.files.map { ($0.path, $0.sha256) })
        let added = Set(after.keys).subtracting(before.keys)
        let removed = Set(before.keys).subtracting(after.keys)
        let modified = Set(before.keys).intersection(Set(after.keys)).filter { before[$0] != after[$0] }
        if !added.isEmpty { changes.append("\(added.count) file(s) added") }
        if !removed.isEmpty { changes.append("\(removed.count) file(s) removed") }
        if !modified.isEmpty { changes.append("\(modified.count) file(s) changed content") }
        changes.append("Files: \(a.files.count) → \(b.files.count)")
        changes.append("Data size: \(LCFileHelper.formattedSize(a.files.reduce(0) { $0 + $1.size })) → \(LCFileHelper.formattedSize(b.files.reduce(0) { $0 + $1.size }))")
        return changes
    }

    static func restore(record: LCSnapshotRecord) async throws -> LCRestoreResult {
        try await Task.detached(priority: .utility) {
            try restoreSync(record: record)
        }.value
    }

    private static func restoreSync(record: LCSnapshotRecord) throws -> LCRestoreResult {
        let fm = FileManager.default
        let archive = URL(fileURLWithPath: record.archivePath)
        guard fm.fileExists(atPath: archive.path) else { throw LCSnapshotError.inaccessibleData }
        guard let checksum = LCFileHelper.sha256File(at: archive), checksum == record.checksum else {
            throw LCSnapshotError.checksumMismatch
        }
        let work = fm.temporaryDirectory.appendingPathComponent("LCSnapshotRestore-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        _ = try LCTarArchive.extract(from: archive, to: work)

        guard let data = try? Data(contentsOf: work.appendingPathComponent("manifest.json")),
              let manifest = try? JSONDecoder().decode(LCSnapshotManifest.self, from: data) else {
            throw LCSnapshotError.invalidManifest
        }

        var result = LCRestoreResult(restored: 0, skipped: 0, messages: [])
        for file in manifest.files {
            let staged = work.appendingPathComponent(file.path)
            guard fm.fileExists(atPath: staged.path), LCFileHelper.sha256File(at: staged) == file.sha256 else {
                result.skipped += 1
                result.messages.append("Skipped \(file.path): content checksum did not match.")
                continue
            }
            let components = file.path.split(separator: "/").map(String.init)
            guard components.count >= 3, components[0] == "data" else {
                result.skipped += 1
                result.messages.append("Skipped \(file.path): unexpected path.")
                continue
            }
            let folder = components[1]
            let fileName = components[components.count - 1]
            let intermediates = components[2..<(components.count - 1)]
            let isShared = manifest.sharedFolders[folder] ?? false
            let preferredRoot = isShared ? LCPath.lcGroupDataPath : LCPath.dataPath
            let fallbackRoot = isShared ? LCPath.dataPath : LCPath.lcGroupDataPath
            let container = preferredRoot.appendingPathComponent(folder)
            let base = fm.fileExists(atPath: container.path)
                ? container
                : fallbackRoot.appendingPathComponent(folder)
            guard fm.fileExists(atPath: base.path) else {
                result.skipped += 1
                result.messages.append("Skipped \(file.path): container folder no longer exists.")
                continue
            }
            var target = base
            for part in intermediates { target = target.appendingPathComponent(part) }
            target = target.appendingPathComponent(fileName)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: target.path) {
                try fm.removeItem(at: target)
            }
            try fm.copyItem(at: staged, to: target)
            result.restored += 1
        }
        if result.skipped > 0 {
            result.messages.append("\(result.skipped) file(s) were skipped. Nothing outside existing container folders was created.")
        }
        return result
    }

    static func importArchive(from url: URL) async throws -> LCSnapshotRecord {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let id = UUID()
        let destination = rootDirectory.appendingPathComponent("\(id.uuidString).tar")
        try fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try fm.copyItem(at: url, to: destination)
        do {
            let work = fm.temporaryDirectory.appendingPathComponent("LCSnapshotImport-\(id.uuidString)", isDirectory: true)
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: work) }
            _ = try LCTarArchive.extract(from: destination, to: work)
            guard let data = try? Data(contentsOf: work.appendingPathComponent("manifest.json")),
                  let manifest = try? JSONDecoder().decode(LCSnapshotManifest.self, from: data),
                  manifest.formatVersion == 1 else { throw LCSnapshotError.invalidManifest }
            guard let checksum = LCFileHelper.sha256File(at: destination) else { throw LCSnapshotError.invalidManifest }
            let manifestDir = rootDirectory
                .appendingPathComponent(SafeName.component(manifest.appKey), isDirectory: true)
                .appendingPathComponent(id.uuidString, isDirectory: true)
            try fm.createDirectory(at: manifestDir, withIntermediateDirectories: true)
            try data.write(to: manifestDir.appendingPathComponent("manifest.json"), options: .atomic)
            return LCSnapshotRecord(
                id: id,
                appKey: manifest.appKey,
                appName: manifest.appName,
                createdAt: manifest.createdAt,
                archivePath: destination.path,
                manifestPath: manifestDir.appendingPathComponent("manifest.json").path,
                checksum: checksum,
                size: LCFileHelper.fileSize(at: destination),
                itemCount: manifest.files.count,
                includesAccessibleData: true,
                excludedNote: manifest.excludedNote
            )
        } catch {
            try? fm.removeItem(at: destination)
            throw error
        }
    }

    static func delete(record: LCSnapshotRecord) {
        let fm = FileManager.default
        try? fm.removeItem(at: URL(fileURLWithPath: record.archivePath))
        try? fm.removeItem(at: URL(fileURLWithPath: record.manifestPath).deletingLastPathComponent())
    }

    private static func safeComponent(_ text: String) -> String {
        SafeName.component(text)
    }

    private static func containerDirectory(for folder: String) -> URL? {
        let fm = FileManager.default
        let candidates = [LCPath.dataPath, LCPath.lcGroupDataPath].map { $0.appendingPathComponent(folder) }
        return candidates.first { fm.fileExists(atPath: $0.path) }
    }
}

enum SafeName {
    static func component(_ text: String) -> String {
        let allowed = text.map { character -> String in
            let scalar = character.unicodeScalars.first?.value ?? 0
            if (scalar >= 65 && scalar <= 90) || (scalar >= 97 && scalar <= 122) ||
                (scalar >= 48 && scalar <= 57) || scalar == 45 || scalar == 95 || scalar == 46 {
                return String(character)
            }
            return "_"
        }
        let result = allowed.joined()
        return result.isEmpty ? "unknown" : String(result.prefix(120))
    }
}
