//
//  LCFeatureModels.swift
//  LiveContainerSwiftUI
//
//  Additive data models for the custom fork. These types describe only data the
//  host app can actually observe. They never alter upstream persistence or the
//  signing/loader core.
//

import Foundation

enum LCActivityKind: String, Codable, CaseIterable {
    case importIPA
    case installation
    case launch
    case signing
    case backup
    case restore
    case containerAccess
    case entitlementInspection
    case appGroupsInspection
    case appError
    case compatibility
    case storage
    case library
    case quickAction
    case profile
    case system

    var displayName: String {
        switch self {
        case .importIPA: return "IPA import"
        case .installation: return "Installation"
        case .launch: return "Launch"
        case .signing: return "Signing diagnostics"
        case .backup: return "Backup"
        case .restore: return "Restore"
        case .containerAccess: return "Container access"
        case .entitlementInspection: return "Entitlement inspection"
        case .appGroupsInspection: return "App Groups inspection"
        case .appError: return "App error"
        case .compatibility: return "Compatibility"
        case .storage: return "Storage"
        case .library: return "Library"
        case .quickAction: return "Quick action"
        case .profile: return "Profile"
        case .system: return "System"
        }
    }

    var systemImage: String {
        switch self {
        case .importIPA: return "doc.badge.plus"
        case .installation: return "square.stack.3d.down.right"
        case .launch: return "play.circle"
        case .signing: return "signature"
        case .backup: return "externaldrive.badge.plus"
        case .restore: return "arrow.clockwise"
        case .containerAccess: return "folder.badge.gearshape"
        case .entitlementInspection: return "key.viewfinder"
        case .appGroupsInspection: return "person.3"
        case .appError: return "exclamationmark.triangle"
        case .compatibility: return "checkmark.shield"
        case .storage: return "internaldrive"
        case .library: return "square.stack.3d.up"
        case .quickAction: return "bolt.circle"
        case .profile: return "person.crop.square"
        case .system: return "gearshape"
        }
    }
}

enum LCActivityStatus: String, Codable {
    case success
    case failure
    case warning
    case info

    var displayName: String { rawValue.capitalized }
}

enum LCActivitySeverity: String, Codable, CaseIterable {
    case info
    case warning
    case error

    var displayName: String { rawValue.capitalized }
}

struct LCActivityEvent: Codable, Identifiable {
    var id: UUID
    var date: Date
    var kind: LCActivityKind
    var appKey: String?
    var appName: String?
    var status: LCActivityStatus
    var severity: LCActivitySeverity
    var message: String
    var detail: String?
}

struct LCLaunchRecord: Codable, Identifiable {
    var id: UUID
    var date: Date
    var appKey: String
    var appName: String
    var bundleID: String
    var succeeded: Bool
    var error: String?
    var jitConfiguration: String
    var source: String
}

struct LCAppProfile: Codable, Identifiable {
    var id: UUID
    var name: String
    var note: String
    var isFavorite: Bool
    var preferredGrid: Bool?
    var launchInMultitask: Bool?
    var createdAt: Date
    var updatedAt: Date
}

struct LCIPAImportRecord: Codable, Identifiable {
    var id: UUID
    var date: Date
    var fileName: String
    var sha256: String
    var size: Int64
    var bundleID: String
    var appName: String
    var version: String
    var build: String
    var minimumOS: String
    var architectures: [String]
    var frameworks: [String]
    var dylibs: [String]
    var entitlementKeys: [String]
    var status: LCActivityStatus
    var error: String?
}

struct LCSnapshotRecord: Codable, Identifiable {
    var id: UUID
    var appKey: String
    var appName: String
    var createdAt: Date
    var archivePath: String
    var manifestPath: String
    var checksum: String
    var size: Int64
    var itemCount: Int
    var includesAccessibleData: Bool
    var excludedNote: String?
}

