//
//  LCAppListView+Batch.swift
//  LiveContainerSwiftUI
//
//  Additive batch queue around the unchanged single-file import method.
//  Files are processed strictly one at a time. No signing code is duplicated.
//

import Foundation

extension LCAppListView {
    func startBatch(_ request: LCBatchRequest) {
        guard !isProcessingBatch else {
            LCActivityLogger.log(.importIPA, status: .warning, message: "Batch request ignored while another batch is running")
            return
        }
        guard sharedModel.multiLCStatus != 2 else {
            LCActivityLogger.log(.importIPA, status: .failure, message: "Batch import blocked in secondary LiveContainer")
            return
        }
        batchSessionID = request.sessionID
        var urls: [UUID: URL] = [:]
        for (index, item) in request.items.enumerated() where index < request.urls.count {
            urls[item.id] = request.urls[index]
        }
        batchURLs = urls
        batchPendingIDs = request.items.filter { $0.status == .pending }.map(\.id)
        batchIndex = 0
        Task { await processBatch() }
    }

    func retryBatch(sessionID: UUID) {
        guard !isProcessingBatch else {
            LCActivityLogger.log(.importIPA, status: .warning, message: "Retry ignored while a batch is running")
            return
        }
        guard sessionID == batchSessionID else {
            LCActivityLogger.log(
                .importIPA,
                status: .failure,
                message: "Batch retry cannot resume after a restart",
                detail: "Re-select the original IPAs."
            )
            return
        }
        let pending = LCFeatureStore.shared.state.batchSessions
            .first { $0.id == sessionID }?.items
            .filter { $0.status == .pending }
            .map(\.id) ?? []
        batchPendingIDs = pending
        batchIndex = 0
        Task { await processBatch() }
    }

    func processBatch() async {
        guard !isProcessingBatch, let sessionID = batchSessionID else { return }
        isProcessingBatch = true
        defer {
            isProcessingBatch = false
            finishBatchIfNeeded(sessionID)
        }
        while batchIndex < batchPendingIDs.count {
            let itemID = batchPendingIDs[batchIndex]
            guard let session = LCFeatureStore.shared.state.batchSessions.first(where: { $0.id == sessionID }) else { return }
            if session.isCancelled { return }
            if session.isPaused { return }

            guard let url = batchURLs[itemID] else {
                updateBatchItem(sessionID: sessionID, itemID: itemID, status: .failed, error: "The original file path is unavailable.")
                batchIndex += 1
                continue
            }

            let before = Set(sharedModel.apps.map { modernKey($0) })
            errorInfo = ""
            updateBatchItem(sessionID: sessionID, itemID: itemID, status: .importing, error: nil)

            await startInstallApp(url)

            let added = sharedModel.apps.first { !before.contains(modernKey($0)) }
            if added != nil {
                updateBatchItem(sessionID: sessionID, itemID: itemID, status: .success, error: nil)
                let item = LCFeatureStore.shared.state.batchSessions
                    .first { $0.id == sessionID }?.items.first { $0.id == itemID }
                if let item {
                    LCIPAHistoryTracker.recordBatch(item: item, app: added, error: nil)
                }
            } else {
                let message = errorInfo.isEmpty
                    ? "No new app record appeared. The import may have been cancelled or replaced an existing app."
                    : errorInfo
                updateBatchItem(sessionID: sessionID, itemID: itemID, status: .failed, error: message)
                let item = LCFeatureStore.shared.state.batchSessions
                    .first { $0.id == sessionID }?.items.first { $0.id == itemID }
                if let item {
                    LCIPAHistoryTracker.recordBatch(item: item, app: nil, error: message)
                }
            }
            batchIndex += 1
        }
    }

    private func updateBatchItem(sessionID: UUID, itemID: UUID, status: LCBatchStatus, error: String?) {
        LCFeatureStore.shared.mutate { state in
            guard let sessionIndex = state.batchSessions.firstIndex(where: { $0.id == sessionID }),
                  let itemIndex = state.batchSessions[sessionIndex].items.firstIndex(where: { $0.id == itemID }) else { return }
            state.batchSessions[sessionIndex].updatedAt = Date()
            state.batchSessions[sessionIndex].items[itemIndex].status = status
            state.batchSessions[sessionIndex].items[itemIndex].error = error
        }
    }

    private func finishBatchIfNeeded(_ sessionID: UUID) {
        LCFeatureStore.shared.mutate { state in
            guard let index = state.batchSessions.firstIndex(where: { $0.id == sessionID }) else { return }
            let session = state.batchSessions[index]
            guard !session.isPaused, !session.isCancelled, session.finishedAt == nil else { return }
            let pending = session.items.filter { item in
                item.status == .pending || item.status == .importing
            }
            if pending.isEmpty {
                state.batchSessions[index].finishedAt = Date()
                let successes = session.items.filter { $0.status == .success }.count
                let failures = session.items.filter { $0.status == .failed }.count
                LCActivityLogger.log(
                    .importIPA,
                    status: failures == 0 ? .success : .warning,
                    message: "Batch finished: \(successes) installed, \(failures) failed of \(session.items.count)"
                )
            }
        }
    }
}
