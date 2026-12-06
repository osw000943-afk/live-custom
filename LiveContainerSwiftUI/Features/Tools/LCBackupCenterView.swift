//
//  LCBackupCenterView.swift
//  LiveContainerSwiftUI
//
//  Backs up configuration and app metadata only. Guest app data is not copied.
//  Restore requires integrity verification and explicit confirmation, and never
//  overwrites signing credentials or container contents.
//

import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

enum LCBackupSettingValue: Codable {
    case string(String)
    case bool(Bool)
    case strings([String])

    var storedValue: Any {
        switch self {
        case .string(let value): return value
        case .bool(let value): return value
        case .strings(let value): return value
        }
    }
}

struct LCBackupPayload: Codable {
    enum CodingKeys: String, CodingKey {
        case formatVersion, createdAt, hostVersion, apps, settings
    }

    let formatVersion: Int
    let createdAt: Date
    let hostVersion: String
    let apps: [LCBackupAppRecord]
    let settings: [String: LCBackupSettingValue]

    init(formatVersion: Int, createdAt: Date, hostVersion: String, apps: [LCBackupAppRecord], settings: [String: LCBackupSettingValue]) {
        self.formatVersion = formatVersion
        self.createdAt = createdAt
        self.hostVersion = hostVersion
        self.apps = apps
        self.settings = settings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try c.decode(Int.self, forKey: .formatVersion)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        hostVersion = (try? c.decodeIfPresent(String.self, forKey: .hostVersion)) ?? "unknown"
        apps = (try? c.decodeIfPresent([LCBackupAppRecord].self, forKey: .apps)) ?? []
        if let typed = try? c.decodeIfPresent([String: LCBackupSettingValue].self, forKey: .settings) {
            settings = typed
        } else if let legacy = try? c.decodeIfPresent([String: String].self, forKey: .settings) {
            settings = legacy.mapValues { .string($0) }
        } else {
            settings = [:]
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(formatVersion, forKey: .formatVersion)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(hostVersion, forKey: .hostVersion)
        try c.encode(apps, forKey: .apps)
        try c.encode(settings, forKey: .settings)
    }
}

struct LCBackupAppRecord: Codable {
    let displayName: String
    let bundleID: String
    let relativePath: String?
    let version: String
    let isHidden: Bool
    let isShared: Bool
    let jitNeeded: Bool
    let installationDate: Date?
    let lastLaunched: Date?
    let containerFolders: [String]
}

struct LCBackupFile: Codable {
    let payload: LCBackupPayload
    let checksum: String
}

enum LCBackupError: LocalizedError {
    case integrityFailed
    case invalidFormat

    var errorDescription: String? {
        switch self {
        case .integrityFailed: return "Backup integrity check failed. Restore was cancelled."
        case .invalidFormat: return "The selected file is not a valid backup."
        }
    }
}

struct LCBackupCenterView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @State private var backups: [URL] = []
    @State private var importURL: URL?
    @State private var pendingRestore: LCBackupFile?
    @State private var message: String?
    @State private var showConfirm = false
    @State private var showImporter = false

    private static let restoreKeys = [
        "LCModernAppearance", "LCModernAccentColor", "LCModernLibraryGrid",
        "LCModernFavorites", "LCAppSortType"
    ]