enum LCQuickActionKind: String, Codable, CaseIterable, Identifiable {
    case importIPA
    case openLibrary
    case recentApps
    case launchFavorite
    case createSnapshot
    case storageManager
    case inspectEntitlements
    case appGroupsExplorer
    case compatibilityCheck
    case activityCenter
    case scanLibrary
    case appearance

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .importIPA: return "Import IPA"
        case .openLibrary: return "Open App Library"
        case .recentApps: return "Recent apps"
        case .launchFavorite: return "Launch favorite app"
        case .createSnapshot: return "Create snapshot"
        case .storageManager: return "Storage Manager"
        case .inspectEntitlements: return "Inspect entitlements"
        case .appGroupsExplorer: return "App Groups Explorer"
        case .compatibilityCheck: return "Compatibility check"
        case .activityCenter: return "Activity Center"
        case .scanLibrary: return "Scan Library"
        case .appearance: return "Appearance"
        }
    }

    var systemImage: String {
        switch self {
        case .importIPA: return "doc.badge.plus"
        case .openLibrary: return "square.stack.3d.up"
        case .recentApps: return "clock.arrow.circlepath"
        case .launchFavorite: return "star.circle"
        case .createSnapshot: return "camera.on.rectangle"
        case .storageManager: return "internaldrive"
        case .inspectEntitlements: return "key.viewfinder"
        case .appGroupsExplorer: return "person.3"
        case .compatibilityCheck: return "checkmark.shield"
        case .activityCenter: return "list.bullet"
        case .scanLibrary: return "stethoscope"
        case .appearance: return "paintbrush"
        }
    }
}

struct LCQuickActionItem: Codable, Identifiable, Hashable {
    var kind: LCQuickActionKind
    var isVisible: Bool
    var isPinned: Bool

    var id: String { kind.rawValue }
}

struct LCQuickActionConfig: Codable {
    enum CodingKeys: String, CodingKey {
        case schemaVersion, items
    }

    var schemaVersion: Int = 1
    var items: [LCQuickActionItem] = LCQuickActionKind.allCases.map {
        LCQuickActionItem(kind: $0, isVisible: true, isPinned: false)
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        let stored = (try? c.decodeIfPresent([LCQuickActionItem].self, forKey: .items)) ?? []
        var result: [LCQuickActionItem] = []
        for kind in LCQuickActionKind.allCases {
            if let existing = stored.first(where: { $0.kind == kind }) {
                result.append(existing)
            } else {
                result.append(LCQuickActionItem(kind: kind, isVisible: false, isPinned: false))
            }
        }
        items = result
    }
}

/// Only actions whose implementation is actually present in this build may be
/// exposed. This list is extended when a milestone lands, never beforehand.
enum LCFeatureRegistry {
    static let availableQuickActions: Set<LCQuickActionKind> = [
        .importIPA, .openLibrary, .activityCenter, .recentApps, .launchFavorite,
        .compatibilityCheck, .scanLibrary, .storageManager, .createSnapshot
    ]

    static func isAvailable(_ kind: LCQuickActionKind) -> Bool {
        availableQuickActions.contains(kind)
    }
}

enum LCCompatibilityCategory: String, Codable, CaseIterable {
    case architecture
    case deploymentTarget
    case bundleID
    case infoPlist
    case frameworks
    case dylibs
    case entitlements
    case provisioning
    case metadata

    var displayName: String {
        switch self {
        case .architecture: return "Mach-O architecture"
        case .deploymentTarget: return "Minimum deployment target"
        case .bundleID: return "Bundle ID"
        case .infoPlist: return "Info.plist"
        case .frameworks: return "Frameworks"
        case .dylibs: return "Dylibs"
        case .entitlements: return "Entitlements"
        case .provisioning: return "Provisioning information"
        case .metadata: return "Metadata anomalies"
        }
    }
}

enum LCCompatibilityVerdict: String, Codable {
    case compatible
    case warning
    case potentialIssue
    case cannotDetermine

    var displayName: String {
        switch self {
        case .compatible: return "Compatible indicator"
        case .warning: return "Warning"
        case .potentialIssue: return "Potential issue"
        case .cannotDetermine: return "Cannot determine"
        }
    }
}

struct LCCompatibilityFinding: Codable, Identifiable {
    var id: UUID
    var category: LCCompatibilityCategory
    var verdict: LCCompatibilityVerdict
    var title: String
    var detail: String
}

