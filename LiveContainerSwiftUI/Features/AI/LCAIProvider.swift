//
//  LCAIProvider.swift
//  LiveContainerSwiftUI
//
//  Provider-style AI layer. No API key or endpoint is embedded in this file.
//  Only an on-device heuristic provider is enabled; remote providers can be
//  added later by conforming to LCAIProvider.
//

import Foundation

enum LCAIKind: String, CaseIterable, Identifiable {
    case crashLog
    case ipaError
    case entitlement
    case jit
    case generic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .crashLog: return "Crash log"
        case .ipaError: return "IPA error"
        case .entitlement: return "Entitlement"
        case .jit: return "JIT"
        case .generic: return "General"
        }
    }
}

struct LCAIRequest {
    let kind: LCAIKind
    let text: String
    let context: [String: String]
}

struct LCAIResult {
    let provider: String
    let summary: String
    let findings: [String]
    let suggestions: [String]

    var report: String {
        var lines = ["Provider: \(provider)", "Summary: \(summary)", "", "Findings:"]
        lines.append(contentsOf: findings.isEmpty ? ["- none"] : findings.map { "- \($0)" })
        lines.append("")
        lines.append("Suggestions:")
        lines.append(contentsOf: suggestions.map { "- \($0)" })
        lines.append("")
        lines.append("This analysis is advisory. No app data, container or signature was modified.")
        return lines.joined(separator: "\n")
    }
}

protocol LCAIProvider {
    var displayName: String { get }
    var requiresNetwork: Bool { get }
    func analyze(_ request: LCAIRequest) async throws -> LCAIResult
}

struct LCLocalHeuristicProvider: LCAIProvider {
    let displayName = "On-device heuristics"
    let requiresNetwork = false

    func analyze(_ request: LCAIRequest) async throws -> LCAIResult {
        let text = request.text.lowercased()
        var findings: [String] = []
        var suggestions: [String] = []

        func match(_ terms: [String], finding: String, suggestion: String) {
            if terms.contains(where: { text.contains($0) }) {
                findings.append(finding)
                suggestions.append(suggestion)
            }
        }

        match(
            ["code signature", "codesign", "invalid signature", "sigkill", "errnotsupportedbykernel"],
            finding: "References a code signature rejection or kernel signature failure.",
            suggestion: "Check Signing Diagnostics and confirm the host certificate is valid. Re-sign from the app's settings if only one app is affected."
        )
        match(
            ["get-task-allow", "application-identifier", "entitlement", "team identifier", "teamid"],
            finding: "References entitlements or team identifiers.",
            suggestion: "Compare the values shown in Signing Diagnostics with the certificate team ID. Do not add entitlements that the host app does not actually carry."
        )
        match(
            ["jit", "cs_debugged", "debug server", "ptrace"],
            finding: "References JIT acquisition or debugging state.",
            suggestion: "Confirm the configured JIT enabler is installed and reachable. JIT state is not persisted, so the Runtime Monitor can only show configuration, not live state."
        )
        match(
            ["dyld", "library validation", "dlopen", "tweakloader"],
            finding: "References dyld loading or tweak injection.",
            suggestion: "Check whether the app is configured to skip TweakLoader. Keep the upstream loader untouched; test one option at a time."
        )
        match(
            ["info.plist", "bundle identifier", "bundleid", "ipa", "archive"],
            finding: "References IPA metadata.",
            suggestion: "Open IPA Workshop to read the bundle ID, version, architectures and frameworks without changing the binary."
        )
        match(
            ["permission denied", "container", "sandbox", "no such file"],
            finding: "References container paths or access failures.",
            suggestion: "Verify the container folder in the Containers tab. Never delete a container before creating a verified backup."
        )

        if findings.isEmpty {
            findings.append("No known pattern matched the supplied text.")
            suggestions.append("Include the full error message and the app name, then run the relevant read-only diagnostic screen.")
        }

        if request.kind == .crashLog && !text.contains("exception") && !text.contains("signal") {
            findings.append("The text does not resemble a standard crash report header.")
        }

        for (key, value) in request.context where !value.isEmpty {
            findings.append("Context \(key): \(value)")
        }

        return LCAIResult(
            provider: displayName,
            summary: "Heuristic analysis of \(request.kind.displayName) input (\(findings.count) observation(s)).",
            findings: findings,
            suggestions: suggestions
        )
    }
}

enum AIProviderRegistry {
    static let available: [any LCAIProvider] = [LCLocalHeuristicProvider()]

    static func provider(named name: String) -> (any LCAIProvider)? {
        available.first { $0.displayName == name }
    }
}