    var body: some View {
        List {
            Section {
                Text("Creates a JSON snapshot of UI settings, the installed app list and container metadata. App data and certificates are excluded. Restores require a checksum match.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    createBackup()
                } label: {
                    Label("Create backup", systemImage: "externaldrive.badge.plus")
                }
                Button {
                    showImporter = true
                } label: {
                    Label("Restore from file", systemImage: "arrow.clockwise.document")
                }
            }

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }

            Section {
                if backups.isEmpty {
                    ModernEmptyState(systemImage: "externaldrive", title: "No backups yet")
                } else {
                    ForEach(backups, id: \.self) { url in
                        HStack {
                            Image(systemName: "doc.zipper")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent)
                                    .font(.footnote)
                                Text(Self.formatDate(url))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if #available(iOS 16.0, *) {
                                ShareLink(item: url) {
                                    Image(systemName: "square.and.arrow.up")
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            try? FileManager.default.removeItem(at: backups[index])
                        }
                        reload()
                    }
                }
            } header: {
                Text("Local backups")
            } footer: {
                Text("Deleting a backup only removes the JSON snapshot, never app data.")
            }
        }
        .navigationTitle("Backup Center")
        .onAppear { reload() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                try prepareRestore(from: url)
            } catch {
                message = error.localizedDescription
            }
        }
        .alert("Restore backup?", isPresented: $showConfirm) {
            Button("Cancel", role: .cancel) { pendingRestore = nil }
            Button("Restore", role: .destructive) {
                if let pendingRestore { apply(pendingRestore) }
                pendingRestore = nil
            }
        } message: {
            Text("Only UI settings will be restored. App bundles, containers and certificates are never touched by restore.")
        }
    }

    private func reload() {
        let dir = Self.backupDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let contents = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey])) ?? []
        backups = contents.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func createBackup() {
        let allApps = sharedModel.apps + sharedModel.hiddenApps
        let records = allApps.map { app -> LCBackupAppRecord in
            LCBackupAppRecord(
                displayName: app.displayName,
                bundleID: app.bundleIdentifier,
                relativePath: app.appInfo.relativeBundlePath,
                version: app.version,
                isHidden: app.uiIsHidden,
                isShared: app.uiIsShared,
                jitNeeded: app.uiIsJITNeeded,
                installationDate: app.appInfo.installationDate,
                lastLaunched: app.appInfo.lastLaunched,
                containerFolders: app.uiContainers.map(\.folderName)
            )
        }

        var settings: [String: LCBackupSettingValue] = [:]
        let defaults = LCUtils.appGroupUserDefault
        for key in Self.restoreKeys {
            if let value = defaults.string(forKey: key) {
                settings[key] = .string(value)
            } else if let value = defaults.array(forKey: key) as? [String] {
                settings[key] = .strings(value)
            } else if defaults.value(forKey: key) is Bool {
                settings[key] = .bool(defaults.bool(forKey: key))
            }
        }

        let payload = LCBackupPayload(
            formatVersion: 1,
            createdAt: Date(),
            hostVersion: LCUtils.getVersionInfo() ?? "unknown",
            apps: records,
            settings: settings
        )
        do {
            let payloadData = try Self.canonicalPayloadData(payload)
            let checksum = SHA256.hash(data: payloadData).compactMap { String(format: "%02x", Int($0)) }.joined()
            let file = LCBackupFile(payload: payload, checksum: checksum)
            let data = try JSONEncoder().encode(file)
            let url = Self.backupDirectory.appendingPathComponent("lc-backup-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).json")
            try data.write(to: url, options: .atomic)
            reload()
            message = "Backup created with \(records.count) app records."
            LCActivityLogger.log(.backup, status: .success, message: "Created backup with \(records.count) app records", detail: url.lastPathComponent)
        } catch {
            message = error.localizedDescription
            LCActivityLogger.log(.backup, status: .failure, message: "Backup creation failed", detail: error.localizedDescription)
        }
    }

    private func prepareRestore(from url: URL) throws {
        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(LCBackupFile.self, from: data)
        let payloadData = try Self.canonicalPayloadData(file.payload)
        let expected = SHA256.hash(data: payloadData).compactMap { String(format: "%02x", Int($0)) }.joined()
        guard expected == file.checksum else {
            LCActivityLogger.log(.restore, status: .failure, severity: .error, message: "Backup integrity check failed", detail: url.lastPathComponent)
            throw LCBackupError.integrityFailed
        }
        guard file.payload.formatVersion == 1 else { throw LCBackupError.invalidFormat }
        pendingRestore = file
        showConfirm = true
    }

    private func apply(_ file: LCBackupFile) {
        let defaults = LCUtils.appGroupUserDefault
        for (key, value) in file.payload.settings where Self.restoreKeys.contains(key) {
            defaults.set(value.storedValue, forKey: key)
        }
        NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: defaults)
        message = "Restored \(file.payload.settings.count) setting(s) from \(file.payload.apps.count) app record(s)."
        LCActivityLogger.log(.restore, status: .success, message: "Restored \(file.payload.settings.count) setting(s)", detail: "App records in file: \(file.payload.apps.count). App data and certificates were not touched.")
    }

    private static func canonicalPayloadData(_ payload: LCBackupPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(payload)
    }

    private static var backupDirectory: URL {
        LCPath.docPath.appendingPathComponent("Backups", isDirectory: true)
    }

    private static func formatDate(_ url: URL) -> String {
        let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
