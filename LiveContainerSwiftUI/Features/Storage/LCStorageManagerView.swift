//
//  LCStorageManagerView.swift
//  LiveContainerSwiftUI
//
//  Adds category breakdown, large-file and stale-backup discovery, a simple
//  proportional bar chart and confirmation-gated temporary-file cleanup on top
//  of the existing read-only LCStorageManagementModel.
//

import SwiftUI

struct LCStorageExtra {
    var backupBytes: Int64 = 0
    var ipaBytes: Int64 = 0
    var metadataBytes: Int64 = 0
    var largeFiles: [LCFileEntry] = []
    var oldFiles: [LCFileEntry] = []
    var temporaryCandidates: [URL] = []
}

struct LCFileEntry: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    let size: Int64
    let date: Date?
}

struct LCStorageManagerView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @ObservedObject private var store = LCFeatureStore.shared
    @StateObject private var model = LCStorageManagementModel()

    @State private var extra: LCStorageExtra?
    @State private var isScanning = false
    @State private var showCleanupConfirm = false
    @State private var message: String?
    @State private var scanTask: Task<Void, Never>?

    var body: some View {
        List {
            Section {
                Text("Sizes come from the file system. Categories are estimates from accessible paths; guest data protected by iOS cannot be measured or cleaned here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    refresh()
                } label: {
                    Label("Refresh storage", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(isScanning)
                if isScanning {
                    HStack {
                        ProgressView()
                        Button("Cancel") { scanTask?.cancel(); scanTask = nil; isScanning = false }
                    }
                }
                if let error = model.errorInfo {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            if let breakdown = model.breakdown {
                Section("Categories") {
                    let application = breakdown.containersSize + breakdown.appGroupSize
                    LCStorageBarRow(title: "App bundles", value: breakdown.appBundleSize, color: .blue, total: breakdown.totalSize)
                    LCStorageBarRow(title: "Application Data", value: application, color: .indigo, total: breakdown.totalSize)
                    LCStorageBarRow(title: "Backup Data", value: extra?.backupBytes ?? 0, color: .green, total: breakdown.totalSize)
                    LCStorageBarRow(title: "Temporary Data", value: breakdown.temporaryFilesSize, color: .orange, total: breakdown.totalSize)
                    LCStorageBarRow(title: "IPA Files", value: extra?.ipaBytes ?? 0, color: .purple, total: breakdown.totalSize)
                    LCStorageBarRow(title: "Metadata", value: extra?.metadataBytes ?? 0, color: .teal, total: breakdown.totalSize)
                    LCStorageBarRow(title: "Other", value: breakdown.otherSize, color: .gray, total: breakdown.totalSize)
                    ModernInfoRow(title: "Total measured", value: LCFileHelper.formattedSize(breakdown.totalSize), systemImage: "internaldrive")
                }

                Section("Installed apps") {
                    ForEach(breakdown.appItems.prefix(20)) { item in
                        HStack {
                            Text(item.appModel.displayName)
                                .font(.footnote)
                            Spacer()
                            Text(LCFileHelper.formattedSize(item.totalSize))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if breakdown.appItems.isEmpty {
                        Text("No app size data available.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else if !isScanning {
                ModernEmptyState(systemImage: "internaldrive", title: "No storage data", message: "Tap Refresh storage to measure accessible folders.")
            }

            if let extra {
                Section("Large files") {
                    if extra.largeFiles.isEmpty {
                        Text("No file larger than 20 MB was found in accessible folders.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(extra.largeFiles) { file in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(file.name)
                                    .font(.caption)
                                    .lineLimit(2)
                                Text("\(LCFileHelper.formattedSize(file.size)) · \(file.url.path)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }

                Section("Old backups and snapshots") {
                    if extra.oldFiles.isEmpty {
                        Text("No backup older than 30 days was found.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(extra.oldFiles) { file in
                            HStack {
                                Text(file.name)
                                    .font(.caption)
                                Spacer()
                                Text(file.date?.lcDisplayString ?? "Unknown")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Temporary cleanup") {
                    if extra.temporaryCandidates.isEmpty {
                        Text("No verified temporary extraction folder was found.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(extra.temporaryCandidates, id: \.self) { url in
                            Text(url.lastPathComponent)
                                .font(.caption)
                        }
                        Button(role: .destructive) {
                            showCleanupConfirm = true
                        } label: {
                            Label("Remove verified temporary folders", systemImage: "trash")
                        }
                    }
                }
            }

            Section("Related") {
                NavigationLink {
                    LCSnapshotView()
                } label: {
                    Label("App Snapshot", systemImage: "camera.on.rectangle")
                }
            }

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Storage Manager")
        .task {
            guard extra == nil else { return }
            refresh()
        }
        .alert("Remove temporary folders?", isPresented: $showCleanupConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { cleanTemporary() }
        } message: {
            Text("Only extraction folders created by IPA import/analysis are removed. No container, backup or app bundle is touched.")
        }
    }

    private func refresh() {
        isScanning = true
        message = nil
        scanTask?.cancel()
        scanTask = Task {
            await model.refresh(apps: sharedModel.apps, hiddenApps: sharedModel.hiddenApps)
            guard !Task.isCancelled else { return }
            let roots = [
                LCPath.docPath,
                LCPath.lcGroupDocPath,
                FileManager.default.temporaryDirectory
            ]
            let result = await Self.scanExtra(roots: roots)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                extra = result
                isScanning = false
                LCActivityLogger.log(.storage, status: .success, message: "Storage scan finished")
            }
        }
    }

    private static func scanExtra(roots: [URL]) async -> LCStorageExtra {
        let fm = FileManager.default
        var result = LCStorageExtra()
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
        let knownRoots = Set(roots.map { $0.standardizedFileURL.path })

        for root in roots {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .creationDateKey],
                options: [],
                errorHandler: nil
            ) else { continue }
            for case let file as URL in enumerator {
                if Task.isCancelled { break }
                guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .creationDateKey]),
                      values.isRegularFile == true else { continue }
                let size = Int64(values.fileSize ?? 0)
                let ext = file.pathExtension.lowercased()
                if ext == "ipa" || ext == "tipa" {
                    result.ipaBytes += size
                }
                let path = file.path
                if path.contains("/Backups/") || path.contains("/Snapshots/") {
                    result.backupBytes += size
                    if let date = values.creationDate, date < cutoff {
                        result.oldFiles.append(LCFileEntry(url: file, name: file.lastPathComponent, size: size, date: date))
                    }
                }
                if path.contains("/LCAppInfo.plist") || path.hasSuffix("/feature-state.json") {
                    result.metadataBytes += size
                }
                if size > 20 * 1024 * 1024 {
                    result.largeFiles.append(LCFileEntry(url: file, name: file.lastPathComponent, size: size, date: values.creationDate))
                }
            }
        }

        result.largeFiles.sort { $0.size > $1.size }
        result.largeFiles = Array(result.largeFiles.prefix(20))
        result.oldFiles.sort { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }

        let temp = fm.temporaryDirectory
        let contents = (try? fm.contentsOfDirectory(atPath: temp.path)) ?? []
        for name in contents where name == "Payload" || name.hasPrefix("LCIPAWorkshop-") {
            let candidate = temp.appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            if fm.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue {
                result.temporaryCandidates.append(candidate)
            }
        }
        _ = knownRoots
        return result
    }

    private func cleanTemporary() {
        guard let candidates = extra?.temporaryCandidates else { return }
        var removed = 0
        for url in candidates {
            do {
                try FileManager.default.removeItem(at: url)
                removed += 1
            } catch {
                message = "Could not remove \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        LCActivityLogger.log(.storage, status: removed == candidates.count ? .success : .warning, message: "Removed \(removed) verified temporary folder(s)")
        refresh()
    }
}

struct LCStorageBarRow: View {
    let title: String
    let value: Int64
    let color: Color
    let total: Int64

    private var ratio: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(value) / Double(total))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.caption)
                Spacer()
                Text(LCFileHelper.formattedSize(value))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(uiColor: .tertiarySystemFill))
                    Capsule()
                        .fill(color.opacity(0.75))
                        .frame(width: max(2, geo.size.width * ratio))
                }
            }
            .frame(height: 7)
        }
    }
}
