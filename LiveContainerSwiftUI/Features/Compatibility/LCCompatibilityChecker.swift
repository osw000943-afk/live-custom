//
//  LCCompatibilityChecker.swift
//  LiveContainerSwiftUI
//
//  Static, read-only IPA compatibility report. Findings are indicators only:
//  static analysis cannot guarantee that a guest app will launch or run.
//

import Foundation
import UIKit

enum LCCompatibilityChecker {
    static func report(for analysis: LCIPAAnalysis, source: String) -> LCCompatibilityReport {
        var findings: [LCCompatibilityFinding] = []

        findings.append(architectureFinding(analysis.architectures))
        findings.append(deploymentFinding(analysis.minimumOS))
        findings.append(bundleIDFinding(analysis.bundleID))
        findings.append(infoPlistFinding(analysis))
        findings.append(frameworksFinding(analysis.frameworks))
        findings.append(dylibsFinding(analysis.dylibs))
        findings.append(entitlementsFinding(analysis.entitlementKeys))
        findings.append(provisioningFinding(analysis.hasProvisioningProfile))
        findings.append(metadataFinding(analysis))

        return LCCompatibilityReport(
            id: UUID(),
            date: Date(),
            fileName: analysis.fileName,
            bundleID: analysis.bundleID,
            appName: analysis.appName,
            source: source,
            findings: findings
        )
    }

    static func report(from record: LCIPAImportRecord) -> LCCompatibilityReport {
        let pseudo = LCIPAAnalysis(
            fileName: record.fileName,
            appName: record.appName,
            bundleID: record.bundleID,
            version: record.version,
            build: record.build,
            minimumOS: record.minimumOS,
            architectures: record.architectures,
            frameworks: record.frameworks,
            dylibs: record.dylibs,
            entitlementKeys: record.entitlementKeys,
            hasProvisioningProfile: false,
            size: record.size,
            warnings: []
        )
        return report(for: pseudo, source: "IPA Version History record")
    }

    private static func finding(
        _ category: LCCompatibilityCategory,
        _ verdict: LCCompatibilityVerdict,
        _ title: String,
        _ detail: String
    ) -> LCCompatibilityFinding {
        LCCompatibilityFinding(id: UUID(), category: category, verdict: verdict, title: title, detail: detail)
    }

    private static func architectureFinding(_ architectures: [String]) -> LCCompatibilityFinding {
        guard !architectures.isEmpty else {
            return finding(.architecture, .cannotDetermine, "Architecture not read", "The executable header could not be parsed. Verify the binary manually.")
        }
        if architectures.contains("arm64") {
            var verdict: LCCompatibilityVerdict = .compatible
            if architectures.allSatisfy({ $0 == "arm64e" }) { verdict = .warning }
            return finding(
                .architecture,
                verdict,
                "64-bit ARM executable found",
                "Architectures: \(architectures.joined(separator: ", ")). arm64 is the expected architecture for modern iOS devices."
            )
        }
        if architectures.contains("arm64e") {
            return finding(.architecture, .warning, "arm64e only", "arm64e slices can be rejected outside the App Store. Check on a real device.")
        }
        return finding(.architecture, .potentialIssue, "No arm64 slice", "Architectures: \(architectures.joined(separator: ", ")). 64-bit iOS devices may not run this binary.")
    }

    private static func deploymentFinding(_ minimumOS: String) -> LCCompatibilityFinding {
        guard minimumOS != "unknown", let required = versionTuple(minimumOS) else {
            return finding(.deploymentTarget, .cannotDetermine, "Minimum OS unknown", "MinimumOSVersion is missing or not numeric.")
        }
        let device = versionTuple(UIDevice.current.systemVersion) ?? (0, 0, 0)
        if isVersion(device, atLeast: required) {
            return finding(.deploymentTarget, .compatible, "Device firmware meets the minimum", "MinimumOSVersion \(minimumOS); device iOS \(UIDevice.current.systemVersion).")
        }
        return finding(.deploymentTarget, .potentialIssue, "Device firmware may be too old", "MinimumOSVersion \(minimumOS); device iOS \(UIDevice.current.systemVersion).")
    }

