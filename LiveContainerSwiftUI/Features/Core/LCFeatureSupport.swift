//
//  LCFeatureSupport.swift
//  LiveContainerSwiftUI
//
//  Small read-only helpers shared by custom-fork screens: file size, streaming
//  SHA-256, JSON export and cross-view notification names.
//

import Foundation
import SwiftUI
import CryptoKit
import UIKit

enum LCFileHelper {
    static func fileSize(at url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
        if let allocated = values?.totalFileAllocatedSize { return Int64(allocated) }
        return Int64(values?.fileSize ?? 0)
    }

    static func directorySize(at url: URL) -> Int64 {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return 0 }
        if !isDirectory.boolValue { return fileSize(at: url) }
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey],
            options: [],
            errorHandler: nil
        ) else { return 0 }
        var total: Int64 = 0
        for case let child as URL in enumerator {
            guard let values = try? child.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    static func formattedSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func sha256File(at url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func sha256String(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum LCJSONExporter {
    static func writeJSON(_ value: some Encodable, filename: String) throws -> URL {
        let data = try JSONEncoder().encode(value)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(filename)-\(UUID().uuidString).json")
        try data.write(to: url, options: .atomic)
        return url
    }
}

struct LCShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension Notification.Name {
    static let lcImportIPARequested = Notification.Name("lc.custom.importIPARequested")
    static let lcBatchImportRequested = Notification.Name("lc.custom.batchImportRequested")
    static let lcBatchResumeRequested = Notification.Name("lc.custom.batchResumeRequested")
    static let lcBatchRetryRequested = Notification.Name("lc.custom.batchRetryRequested")
}

final class LCBatchRequest: NSObject {
    let sessionID: UUID
    let items: [LCBatchItem]
    let urls: [URL]

    init(sessionID: UUID, items: [LCBatchItem], urls: [URL]) {
        self.sessionID = sessionID
        self.items = items
        self.urls = urls
    }
}

extension Date {
    var lcDisplayString: String {
        formatted(date: .abbreviated, time: .shortened)
    }
}
