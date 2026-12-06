//
//  LCAppDetailView.swift
//  LiveContainerSwiftUI
//
//  Additive app-details screen. Reads model data only; never changes signing,
//  loader or container schema. Mutating actions delegate to existing upstream
//  methods (runApp, forceResign, navigation to LCAppSettingsView).
//

import SwiftUI
import UIKit

struct LCAppDetailView: View {
    @ObservedObject private var model: LCAppModel
    @EnvironmentObject private var sharedModel: SharedModel
    @Environment(\.presentationMode) private var presentationMode

    @State private var bundleSize: Int64? = nil
    @State private var isCalculatingSize = false
    @State private var showSettings = false
    @State private var showProfiles = false
    @State private var showVersionHistory = false
    @State private var showCompatibility = false
    @State private var showSnapshot = false
    @State private var showForceSignConfirm = false
    @State private var showDeleteConfirm = false
    @State private var actionMessage: String? = nil

    init(model: LCAppModel) {
        self.model = model
    }

    var appInfo: LCAppInfo { model.appInfo }

    var body: some View {
        ScrollView {
            VStack(spacing: ModernTheme.spacing) {
                // MARK: Header
                VStack(spacing: 14) {
                    ZStack(alignment: .bottomTrailing) {
                        IconImageView(icon: appInfo.iconIsDarkIcon(darkModeIcon))
                            .frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .shadow(color: Color.black.opacity(0.16), radius: 12, x: 0, y: 4)
                    }
                    Text(appInfo.displayName() ?? "Unknown")
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(model.bundleIdentifier)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                }
                .modernCard()
                .padding(.horizontal, 4)

                // MARK: Identity
                VStack(alignment: .leading, spacing: 10) {
                    ModernSectionHeader(title: "Identity", systemImage: "textformat")
                    ModernInfoRow(title: "App name", value: appInfo.displayName() ?? "—")
                    ModernInfoRow(title: "Bundle ID", value: model.bundleIdentifier, systemImage: "tag")
                    ModernInfoRow(title: "Version", value: model.version, systemImage: "number")
                    ModernInfoRow(title: "Build", value: appInfo.info()["CFBundleVersion"] as? String ?? "—", systemImage: "tag.fill")
                    if let minOS = appInfo.info()["MinimumOSVersion"] as? String {
                        ModernInfoRow(title: "Minimum OS", value: minOS, systemImage: "applelogo")
                    }
                    ModernInfoRow(title: "Architecture", value: model.uiIs32bit ? "32-bit" : "64-bit", systemImage: "cpu")
                    ModernInfoRow(title: "Shared container", value: model.uiIsShared ? "Yes" : "No", systemImage: "person.2")
                }
                .modernCard()
                .padding(.horizontal, 4)

                // MARK: Status
                VStack(alignment: .leading, spacing: 10) {
                    ModernSectionHeader(title: "Status", systemImage: "info.circle")
                    ModernInfoRow(title: "JIT needed", value: (model.uiIsJITNeeded || model.uiIs32bit) ? "Yes" : "No", systemImage: "bolt.fill")
                    ModernInfoRow(title: "Locked", value: model.uiIsLocked ? "Yes" : "No", systemImage: "lock.fill")
                    ModernInfoRow(title: "Hidden", value: model.uiIsHidden ? "Yes" : "No", systemImage: "eye.slash")
                    ModernInfoRow(title: "Force resign (dontSign)", value: model.uiDontSign ? "Enabled (unsigned)" : "Disabled (signed)", systemImage: model.uiDontSign ? "exclamationmark.triangle" : "checkmark.seal")
                    ModernInfoRow(title: "Last launch", value: launchDateString, systemImage: "clock")
                    ModernInfoRow(title: "Installed", value: installDateString, systemImage: "arrow.down.app")
                    ModernInfoRow(title: "App is running", value: model.isAppRunning ? "Yes" : "No", systemImage: model.isAppRunning ? "circle.fill" : "circle")
                }
                .modernCard()
                .padding(.horizontal, 4)

                // MARK: Size
                VStack(alignment: .leading, spacing: 10) {
                    ModernSectionHeader(title: "Storage", systemImage: "internaldrive")
                    if isCalculatingSize {
                        ModernLoadingRow(label: "Calculating size…")
                    } else if let size = bundleSize {
                        ModernInfoRow(title: "App bundle", value: ByteCountFormatter.string(fromByteCount: size, countStyle: .file), systemImage: "archivebox")
                    } else {
                        ModernUnavailableRow(title: "App bundle size")
                    }
                }
                .modernCard()
                .padding(.horizontal, 4)

                // MARK: Containers
                if !model.uiContainers.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ModernSectionHeader(title: "Data containers", systemImage: "folder")
                        ForEach(model.uiContainers, id: \.folderName) { container in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: container.isShared ? "person.2.fill" : "folder.fill")
                                        .foregroundStyle(.tint)
                                    Text(container.name)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(container.isShared ? "Shared" : "Private")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                ModernInfoRow(title: "Folder", value: container.folderName, systemImage: "doc")
                                ModernInfoRow(title: "Keychain group", value: container.keychainGroupId >= 0 ? "\(container.keychainGroupId)" : "Not set", systemImage: "key")
                                if let appId = container.appIdentifier {
                                    ModernInfoRow(title: "App identifier", value: appId, systemImage: "at")
                                }
                            }
                            .padding(9)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .modernCard()
                    .padding(.horizontal, 4)
                }

                // MARK: Actions
                VStack(spacing: 10) {
                    ModernSectionHeader(title: "Actions", systemImage: "gearshape")

                    Button {
                        Task {
                            do {
                                try await LCLaunchCoordinator.launch(model, source: "App Details")
                            } catch {
                                actionMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        Label("Run app", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isAppRunning)

                    Button {
                        showForceSignConfirm = true
                    } label: {
                        Label("Force re-sign", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.isAppRunning || model.isSigningInProgress)

                    Button {
                        showProfiles = true
                    } label: {
                        Label("Manage profiles", systemImage: "person.crop.square")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showVersionHistory = true
                    } label: {
                        Label("IPA version history", systemImage: "clock.arrow.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showCompatibility = true
                    } label: {
                        Label("Compatibility check", systemImage: "checkmark.shield")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showSnapshot = true
                    } label: {
                        Label("Create snapshot", systemImage: "camera.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showSettings = true
                    } label: {
                        Label("Open app settings", systemImage: "slider.horizontal.3")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete app", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, 4)

                if let message = actionMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.horizontal)
                }

                Spacer(minLength: 20)
            }
            .padding(.vertical, ModernTheme.spacing)
        }
        .navigationTitle(appInfo.displayName() ?? "App details")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            calculateBundleSize()
        }
        .alert("Force re-sign this app?", isPresented: $showForceSignConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Re-sign", role: .destructive) {
                Task {
                    do {
                        try await model.forceResign()
                        actionMessage = "Re-signing completed."
                        LCActivityLogger.log(.signing, appKey: Self.appKey(model), appName: model.displayName, status: .success, message: "Force re-sign completed for \(model.displayName)")
                    } catch {
                        actionMessage = error.localizedDescription
                        LCActivityLogger.log(.signing, appKey: Self.appKey(model), appName: model.displayName, status: .failure, message: "Force re-sign failed for \(model.displayName)", detail: error.localizedDescription)
                    }
                }
            }
        } message: {
            Text("This will re-sign the app using the host certificate. The app will not run while signing is in progress.")
        }
        .alert("Delete app?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                deleteApp()
            }
        } message: {
            Text("This removes the app bundle from LiveContainer. Its data containers are not deleted by this screen.")
        }
        .sheet(isPresented: $showSettings) {
            NavigationView {
                LCAppSettingsView(model: model)
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showProfiles) {
            NavigationView {
                LCProfileManagerView(initialAppKey: Self.appKey(model))
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showVersionHistory) {
            NavigationView {
                LCIPAHistoryView(initialBundleID: model.bundleIdentifier)
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showCompatibility) {
            NavigationView {
                LCCompatibilityCheckerView(initialBundleID: model.bundleIdentifier)
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showSnapshot) {
            NavigationView {
                LCSnapshotView(initialAppKey: Self.appKey(model))
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
    }

    // MARK: - Private

    private var darkModeIcon: Bool {
        LCUtils.appGroupUserDefault.bool(forKey: "darkModeIcon")
    }

    private var launchDateString: String {
        guard let date = appInfo.lastLaunched else { return "Never" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private var installDateString: String {
        guard let date = appInfo.installationDate else { return "Unknown" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func calculateBundleSize() {
        guard let bundlePath = appInfo.bundlePath(), !isCalculatingSize else { return }
        isCalculatingSize = true
        DispatchQueue.global(qos: .userInitiated).async {
            let size = Self.folderSize(at: URL(fileURLWithPath: bundlePath))
            DispatchQueue.main.async {
                self.bundleSize = size
                self.isCalculatingSize = false
            }
        }
    }

    private static func folderSize(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey], options: [], errorHandler: nil) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let vals = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]),
                  vals.isRegularFile == true else { continue }
            total += Int64(vals.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    private static func appKey(_ model: LCAppModel) -> String {
        "\(model.bundleIdentifier)|\(model.appInfo.relativeBundlePath ?? "")"
    }

    private func deleteApp() {
        guard let bundlePath = appInfo.bundlePath() else { return }
        let url = URL(fileURLWithPath: bundlePath)
        do {
            try FileManager.default.removeItem(at: url)
            sharedModel.apps.removeAll { $0 === model }
            sharedModel.hiddenApps.removeAll { $0 === model }
            sharedModel.arm32EmuApps.removeAll { $0 === model }
            let remaining = sharedModel.apps + sharedModel.hiddenApps
            let schemes = Set(remaining.flatMap { $0.appInfo.urlSchemes() as? [String] ?? [] })
            UserDefaults.lcShared().set(Array(schemes), forKey: "LCGuestURLSchemes")
            LCActivityLogger.log(.library, appKey: Self.appKey(model), appName: model.displayName, status: .success, message: "Deleted app bundle for \(model.displayName); data containers were not deleted")
            presentationMode.wrappedValue.dismiss()
        } catch {
            actionMessage = error.localizedDescription
            LCActivityLogger.log(.library, appKey: Self.appKey(model), appName: model.displayName, status: .failure, message: "App deletion failed", detail: error.localizedDescription)
        }
    }
}

// MARK: - Preview

#if DEBUG
struct LCAppDetailView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            if let info = LCAppInfo(bundlePath: "") {
                NavigationView {
                    LCAppDetailView(model: LCAppModel(appInfo: info))
                }
            } else {
                Text("No preview app")
            }
        }
    }
}
#endif