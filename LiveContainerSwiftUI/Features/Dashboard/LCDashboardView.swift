//
//  LCDashboardView.swift
//  LiveContainerSwiftUI
//
//  Dashboard built only from values the host can actually read. Nothing is
//  cached as a fake metric; unmeasured values stay unmeasured until requested.
//

import SwiftUI

struct LCDashboardView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @ObservedObject private var store = LCFeatureStore.shared
    @StateObject private var storageModel = LCStorageManagementModel()

    @State private var latestBackup: Date?
    @State private var isMeasuring = false
    @State private var measured = false

    var onOpenTool: ((ToolDestination) -> Void)?

    private var favoriteCount: Int {
        let keys = LCUtils.appGroupUserDefault.array(forKey: "LCModernFavorites") as? [String] ?? []
        let apps = sharedModel.apps + sharedModel.hiddenApps
        return keys.filter { key in apps.contains { LCLaunchCoordinator.appKey(for: $0) == key } }.count
    }

    private var lastLaunch: Date? {
        store.state.launches.first?.date ?? sharedModel.apps.compactMap { $0.appInfo.lastLaunched }.max()
    }

    private var failedLaunches: Int {
        store.state.launches.filter { !$0.succeeded }.count
    }

    var body: some View {
        List {
            Section("Library") {
                ModernInfoRow(title: "Installed apps", value: "\(sharedModel.apps.count)", systemImage: "square.stack.3d.up")
                ModernInfoRow(title: "Hidden apps", value: "\(sharedModel.hiddenApps.count)", systemImage: "eye.slash")
                ModernInfoRow(title: "Favorites", value: "\(favoriteCount)", systemImage: "star.fill")
                ModernInfoRow(title: "Last launch", value: lastLaunch?.lcDisplayString ?? "Never", systemImage: "clock")
            }

            Section("Activity") {
                ModernInfoRow(title: "Recorded launches", value: "\(store.state.launches.count)", systemImage: "play.circle")
                ModernInfoRow(title: "Failed launches", value: "\(failedLaunches)", systemImage: "xmark.circle")
                ModernInfoRow(
                    title: "Latest backup",
                    value: latestBackup?.lcDisplayString ?? (store.state.snapshots.first?.createdAt.lcDisplayString ?? "None recorded"),
                    systemImage: "externaldrive"
                )
                ModernInfoRow(
                    title: "Latest error",
                    value: latestError,
                    systemImage: "exclamationmark.triangle"
                )
            }

            Section("Storage") {
                if measured, let breakdown = storageModel.breakdown {
                    ModernInfoRow(title: "Measured storage", value: LCFileHelper.formattedSize(breakdown.totalSize), systemImage: "internaldrive")
                    ModernInfoRow(title: "Application data", value: LCFileHelper.formattedSize(breakdown.containersSize + breakdown.appGroupSize), systemImage: "folder")
                } else if let error = storageModel.errorInfo {
                    ModernInfoRow(title: "Storage measurement", value: error, systemImage: "xmark.circle")
                } else {
                    Button {
                        measure()
                    } label: {
                        Label("Measure storage on demand", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(isMeasuring)
                    Text("Storage is not scanned continuously. Tap to measure accessible folders.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if isMeasuring {
                    ModernLoadingRow(label: "Measuring…")
                }
            }

            Section("Go to") {
                dashboardButton(title: "Launch Center", image: "bolt.circle", destination: .launchCenter)
                dashboardButton(title: "Compatibility Checker", image: "checkmark.shield", destination: .compatibility)
                dashboardButton(title: "Storage Manager", image: "internaldrive", destination: .storage)
                dashboardButton(title: "Activity Center", image: "list.bullet", destination: .activityCenter)
                dashboardButton(title: "Library Health", image: "stethoscope", destination: .health)
                if let onOpenTool {
                    Button {
                        onOpenTool(.quickActions)
                    } label: {
                        Label("Quick Actions", systemImage: "bolt.circle")
                    }
                }
            }
        }
        .navigationTitle("Dashboard")
        .onAppear {
            latestBackup = Self.newestBackupDate()
        }
    }

    private var latestError: String {
        if let hostError = UserDefaults.standard.string(forKey: "error"), !hostError.isEmpty {
            return LCRedactor.clean(hostError)
        }
        if let failure = store.state.events.first(where: { $0.severity == .error }) {
            return failure.message
        }
        return "None recorded"
    }

    @ViewBuilder
    private func dashboardButton(title: String, image: String, destination: ToolDestination) -> some View {
        if let onOpenTool {
            Button {
                onOpenTool(destination)
            } label: {
                Label(title, systemImage: image)
            }
        } else {
            HStack {
                Label(title, systemImage: image)
                Spacer()
                Text("Open from Tools")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func measure() {
        isMeasuring = true
        Task {
            await storageModel.refresh(apps: sharedModel.apps, hiddenApps: sharedModel.hiddenApps)
            await MainActor.run {
                isMeasuring = false
                measured = storageModel.breakdown != nil
            }
        }
    }

    private static func newestBackupDate() -> Date? {
        let dir = LCPath.docPath.appendingPathComponent("Backups", isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.creationDateKey]
        )) ?? []
        return files.compactMap { try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate }.max()
    }
}
