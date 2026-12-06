//
//  LCActivityLogger.swift
//  LiveContainerSwiftUI
//
//  Append-only activity log for observable host events. Messages are sanitized
//  before being stored: credentials and long opaque blobs are redacted.
//

import Foundation

enum LCActivityLogger {
    static func log(
        _ kind: LCActivityKind,
        appKey: String? = nil,
        appName: String? = nil,
        status: LCActivityStatus = .info,
        severity: LCActivitySeverity? = nil,
        message: String,
        detail: String? = nil
    ) {
        let event = LCActivityEvent(
            id: UUID(),
            date: Date(),
            kind: kind,
            appKey: appKey,
            appName: appName,
            status: status,
            severity: severity ?? Self.resolvedSeverity(for: status),
            message: LCRedactor.clean(message),
            detail: detail.map { String(LCRedactor.clean($0).prefix(4000)) }
        )
        LCFeatureStore.shared.mutate { state in
            state.events.insert(event, at: 0)
            if state.events.count > 800 {
                state.events.removeLast(state.events.count - 800)
            }
        }
    }

    static func recordLaunch(
        appKey: String,
        appName: String,
        bundleID: String,
        succeeded: Bool,
        error: String?,
        jitConfiguration: String,
        source: String
    ) {
        let record = LCLaunchRecord(
            id: UUID(),
            date: Date(),
            appKey: appKey,
            appName: appName,
            bundleID: bundleID,
            succeeded: succeeded,
            error: error.map { String(LCRedactor.clean($0).prefix(1000)) },
            jitConfiguration: jitConfiguration,
            source: source
        )
        LCFeatureStore.shared.mutate { state in
            state.launches.insert(record, at: 0)
            if state.launches.count > 500 {
                state.launches.removeLast(state.launches.count - 500)
            }
        }
        log(
            .launch,
            appKey: appKey,
            appName: appName,
            status: succeeded ? .success : .failure,
            message: succeeded ? "Launch requested for \(appName)" : "Launch failed for \(appName)",
            detail: error
        )
    }

    private static func resolvedSeverity(for status: LCActivityStatus) -> LCActivitySeverity {
        switch status {
        case .failure: return .error
        case .warning: return .warning
        case .success, .info: return .info
        }
    }
}

enum LCRedactor {
    private static let patterns: [String] = [
        "-----BEGIN [A-Z ]*PRIVATE KEY-----[\\s\\S]*?-----END [A-Z ]*PRIVATE KEY-----",
        "(?i)(password|passwd|token|secret|api[_-]?key|private[_-]?key|authorization)\\s*[:=]\\s*[^\\s,;]+",
        "\\b[A-Za-z0-9+/]{60,}={0,2}\\b"
    ]

    static let redacted = "[redacted]"

    static func clean(_ text: String) -> String {
        var result = text
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: redacted
            )
        }
        return String(result.prefix(4000))
    }
}