struct LCCompatibilityReport: Codable, Identifiable {
    var id: UUID
    var date: Date
    var fileName: String
    var bundleID: String
    var appName: String
    var source: String
    var findings: [LCCompatibilityFinding]
}

enum LCBatchStatus: String, Codable {
    case pending
    case importing
    case success
    case duplicate
    case failed
    case skipped
    case cancelled

    var displayName: String { rawValue.capitalized }
}

struct LCBatchItem: Codable, Identifiable {
    var id: UUID
    var fileName: String
    var storedPath: String
    var sha256: String
    var status: LCBatchStatus
    var error: String?
}

struct LCBatchSession: Codable, Identifiable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var items: [LCBatchItem]
    var isPaused: Bool = false
    var isCancelled: Bool = false
    var finishedAt: Date?

    var completedCount: Int {
        items.filter { item in
            switch item.status {
            case .success, .duplicate, .failed, .skipped, .cancelled: return true
            case .pending, .importing: return false
            }
        }.count
    }

    var progress: Double {
        guard !items.isEmpty else { return 0 }
        return Double(completedCount) / Double(items.count)
    }
}

enum LCHealthStatus: String, Codable, CaseIterable {
    case healthy
    case warning
    case needsInspection
    case unknown

    var displayName: String {
        switch self {
        case .healthy: return "Healthy"
        case .warning: return "Warning"
        case .needsInspection: return "Needs inspection"
        case .unknown: return "Unknown"
        }
    }
}

struct LCHealthIssue: Codable, Identifiable {
    var id: UUID
    var status: LCHealthStatus
    var title: String
    var detail: String
    var suggestion: String
    var appKey: String?
    var appName: String?
}

struct LCHealthReport: Codable, Identifiable {
    var id: UUID
    var date: Date
    var scannedAppCount: Int
    var issues: [LCHealthIssue]
}

struct LCFeatureState: Codable {
    enum CodingKeys: String, CodingKey {
        case schemaVersion, events, launches, profiles, ipaHistory, snapshots, quickActions
        case compatibilityReports, batchSessions, healthReports
    }

    var schemaVersion: Int = 1
    var events: [LCActivityEvent] = []
    var launches: [LCLaunchRecord] = []
    var profiles: [String: [LCAppProfile]] = [:]
    var ipaHistory: [LCIPAImportRecord] = []
    var snapshots: [LCSnapshotRecord] = []
    var quickActions: LCQuickActionConfig = LCQuickActionConfig()
    var compatibilityReports: [LCCompatibilityReport] = []
    var batchSessions: [LCBatchSession] = []
    var healthReports: [LCHealthReport] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        events = (try? c.decodeIfPresent([LCActivityEvent].self, forKey: .events)) ?? []
        launches = (try? c.decodeIfPresent([LCLaunchRecord].self, forKey: .launches)) ?? []
        profiles = (try? c.decodeIfPresent([String: [LCAppProfile]].self, forKey: .profiles)) ?? [:]
        ipaHistory = (try? c.decodeIfPresent([LCIPAImportRecord].self, forKey: .ipaHistory)) ?? []
        snapshots = (try? c.decodeIfPresent([LCSnapshotRecord].self, forKey: .snapshots)) ?? []
        quickActions = (try? c.decodeIfPresent(LCQuickActionConfig.self, forKey: .quickActions)) ?? LCQuickActionConfig()
        compatibilityReports = (try? c.decodeIfPresent([LCCompatibilityReport].self, forKey: .compatibilityReports)) ?? []
        batchSessions = (try? c.decodeIfPresent([LCBatchSession].self, forKey: .batchSessions)) ?? []
        healthReports = (try? c.decodeIfPresent([LCHealthReport].self, forKey: .healthReports)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(events, forKey: .events)
        try c.encode(launches, forKey: .launches)
        try c.encode(profiles, forKey: .profiles)
        try c.encode(ipaHistory, forKey: .ipaHistory)
        try c.encode(snapshots, forKey: .snapshots)
        try c.encode(quickActions, forKey: .quickActions)
        try c.encode(compatibilityReports, forKey: .compatibilityReports)
        try c.encode(batchSessions, forKey: .batchSessions)
        try c.encode(healthReports, forKey: .healthReports)
    }
}
