//
//  LCSnapshotView.swift
//  LiveContainerSwiftUI
//
//  Versioned snapshots of host-readable container data. Creation skips identity
//  files; restore verifies content hashes and requires explicit confirmation.
//

import SwiftUI
import UniformTypeIdentifiers

struct LCSnapshotView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @EnvironmentObject private var sharedModel: SharedModel

    @State private var selectedAppKey: String?
    @State private var isCreating = false
    @State private var isRestoring = false
    @State private var compareIDs: [UUID] = []
    @State private var pendingRestore: LCSnapshotRecord?
    @State private var showRestoreConfirm = false
    @State private var recordToDelete: LCSnapshotRecord?
    @State private var showDeleteConfirm = false
    @State private var showImporter = false
    @State private var showShare = false
    @State private var shareItems: [Any] = []
    @State private var message: String?

    private let initialAppKey: String?

    init(initialAppKey: String? = nil) {
        self.initialAppKey = initialAppKey
        _selectedAppKey = State(initialValue: initialAppKey)
    }

    private var allApps: [LCAppModel] {
        sharedModel.apps + sharedModel.hiddenApps
    }

    private var selectedApp: LCAppModel? {
        guard let selectedAppKey else { return nil }
        return allApps.first { LCLaunchCoordinator.appKey(for: $0) == selectedAppKey }
    }

    private var records: [LCSnapshotRecord] {
        guard let selectedAppKey else { return [] }
        return store.state.snapshots.filter { $0.appKey == selectedAppKey }
    }

    private var lhs: LCSnapshotRecord? {
        guard let id = compareIDs.first else { return nil }
        return store.state.snapshots.first { $0.id == id }
    }

    private var rhs: LCSnapshotRecord? {
        guard compareIDs.count > 1 else { return nil }
        return store.state.snapshots.first { $0.id == compareIDs[1] }
    }

    var body: some View {
        List {
            Section {
                Text("Snapshots include container files this host can read, plus a checksummed manifest. App bundles, Info.plist, LCAppInfo.plist, LCContainerInfo.plist and lock files are excluded. Some guest data may be unreadable and will be reported as skipped.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("App") {
                Picker("Installed app", selection: $selectedAppKey) {
                    Text("Select an app").tag(nil as String?)
                    ForEach(allApps, id: \.self) { app in
                        Text(app.displayName).tag(LCLaunchCoordinator.appKey(for: app) as String?)
                    }
                }
                Button {
                    Task { await createSnapshot() }
                } label: {
                    Label("Create snapshot", systemImage: "camera.on.rectangle")
                }
                .disabled(selectedApp == nil || isCreating || isRestoring)
                if isCreating {
                    ModernLoadingRow(label: "Copying readable container files…")
                }
                if isRestoring {
                    ModernLoadingRow(label: "Verifying and restoring…")
                }
            }

            if let lhs, let rhs {
                Section("Comparison") {
                    ForEach(LCSnapshotManager.compare(lhs: lhs, rhs: rhs), id: \.self) { line in
                        Text(line)
                            .font(.caption)
                    }
                    Button("Clear comparison") { compareIDs.removeAll() }
                }
            }

            Section("Snapshots") {
                if records.isEmpty {
                    ModernEmptyState(systemImage: "camera.on.rectangle", title: "No snapshots", message: "Select an app and create a snapshot to start version history.")
                } else {
                    ForEach(records) { record in
                        NavigationLink {
                            SnapshotDetailView(
                                record: record,
                                onCompare: { toggleCompare(record.id) },
                                onRestore: {
                                    pendingRestore = record
                                    showRestoreConfirm = true
                                },
                                onExport: { export(record) },
                                onDelete: {
                                    recordToDelete = record
                                    showDeleteConfirm = true
                                }
                            )
                        } label: {
                            HStack {
                                Image(systemName: "camera.on.rectangle")
                                    .foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.createdAt.lcDisplayString)
                                        .font(.footnote.weight(.medium))
                                    Text("\(record.itemCount) file(s) · \(LCFileHelper.formattedSize(record.size))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let slot = compareIDs.firstIndex(of: record.id) {
                                    ModernBadge(text: slot == 0 ? "A" : "B", color: .blue)
                                }
                            }
                        }
                    }
                }
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Label("Import snapshot archive", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("Transfer")
            } footer: {
                Text("Restoring from an imported archive still requires a separate confirmation and verifies every file before overwriting.")
            }

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("App Snapshot")
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType.item]) { result in
            Task {
                do {
                    let url = try result.get()
                    let record = try await LCSnapshotManager.importArchive(from: url)
                    await MainActor.run {
                        LCFeatureStore.shared.mutate { state in
                            state.snapshots.insert(record, at: 0)
                            if state.snapshots.count > 100 {
                                state.snapshots.removeLast(state.snapshots.count - 100)
                            }
                        }
                        selectedAppKey = record.appKey
                        message = "Imported snapshot with \(record.itemCount) file(s)."
                        LCActivityLogger.log(.backup, status: .success, message: "Imported snapshot archive", detail: record.appName)
                    }
                } catch {
                    await MainActor.run {
                        message = "Import failed: \(error.localizedDescription)"
                        LCActivityLogger.log(.backup, status: .failure, message: "Snapshot import failed", detail: error.localizedDescription)
                    }
                }
            }
        }
        .sheet(isPresented: $showShare) {
            LCShareSheet(items: shareItems)
        }
        .alert("Restore this snapshot?", isPresented: $showRestoreConfirm) {
            Button("Cancel", role: .cancel) { pendingRestore = nil }
            Button("Restore", role: .destructive) {
                if let pendingRestore { Task { await performRestore(pendingRestore) } }
                self.pendingRestore = nil
            }
        } message: {
            Text("Files that still exist in this app's container folders will be overwritten after each checksum is verified. Identity files, app bundles and certificates are never restored. Skipped files are reported.")
        }
        .alert("Delete snapshot?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) { recordToDelete = nil }
            Button("Delete", role: .destructive) {
                if let recordToDelete {
                    LCSnapshotManager.delete(record: recordToDelete)
                    LCFeatureStore.shared.mutate { state in
                        state.snapshots.removeAll { $0.id == recordToDelete.id }
                    }
                    LCActivityLogger.log(.backup, status: .success, message: "Deleted a local snapshot")
                }
                recordToDelete = nil
            }
        } message: {
            Text("Only the snapshot archive and manifest are removed. App data is untouched.")
        }
        .onAppear {
            LCActivityLogger.log(.backup, status: .info, message: "App Snapshot opened")
        }
    }

    private func createSnapshot() async {
        guard let app = selectedApp else { return }
        isCreating = true
        var sharedFolders: [String: Bool] = [:]
        for container in app.uiContainers {
            sharedFolders[container.folderName] = container.isShared
        }
        let info = LCSnapshotAppInfo(
            appKey: LCLaunchCoordinator.appKey(for: app),
            appName: app.displayName,
            bundleID: app.bundleIdentifier,
            containerFolders: app.uiContainers.map(\.folderName),
            sharedFolders: sharedFolders
        )
        do {
            let record = try await LCSnapshotManager.create(appInfo: info)
            await MainActor.run {
                LCFeatureStore.shared.mutate { state in
                    state.snapshots.insert(record, at: 0)
                    if state.snapshots.count > 100 {
                        state.snapshots.removeLast(state.snapshots.count - 100)
                    }
                }
                isCreating = false
                message = "Snapshot created with \(record.itemCount) file(s)."
                LCActivityLogger.log(.backup, appKey: info.appKey, appName: info.appName, status: .success, message: "Created snapshot for \(info.appName)", detail: record.excludedNote)
            }
        } catch {
            await MainActor.run {
                isCreating = false
                message = "Snapshot failed: \(error.localizedDescription)"
                LCActivityLogger.log(.backup, appKey: info.appKey, appName: info.appName, status: .failure, message: "Snapshot creation failed", detail: error.localizedDescription)
            }
        }
    }

    private func performRestore(_ record: LCSnapshotRecord) async {
        isRestoring = true
        do {
            let result = try await LCSnapshotManager.restore(record: record)
            await MainActor.run {
                isRestoring = false
                message = "Restored \(result.restored) file(s), skipped \(result.skipped)."
                LCActivityLogger.log(.restore, status: result.skipped == 0 ? .success : .warning, message: "Snapshot restore finished", detail: result.messages.joined(separator: "\n"))
            }
        } catch {
            await MainActor.run {
                isRestoring = false
                message = "Restore failed: \(error.localizedDescription)"
                LCActivityLogger.log(.restore, status: .failure, message: "Snapshot restore failed", detail: error.localizedDescription)
            }
        }
    }

    private func toggleCompare(_ id: UUID) {
        if let index = compareIDs.firstIndex(of: id) {
            compareIDs.remove(at: index)
        } else if compareIDs.count < 2 {
            compareIDs.append(id)
        } else {
            compareIDs.removeFirst()
            compareIDs.append(id)
        }
    }

    private func export(_ record: LCSnapshotRecord) {
        let url = URL(fileURLWithPath: record.archivePath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            message = "The archive file is missing."
            return
        }
        shareItems = [url]
        showShare = true
        LCActivityLogger.log(.backup, status: .success, message: "Exported a snapshot archive")
    }
}

