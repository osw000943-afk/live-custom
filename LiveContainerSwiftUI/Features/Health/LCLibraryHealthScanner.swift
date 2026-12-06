//
//  LCLibraryHealthScanner.swift
//  LiveContainerSwiftUI
//
//  Read-only App Library diagnostics. It reports findings and suggestions; it
//  never deletes apps, files, backups or containers.
//

import Foundation

struct LCAppScanSnapshot {
    var key: String
    var name: String
    var bundleID: String
    var version: String
    var relativePath: String?
    var bundlePath: String?
    var isShared: Bool
    var iconFiles: [String]
    var containerFolders: [String]
}

enum LCLibraryHealthScanner {
    static func snapshot(_ apps: [LCAppModel]) -> [LCAppScanSnapshot] {
        apps.map { app in
            let info = (app.appInfo.info() as? [String: Any]) ?? [:]
            let icons = (info["CFBundleIconFiles"] as? [String]) ?? []
            return LCAppScanSnapshot(
                key: LCLaunchCoordinator.appKey(for: app),
                name: app.displayName,
                bundleID: app.bundleIdentifier,
                version: app.version,
                relativePath: app.appInfo.relativeBundlePath,
                bundlePath: app.appInfo.bundlePath(),
                isShared: app.uiIsShared,
                iconFiles: icons,
                containerFolders: app.uiContainers.map(\.folderName)
            )
        }
    }

    static func scan(snapshots: [LCAppScanSnapshot], state: LCFeatureState) async -> LCHealthReport {
        let fm = FileManager.default
        var issues: [LCHealthIssue] = []

        func add(_ status: LCHealthStatus, _ title: String, _ detail: String, _ suggestion: String, key: String? = nil, name: String? = nil) {
            issues.append(LCHealthIssue(
                id: UUID(),
                status: status,
                title: title,
                detail: detail,
                suggestion: suggestion,
                appKey: key,
                appName: name
            ))
        }

        var seenKeys: Set<String> = []
        for app in snapshots {
            if !seenKeys.insert(app.key).inserted {
                add(.needsInspection, "Duplicate app record", "\(app.name) appears more than once in the library lists.", "Inspect both records in App Details before removing anything.", key: app.key, name: app.name)
            }

            guard let path = app.bundlePath, !path.isEmpty else {
                add(.needsInspection, "Missing bundle path", "\(app.name) has no readable bundle path.", "Open App Details and inspect the app; do not delete data blindly.", key: app.key, name: app.name)
                continue
            }
            let bundleURL = URL(fileURLWithPath: path)
            let infoURL = bundleURL.appendingPathComponent("Info.plist")
            let customInfoURL = bundleURL.appendingPathComponent("LCAppInfo.plist")
            if !fm.fileExists(atPath: infoURL.path) || !fm.fileExists(atPath: customInfoURL.path) {
                add(.needsInspection, "App record is incomplete", "\(app.name) is missing Info.plist or LCAppInfo.plist at \(path).", "Inspect the bundle. Restore from your own copy if needed.", key: app.key, name: app.name)
            }

            if app.name.isEmpty || app.bundleID.isEmpty || app.version.isEmpty || app.bundleID == "unknown" || app.version == "unknown" {
                add(.warning, "Missing metadata", "Name, Bundle ID or version is empty for \(app.name).", "Open App Details and check the original IPA metadata.", key: app.key, name: app.name)
            }

            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-"))
            if app.bundleID.isEmpty || app.bundleID.unicodeScalars.contains(where: { !allowed.contains($0) }) || !app.bundleID.contains(".") {
                add(.warning, "Unusual Bundle ID", "\(app.bundleID) for \(app.name) is empty, lacks a dot separator, or contains unexpected characters.", "Verify the IPA before re-signing or reinstalling.", key: app.key, name: app.name)
            }

            if !app.iconFiles.isEmpty {
                let found = app.iconFiles.contains { icon in
                    fm.fileExists(atPath: bundleURL.appendingPathComponent(icon).path)
                }
                if !found {
                    add(.warning, "Icon file not found", "Declared icons for \(app.name) were not found in the bundle.", "The generated icon cache may still work. Inspect the bundle if the app tile stays blank.", key: app.key, name: app.name)
                }
            }

            for folder in app.containerFolders where !folder.isEmpty {
                let primary = LCPath.dataPath.appendingPathComponent(folder)
                let shared = LCPath.lcGroupDataPath.appendingPathComponent(folder)
                if !fm.fileExists(atPath: primary.path) && !fm.fileExists(atPath: shared.path) {
                    add(.warning, "Container folder not found", "Container \(folder) referenced by \(app.name) does not exist on disk.", "Containers are created on first launch. Inspect before making changes.", key: app.key, name: app.name)
                }
            }
        }

        var hashGroups: [String: [LCIPAImportRecord]] = [:]
        for record in state.ipaHistory where !record.sha256.isEmpty {
            hashGroups[record.sha256, default: []].append(record)
        }
        for (hash, records) in hashGroups where records.count > 1 {
            add(.warning, "Duplicate IPA by hash", "\(records.count) records share SHA-256 \(hash).", "Keep one copy if you no longer need the others. No file is removed by this scan.")
        }

        let backupDir = LCPath.docPath.appendingPathComponent("Backups", isDirectory: true)
        let backupFiles = (try? fm.contentsOfDirectory(atPath: backupDir.path)) ?? []
        let installedPaths = Set(snapshots.compactMap(\.relativePath))
        for file in backupFiles where file.hasSuffix(".json") {
            guard let data = try? Data(contentsOf: backupDir.appendingPathComponent(file)),
                  let backup = try? JSONDecoder().decode(LCBackupFile.self, from: data) else { continue }
            let orphans = backup.payload.apps.filter { record in
                guard let relative = record.relativePath else { return false }
                return !installedPaths.contains(relative)
            }
            if !orphans.isEmpty {
                add(.warning, "Backup has unlinked records", "\(file) references \(orphans.count) app path(s) not present in the library.", "Backups are snapshots in time. Keep old backups unless you no longer need them.")
            }
        }

        let temp = URL(fileURLWithPath: NSTemporaryDirectory())
        let tempContents = (try? fm.contentsOfDirectory(atPath: temp.path)) ?? []
        let payloadExists = tempContents.contains("Payload")
        let workshopLeftovers = tempContents.filter { $0.hasPrefix("LCIPAWorkshop-") }
        if payloadExists || !workshopLeftovers.isEmpty {
            var detailParts: [String] = []
            if payloadExists { detailParts.append("Payload extraction folder") }
            if !workshopLeftovers.isEmpty { detailParts.append("\(workshopLeftovers.count) IPA workshop folder(s)") }
            add(.warning, "Temporary files left behind", detailParts.joined(separator: "; ") + ".", "Temporary folders can be cleaned from Storage Manager after confirmation.")
        }

        if issues.isEmpty {
            add(.healthy, "No issues detected", "Checked \(snapshots.count) app record(s), IPA history and local backups.", "Rescan after importing, launching or backing up apps.")
        }

        return LCHealthReport(id: UUID(), date: Date(), scannedAppCount: snapshots.count, issues: issues)
    }
}
