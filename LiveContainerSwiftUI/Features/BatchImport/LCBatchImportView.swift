//
//  LCBatchImportView.swift
//  LiveContainerSwiftUI
//
//  Sequential batch import. Files are handed one at a time to the existing
//  App Library import flow; this view never opens its own signing path.
//

import SwiftUI
import UniformTypeIdentifiers

struct LCBatchImportView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @State private var showImporter = false
    @State private var isPreparing = false
    @State private var message: String?

    private var session: LCBatchSession? {
        store.state.batchSessions.first
    }

    var body: some View {
        List {
            Section {
                Text("Select several IPAs. They are imported one at a time through the App Library's original import flow. Pause and cancel take effect between files, never in the middle of a signing operation.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    showImporter = true
                } label: {
                    Label("Choose multiple IPAs", systemImage: "doc.badge.plus")
                }
                .disabled(isPreparing || isSessionRunning)
                if isPreparing {
                    ModernLoadingRow(label: "Hashing selected files…")
                }
            }

            if let session {
                Section("Current batch") {
                    ModernInfoRow(title: "Started", value: session.createdAt.lcDisplayString, systemImage: "calendar")
                    ModernInfoRow(title: "Progress", value: "\(session.completedCount)/\(session.items.count)", systemImage: "number")
                    ProgressView(value: session.progress)
                    ModernInfoRow(title: "State", value: stateText(session), systemImage: "info.circle")

                    HStack(spacing: 10) {
                        Button(session.isPaused ? "Resume" : "Pause") {
                            togglePause(session)
                        }
                        .buttonStyle(.bordered)
                        .disabled(session.finishedAt != nil || session.isCancelled)
                        Button("Cancel") {
                            cancel(session)
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        .disabled(session.finishedAt != nil || session.isCancelled)
                    }

                    ForEach(session.items) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: statusImage(item.status))
                                .foregroundStyle(statusColor(item.status))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.fileName)
                                    .font(.footnote)
                                    .lineLimit(2)
                                Text(item.status.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                if let error = item.error {
                                    Text(error)
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                }
                            }
                            Spacer()
                            if [.failed, .skipped].contains(item.status) {
                                Button("Retry") { retry(session, item: item) }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                }

                Section {
                    Text("Retry reuses only files still reachable at their original path. If the host app restarted, re-select the files instead.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ModernEmptyState(systemImage: "tray.2", title: "No batch yet", message: "Choose two or more IPAs to start a sequential import.")
                }
            }

            if store.state.batchSessions.count > 1 {
                Section("Previous batches") {
                    ForEach(Array(store.state.batchSessions.dropFirst())) { old in
                        ModernInfoRow(
                            title: old.createdAt.lcDisplayString,
                            value: "\(old.completedCount)/\(old.items.count)",
                            systemImage: "clock"
                        )
                    }
                }
            }

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Batch Import")
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType.ipa, UTType.tipa], allowsMultipleSelection: true) { result in
            do {
                let urls = try result.get()
                guard !urls.isEmpty else { return }
                prepare(urls)
            } catch {
                message = error.localizedDescription
                LCActivityLogger.log(.importIPA, status: .failure, message: "Batch file selection failed", detail: error.localizedDescription)
            }
        }
        .onAppear {
            LCActivityLogger.log(.importIPA, status: .info, message: "Batch Import opened")
        }
    }

    private var isSessionRunning: Bool {
        guard let session else { return false }
        return session.finishedAt == nil && !session.isCancelled && !session.isPaused
    }

    private func stateText(_ session: LCBatchSession) -> String {
        if session.isCancelled { return "Cancelled" }
        if session.finishedAt != nil { return "Finished" }
        if session.isPaused { return "Paused between files" }
        return "Importing sequentially"
    }

    private func prepare(_ urls: [URL]) {
        isPreparing = true
        let existingHashes = Set(store.state.ipaHistory.map { $0.sha256 }.filter { !$0.isEmpty })
        DispatchQueue.global(qos: .utility).async {
            var items: [LCBatchItem] = []
            for url in urls {
                let hash = LCFileHelper.sha256File(at: url) ?? ""
                items.append(LCBatchItem(
                    id: UUID(),
                    fileName: url.lastPathComponent,
                    storedPath: url.path,
                    sha256: hash,
                    status: !hash.isEmpty && existingHashes.contains(hash) ? .duplicate : .pending,
                    error: nil
                ))
            }
            DispatchQueue.main.async {
                let session = LCBatchSession(
                    id: UUID(),
                    createdAt: Date(),
                    updatedAt: Date(),
                    items: items,
                    isPaused: false,
                    isCancelled: false,
                    finishedAt: nil
                )
                LCFeatureStore.shared.mutate { state in
                    state.batchSessions.insert(session, at: 0)
                    if state.batchSessions.count > 10 {
                        state.batchSessions.removeLast(state.batchSessions.count - 10)
                    }
                }
                isPreparing = false
                let duplicates = items.filter { $0.status == .duplicate }.count
                message = "Prepared \(items.count) file(s); \(duplicates) duplicate(s) detected by hash."
                LCActivityLogger.log(.importIPA, status: .info, message: "Batch prepared with \(items.count) files", detail: "\(duplicates) duplicate(s) detected by SHA-256.")
                if items.contains(where: { $0.status == .pending }) {
                    let request = LCBatchRequest(sessionID: session.id, items: items, urls: urls)
                    NotificationCenter.default.post(name: .lcBatchImportRequested, object: request)
                } else {
                    LCFeatureStore.shared.mutate { state in
                        if let index = state.batchSessions.firstIndex(where: { $0.id == session.id }) {
                            state.batchSessions[index].finishedAt = Date()
                        }
                    }
                }
            }
        }
    }

    private func togglePause(_ session: LCBatchSession) {
        let paused = !session.isPaused
        LCFeatureStore.shared.mutate { state in
            if let index = state.batchSessions.firstIndex(where: { $0.id == session.id }) {
                state.batchSessions[index].isPaused = paused
            }
        }
        if !paused {
            NotificationCenter.default.post(name: .lcBatchResumeRequested, object: session.id)
        }
        LCActivityLogger.log(.importIPA, status: .info, message: paused ? "Batch paused" : "Batch resumed")
    }

    private func cancel(_ session: LCBatchSession) {
        LCFeatureStore.shared.mutate { state in
            if let index = state.batchSessions.firstIndex(where: { $0.id == session.id }) {
                state.batchSessions[index].isCancelled = true
                for itemIndex in state.batchSessions[index].items.indices {
                    if state.batchSessions[index].items[itemIndex].status == .pending {
                        state.batchSessions[index].items[itemIndex].status = .cancelled
                    }
                }
            }
        }
        LCActivityLogger.log(.importIPA, status: .warning, message: "Batch cancellation requested", detail: "The current file finishes before the queue stops.")
    }

    private func retry(_ session: LCBatchSession, item: LCBatchItem) {
        guard FileManager.default.fileExists(atPath: item.storedPath) else {
            message = "The original file is no longer available. Re-select the IPA."
            return
        }
        LCFeatureStore.shared.mutate { state in
            if let sessionIndex = state.batchSessions.firstIndex(where: { $0.id == session.id }),
               let itemIndex = state.batchSessions[sessionIndex].items.firstIndex(where: { $0.id == item.id }) {
                state.batchSessions[sessionIndex].items[itemIndex].status = .pending
                state.batchSessions[sessionIndex].items[itemIndex].error = nil
                state.batchSessions[sessionIndex].isCancelled = false
                state.batchSessions[sessionIndex].finishedAt = nil
            }
        }
        NotificationCenter.default.post(name: .lcBatchRetryRequested, object: session.id)
        LCActivityLogger.log(.importIPA, status: .info, message: "Batch retry requested", detail: item.fileName)
    }

    private func statusImage(_ status: LCBatchStatus) -> String {
        switch status {
        case .success: return "checkmark.circle.fill"
        case .duplicate: return "doc.on.doc.fill"
        case .failed: return "xmark.circle.fill"
        case .skipped, .cancelled: return "minus.circle"
        case .importing: return "arrow.triangle.2.circlepath"
        case .pending: return "clock.circle"
        }
    }

    private func statusColor(_ status: LCBatchStatus) -> Color {
        switch status {
        case .success: return .green
        case .duplicate, .skipped, .cancelled: return .orange
        case .failed: return .red
        case .importing, .pending: return .blue
        }
    }
}
