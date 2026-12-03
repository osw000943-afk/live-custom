//
//  LCContainerBrowserView.swift
//  LiveContainerSwiftUI
//
//  Additive read-only container manager. Container schema and all mutating
//  operations remain owned by upstream LCContainer/LCContainerView.
//

import SwiftUI

struct LCContainerBrowserView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @StateObject private var storageModel = LCStorageManagementModel()

    private var appItems: [LCAppStorageItem] {
        storageModel.breakdown?.appItems ?? []
    }

    var body: some View {
        NavigationView {
            Group {
                if storageModel.isCalculating {
                    ModernLoadingRow(label: "Scanning containers…")
                } else if let error = storageModel.errorInfo {
                    ModernEmptyState(systemImage: "exclamationmark.triangle", title: "Scan failed", message: error)
                } else if appItems.isEmpty {
                    ModernEmptyState(
                        systemImage: "folder",
                        title: "No containers found",
                        message: "Containers are created when an app is launched for the first time."
                    )
                } else {
                    List {
                        if let breakdown = storageModel.breakdown {
                            Section {
                                ModernInfoRow(
                                    title: "Total app data",
                                    value: Self.formatBytes(breakdown.totalSize),
                                    systemImage: "internaldrive"
                                )
                                ModernInfoRow(
                                    title: "App bundles",
                                    value: Self.formatBytes(breakdown.appBundleSize),
                                    systemImage: "app.badge"
                                )
                                ModernInfoRow(
                                    title: "Containers",
                                    value: Self.formatBytes(breakdown.containersSize),
                                    systemImage: "folder"
                                )
                                ModernInfoRow(
                                    title: "Tweaks",
                                    value: Self.formatBytes(breakdown.tweaksSize),
                                    systemImage: "wrench"
                                )
                            } header: {
                                Text("Storage overview")
                            }
                        }

                        Section {
                            ForEach(appItems) { item in
                                NavigationLink {
                                    LCContainerDetailView(item: item)
                                } label: {
                                    LCContainerAppRow(item: item)
                                }
                            }
                        } header: {
                            Text("Apps and containers")
                        }
                    }
                }
            }
            .navigationTitle("Containers")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            await storageModel.refresh(apps: sharedModel.apps, hiddenApps: sharedModel.hiddenApps)
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(storageModel.isCalculating)
                    .accessibilityLabel("Refresh")
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .task {
            await storageModel.refresh(apps: sharedModel.apps, hiddenApps: sharedModel.hiddenApps)
        }
    }

    static func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

struct LCContainerAppRow: View {
    let item: LCAppStorageItem

    var body: some View {
        HStack(spacing: 12) {
            Image(uiImage: item.appModel.appInfo.iconIsDarkIcon(false))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.appModel.displayName)
                    .font(.subheadline.weight(.semibold))
                Text(item.appModel.bundleIdentifier)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(item.containerDetails.count) container(s) · \(LCContainerBrowserView.formatBytes(item.totalSize))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

struct LCContainerDetailView: View {
    let item: LCAppStorageItem

    var body: some View {
        List {
            Section {
                ModernInfoRow(title: "Bundle ID", value: item.appModel.bundleIdentifier)
                ModernInfoRow(title: "Version", value: item.appModel.version)
                ModernInfoRow(title: "App bundle", value: LCContainerBrowserView.formatBytes(item.bundleSize ?? 0))
                ModernInfoRow(title: "Containers", value: LCContainerBrowserView.formatBytes(item.containersSize))
                if let last = item.appModel.appInfo.lastLaunched {
                    ModernInfoRow(title: "Last launch", value: last.formatted(date: .abbreviated, time: .shortened))
                }
            } header: {
                Text("App")
            }

            Section {
                if item.containerDetails.isEmpty {
                    ModernEmptyState(systemImage: "folder.badge.questionmark", title: "No container")
                } else {
                    ForEach(item.containerDetails) { container in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label(container.name, systemImage: container.isExternalContainer ? "externaldrive" : "folder")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(LCContainerBrowserView.formatBytes(container.size))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if let model = item.appModel.uiContainers.first(where: { $0.name == container.name }) {
                                ModernInfoRow(
                                    title: "Keychain group",
                                    value: model.keychainGroupId >= 0 ? "\(model.keychainGroupId)" : "Not set"
                                )
                                ModernInfoRow(title: "App identifier", value: model.appIdentifier ?? "Not set")
                                ModernInfoRow(
                                    title: "Integrity",
                                    value: Self.checkContainer(model),
                                    systemImage: "checkmark.shield"
                                )
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            } header: {
                Text("Data containers")
            }

            Section {
                NavigationLink {
                    LCAppSettingsView(model: item.appModel)
                } label: {
                    Label("Open app settings", systemImage: "gearshape")
                }
            } footer: {
                Text("This screen is read-only. Use app settings for existing container operations.")
            }
        }
        .navigationTitle(item.appModel.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private static func checkContainer(_ container: LCContainer) -> String {
        let url = container.containerURL
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return "Missing folder" }
        let plist = url.appendingPathComponent("LCContainerInfo.plist")
        guard fm.fileExists(atPath: plist.path) else { return "Metadata missing" }
        return NSDictionary(contentsOf: plist) != nil ? "OK" : "Unreadable metadata"
    }
}
