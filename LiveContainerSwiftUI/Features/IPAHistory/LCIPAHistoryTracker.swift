//
//  LCIPAHistoryTracker.swift
//  LiveContainerSwiftUI
//
//  Records metadata of IPAs that pass through the existing App Library import
//  flow. Hashing and metadata reads are read-only and happen off the main queue.
//

import Foundation

enum LCIPAHistoryTracker {
    static func begin(fileURL: URL, completion: @escaping (UUID) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let hash = LCFileHelper.sha256File(at: fileURL) ?? ""
            let size = LCFileHelper.fileSize(at: fileURL)
            let record = LCIPAImportRecord(
                id: UUID(),
                date: Date(),
                fileName: fileURL.lastPathComponent,
                sha256: hash,
                size: size,
                bundleID: "—",
                appName: "—",
                version: "—",
                build: "—",
                minimumOS: "—",
                architectures: [],
                frameworks: [],
                dylibs: [],
                entitlementKeys: [],
                status: .info,
                error: nil
            )
            DispatchQueue.main.async {
                LCFeatureStore.shared.mutate { state in
                    state.ipaHistory.insert(record, at: 0)
                    if state.ipaHistory.count > 200 {
                        state.ipaHistory.removeLast(state.ipaHistory.count - 200)
                    }
                }
                completion(record.id)
            }
        }
    }

    static func finish(_ id: UUID, app: LCAppModel?, errorMessage: String?) {
        guard let index = LCFeatureStore.shared.state.ipaHistory.firstIndex(where: { $0.id == id }) else { return }
        var updated = LCFeatureStore.shared.state.ipaHistory[index]
        if let app {
            Self.apply(app: app, to: &updated)
        } else {
            updated.status = .failure
            updated.error = errorMessage ?? "No new app record appeared after import. The import may have been cancelled or replaced an existing app."
        }
        let finalRecord = updated
        LCFeatureStore.shared.mutate { state in
            if let target = state.ipaHistory.firstIndex(where: { $0.id == id }) {
                state.ipaHistory[target] = finalRecord
            }
        }
        LCActivityLogger.log(
            .importIPA,
            appName: finalRecord.appName,
            status: finalRecord.status,
            message: "IPA import \(finalRecord.status == .success ? "completed" : "did not complete"): \(finalRecord.fileName)",
            detail: finalRecord.error
        )
    }

    static func recordBatch(item: LCBatchItem, app: LCAppModel?, error: String?) {
        var record = LCIPAImportRecord(
            id: UUID(),
            date: Date(),
            fileName: item.fileName,
            sha256: item.sha256,
            size: LCFileHelper.fileSize(at: URL(fileURLWithPath: item.storedPath)),
            bundleID: "—",
            appName: "—",
            version: "—",
            build: "—",
            minimumOS: "—",
            architectures: [],
            frameworks: [],
            dylibs: [],
            entitlementKeys: [],
            status: .info,
            error: nil
        )
        if let app {
            apply(app: app, to: &record)
        } else {
            record.status = .failure
            record.error = error ?? "No new app record appeared after import."
        }
        let finalRecord = record
        LCFeatureStore.shared.mutate { state in
            state.ipaHistory.insert(finalRecord, at: 0)
            if state.ipaHistory.count > 200 {
                state.ipaHistory.removeLast(state.ipaHistory.count - 200)
            }
        }
        LCActivityLogger.log(
            .importIPA,
            appName: finalRecord.appName,
            status: finalRecord.status,
            message: "Batch import \(finalRecord.status == .success ? "completed" : "did not complete"): \(finalRecord.fileName)",
            detail: finalRecord.error
        )
    }

    private static func apply(app: LCAppModel, to record: inout LCIPAImportRecord) {
        let info = (app.appInfo.info() as? [String: Any]) ?? [:]
        var architectures: [String] = []
        if let executable = info["CFBundleExecutable"] as? String,
           let bundlePath = app.appInfo.bundlePath() {
            let executableURL = URL(fileURLWithPath: bundlePath).appendingPathComponent(executable)
            architectures = LCPureMachOParser.architectures(in: executableURL)
        }
        let root = app.appInfo.bundlePath().map { URL(fileURLWithPath: $0) }
        let rootFiles = root.map { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) ?? [] } ?? []
        let entitlementsURL = root?.appendingPathComponent("archived-expanded-entitlements.xcent")
        let entitlementKeys = entitlementsURL.flatMap { NSDictionary(contentsOf: $0) as? [String: Any] }?.keys.sorted() ?? []

        record.bundleID = app.bundleIdentifier
        record.appName = app.displayName
        record.version = app.version
        record.build = info["CFBundleVersion"] as? String ?? "—"
        record.minimumOS = info["MinimumOSVersion"] as? String ?? "—"
        record.architectures = architectures
        record.frameworks = rootFiles.filter { $0.hasSuffix(".framework") }.sorted()
        record.dylibs = rootFiles.filter { $0.hasSuffix(".dylib") }.sorted()
        record.entitlementKeys = entitlementKeys
        record.status = .success
        record.error = nil
    }

    static func recordDuplicate(_ record: LCIPAImportRecord) {
        LCActivityLogger.log(
            .importIPA,
            status: .warning,
            severity: .warning,
            message: "Duplicate IPA detected by SHA-256: \(record.fileName)",
            detail: "Existing record: \(record.sha256)"
        )
    }
}