struct SnapshotDetailView: View {
    let record: LCSnapshotRecord
    let onCompare: () -> Void
    let onRestore: () -> Void
    let onExport: () -> Void
    let onDelete: () -> Void

    var body: some View {
        List {
            Section("Snapshot") {
                ModernInfoRow(title: "Created", value: record.createdAt.lcDisplayString, systemImage: "calendar")
                ModernInfoRow(title: "Files", value: "\(record.itemCount)", systemImage: "doc.on.doc")
                ModernInfoRow(title: "Archive size", value: LCFileHelper.formattedSize(record.size), systemImage: "internaldrive")
                ModernInfoRow(title: "Data included", value: record.includesAccessibleData ? "Readable container files" : "Metadata only", systemImage: "folder")
                ModernInfoRow(title: "SHA-256", value: record.checksum, systemImage: "number")
            }

            if let manifest = LCSnapshotManager.manifest(for: record) {
                Section("Manifest") {
                    ModernInfoRow(title: "Bundle ID", value: manifest.bundleID, systemImage: "tag")
                    ForEach(manifest.containerFolders, id: \.self) { folder in
                        ModernInfoRow(title: "Container", value: folder, systemImage: "folder")
                    }
                    ForEach(manifest.files.prefix(30)) { file in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.path)
                                .font(.caption)
                                .textSelection(.enabled)
                            Text("\(LCFileHelper.formattedSize(file.size)) · \(file.sha256.prefix(12))…")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if manifest.files.count > 30 {
                        Text("+ \(manifest.files.count - 30) more file(s)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let note = record.excludedNote {
                Section("Limitations") {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                Button("Add to comparison") { onCompare() }
                Button("Restore…") { onRestore() }
                    .buttonStyle(.borderedProminent)
                Button("Export to Files") { onExport() }
                Button(role: .destructive) { onDelete() } label: {
                    Text("Delete snapshot")
                }
            }
        }
        .navigationTitle(record.createdAt.lcDisplayString)
        .navigationBarTitleDisplayMode(.inline)
    }
}
