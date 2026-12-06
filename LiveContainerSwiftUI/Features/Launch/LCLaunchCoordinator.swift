//
//  LCLaunchCoordinator.swift
//  LiveContainerSwiftUI
//
//  Wrapper around the existing LCAppModel.runApp() path. It adds preflight
//  reporting and honest logging; it does not alter launching, JIT or signing.
//

import Foundation

enum LCLaunchCoordinator {
    struct Preflight {
        var blockers: [String] = []
        var warnings: [String] = []

        var canLaunch: Bool { blockers.isEmpty }
    }

    static func preflight(for app: LCAppModel) -> Preflight {
        var result = Preflight()
        if app.isAppRunning {
            result.blockers.append("This app is already running.")
        }
        if app.isSigningInProgress {
            result.blockers.append("Signing is in progress. Wait before launching.")
        }
        if app.uiDontSign || LCUtils.appGroupUserDefault.bool(forKey: "LCDontSignApp") {
            result.warnings.append("Configured to run unsigned; signing is skipped by app settings.")
        }
        if let hostError = UserDefaults.standard.string(forKey: "error"), !hostError.isEmpty {
            result.warnings.append("A host error is recorded: \(LCRedactor.clean(hostError))")
        }
        return result
    }

    static func jitDescription(for app: LCAppModel) -> String {
        if app.uiIsJITNeeded || app.uiIs32bit {
            return "Required by configuration. Runtime JIT state is not exposed by the loader."
        }
        return "Not required by configuration. Runtime JIT state is not exposed by the loader."
    }

    @discardableResult
    static func launch(_ app: LCAppModel, source: String) async throws -> Bool {
        let check = preflight(for: app)
        guard check.canLaunch else {
            let reason = check.blockers.joined(separator: " ")
            LCActivityLogger.recordLaunch(
                appKey: appKey(for: app),
                appName: app.displayName,
                bundleID: app.bundleIdentifier,
                succeeded: false,
                error: reason,
                jitConfiguration: jitDescription(for: app),
                source: source
            )
            throw LCLaunchError.blocked(reason)
        }
        do {
            try await app.runApp()
            LCActivityLogger.recordLaunch(
                appKey: appKey(for: app),
                appName: app.displayName,
                bundleID: app.bundleIdentifier,
                succeeded: true,
                error: nil,
                jitConfiguration: jitDescription(for: app),
                source: source
            )
            return true
        } catch {
            LCActivityLogger.recordLaunch(
                appKey: appKey(for: app),
                appName: app.displayName,
                bundleID: app.bundleIdentifier,
                succeeded: false,
                error: error.localizedDescription,
                jitConfiguration: jitDescription(for: app),
                source: source
            )
            throw error
        }
    }

    static func appKey(for app: LCAppModel) -> String {
        "\(app.bundleIdentifier)|\(app.appInfo.relativeBundlePath ?? "")"
    }
}

enum LCLaunchError: LocalizedError {
    case blocked(String)

    var errorDescription: String? {
        switch self {
        case .blocked(let reason): return reason
        }
    }
}