    private static func bundleIDFinding(_ bundleID: String) -> LCCompatibilityFinding {
        guard bundleID != "unknown", !bundleID.isEmpty else {
            return finding(.bundleID, .warning, "Bundle ID missing", "CFBundleIdentifier is absent. Installation may fail.")
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-"))
        if bundleID.unicodeScalars.allSatisfy({ allowed.contains($0) }), bundleID.contains(".") {
            return finding(.bundleID, .compatible, "Bundle ID looks well formed", bundleID)
        }
        return finding(.bundleID, .warning, "Unusual Bundle ID", "\(bundleID) contains unexpected characters or no dot separator.")
    }

    private static func infoPlistFinding(_ analysis: LCIPAAnalysis) -> LCCompatibilityFinding {
        let missing = [
            analysis.appName == "unknown" ? "CFBundleDisplayName/Name" : nil,
            analysis.version == "unknown" ? "CFBundleShortVersionString" : nil,
            analysis.build == "unknown" ? "CFBundleVersion" : nil
        ].compactMap { $0 }
        if missing.isEmpty {
            return finding(.infoPlist, .compatible, "Core Info.plist keys present", "Name, version and build are readable.")
        }
        return finding(.infoPlist, .warning, "Some Info.plist keys are missing", "Missing or unreadable: \(missing.joined(separator: ", ")).")
    }

    private static func frameworksFinding(_ frameworks: [String]) -> LCCompatibilityFinding {
        if frameworks.isEmpty {
            return finding(.frameworks, .compatible, "No embedded frameworks detected", "Only top-level .framework bundles were scanned.")
        }
        return finding(.frameworks, .cannotDetermine, "Embedded frameworks found", "\(frameworks.count) framework(s): \(frameworks.joined(separator: ", ")). Their architecture and code signature were not verified.")
    }

    private static func dylibsFinding(_ dylibs: [String]) -> LCCompatibilityFinding {
        if dylibs.isEmpty {
            return finding(.dylibs, .compatible, "No top-level dylibs detected", "TweakLoader injection is still controlled by app settings.")
        }
        return finding(.dylibs, .warning, "Top-level dylibs found", "\(dylibs.count) dylib(s): \(dylibs.joined(separator: ", ")). Injected libraries may conflict with LiveContainer's loader.")
    }

    private static func entitlementsFinding(_ keys: [String]) -> LCCompatibilityFinding {
        if keys.isEmpty {
            return finding(.entitlements, .cannotDetermine, "No embedded entitlements file found", "Normal LiveContainer signing does not emit entitlements; app behavior may be affected.")
        }
        return finding(.entitlements, .warning, "Entitlements detected", "Keys: \(keys.joined(separator: ", ")). Normal signing does not grant these entitlements; verify on a device.")
    }

    private static func provisioningFinding(_ present: Bool) -> LCCompatibilityFinding {
        if present {
            return finding(.provisioning, .cannotDetermine, "Provisioning file is embedded", "Normal LiveContainer signing does not apply a provisioning profile. The embedded file's validity was not checked.")
        }
        return finding(.provisioning, .cannotDetermine, "No embedded provisioning file", "Provisioning cannot be evaluated from static metadata alone.")
    }

    private static func metadataFinding(_ analysis: LCIPAAnalysis) -> LCCompatibilityFinding {
        var anomalies: [String] = []
        if analysis.size <= 0 { anomalies.append("Reported file size is zero") }
        if !analysis.warnings.isEmpty { anomalies.append(contentsOf: analysis.warnings) }
        if anomalies.isEmpty {
            return finding(.metadata, .compatible, "No metadata anomalies detected", "Basic metadata is internally consistent.")
        }
        return finding(.metadata, .warning, "Metadata anomalies detected", anomalies.joined(separator: " "))
    }

    private static func isVersion(_ lhs: (Int, Int, Int), atLeast rhs: (Int, Int, Int)) -> Bool {
        if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
        if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
        return lhs.2 >= rhs.2
    }

    private static func versionTuple(_ text: String) -> (Int, Int, Int)? {
        let parts = text.split(separator: ".").map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        let padded = parts.map { $0 ?? 0 } + [0, 0, 0]
        return (padded[0], padded[1], padded[2])
    }
}
