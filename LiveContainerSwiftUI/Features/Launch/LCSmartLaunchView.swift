//
//  LCSmartLaunchView.swift
//  LiveContainerSwiftUI
//
//  Launch center built on recorded, real launch attempts. It selects apps from
//  existing favorites and launch records, checks observable preconditions and
//  calls the same runApp path used by App Library and App Details.
//

import SwiftUI

struct LCSmartLaunchView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @EnvironmentObject private var sharedModel: SharedModel

    @State private var selectedAppKey: String?
    @State private var selectedRecord: LCLaunchRecord?
    @State private var actionMessage: String?

    private var allApps: [LCAppModel] {
        sharedModel.apps + sharedModel.hiddenApps
    }

    private var favoriteKeys: [String] {
        LCUtils.appGroupUserDefault.array(forKey: "LCModernFavorites") as? [String] ?? []
    }

    private var favoriteApps: [LCAppModel] {
        favoriteKeys.compactMap { app(forKey: $0) }
    }

    private var recentApps: [LCAppModel] {
        var seen: Set<String> = []
        return store.state.launches.compactMap { record -> LCAppModel? in
            guard !seen.contains(record.appKey), let app = app(forKey: record.appKey) else { return nil }
            seen.insert(record.appKey)
            return app
        }
    }

    private var launches: [LCLaunchRecord] { store.state.launches }

    private var selectedApp: LCAppModel? {
        guard let selectedAppKey else { return nil }
        return app(forKey: selectedAppKey)
    }

    var body: some View {
        List {
            Section {
                Text("Launches are recorded only when this host actually requests one. JIT state shown here comes from app configuration; the loader does not expose realtime JIT status.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Statistics") {
                ModernInfoRow(title: "Recorded launches", value: "\(launches.count)", systemImage: "number")
                ModernInfoRow(title: "Successful", value: "\(launches.filter { $0.succeeded }.count)", systemImage: "checkmark.circle")
                ModernInfoRow(title: "Failed", value: "\(launches.filter { !$0.succeeded }.count)", systemImage: "xmark.circle")
                ModernInfoRow(title: "Last 7 days", value: "\(launches.filter { $0.date > Date().addingTimeInterval(-7 * 24 * 3600) }.count)", systemImage: "calendar")
                ModernInfoRow(title: "Most launched", value: mostLaunchedName, systemImage: "trophy")
                ModernInfoRow(title: "Last launch", value: launches.first?.date.lcDisplayString ?? "Never", systemImage: "clock")
            }

            Section("Preflight") {
                if let app = selectedApp {
                    ModernInfoRow(title: "App", value: app.displayName, systemImage: "app.badge")
                    ModernInfoRow(title: "Bundle ID", value: app.bundleIdentifier, systemImage: "tag")
                    ModernInfoRow(title: "JIT", value: LCLaunchCoordinator.jitDescription(for: app), systemImage: "bolt")
                    ForEach(LCLaunchCoordinator.preflight(for: app).blockers, id: \.self) { blocker in
                        Text(blocker)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    ForEach(LCLaunchCoordinator.preflight(for: app).warnings, id: \.self) { warning in
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Button {
                        launch(app)
                    } label: {
                        Label("Launch \(app.displayName)", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!LCLaunchCoordinator.preflight(for: app).canLaunch)
                } else {
                    Text("Select an app from Favorites or Recent apps to inspect its preflight state.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Favorites") {
                if favoriteApps.isEmpty {
                    Text("No favorites yet. Add one from the App Library.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(favoriteApps, id: \.self) { app in
                        appRow(app)
                    }
                }
            }

            Section("Recent apps") {
                if recentApps.isEmpty {
                    Text("No launch records yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(recentApps, id: \.self) { app in
                        appRow(app)
                    }
                }
            }

            Section("Launch history") {
                if launches.isEmpty {
                    ModernEmptyState(systemImage: "clock.arrow.circlepath", title: "No launches recorded")
                } else {
                    ForEach(launches) { record in
                        Button {
                            selectedRecord = record
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: record.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(record.succeeded ? .green : .red)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.appName)
                                        .font(.footnote.weight(.medium))
                                    Text("\(record.date.lcDisplayString) · \(record.source)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section("Recorded errors") {
                let failures = launches.filter { !$0.succeeded }
                if failures.isEmpty {
                    Text("No launch errors recorded.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(failures) { record in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(record.appName) · \(record.date.lcDisplayString)")
                                .font(.caption.weight(.semibold))
                            Text(record.error ?? "No error text supplied")
                                .font(.caption2)
                                .foregroundStyle(.red)
                        }
                    }
                }
            }

            if let actionMessage {
                Section {
                    Text(actionMessage)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Launch Center")
        .sheet(item: $selectedRecord) { record in
            NavigationView {
                List {
                    ModernInfoRow(title: "App", value: record.appName)
                    ModernInfoRow(title: "Bundle ID", value: record.bundleID)
                    ModernInfoRow(title: "Time", value: record.date.lcDisplayString)
                    ModernInfoRow(title: "Succeeded", value: record.succeeded ? "Yes" : "No")
                    ModernInfoRow(title: "Source", value: record.source)
                    ModernInfoRow(title: "JIT", value: record.jitConfiguration)
                    Section("Error") {
                        Text(record.error ?? "No error text supplied")
                            .font(.footnote)
                            .textSelection(.enabled)
                    }
                }
                .navigationTitle("Launch details")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { selectedRecord = nil }
                    }
                }
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .onAppear {
            LCActivityLogger.log(.quickAction, status: .info, message: "Launch Center opened")
        }
    }

    private func mostLaunchedName -> String {
        guard !launches.isEmpty else { return "—" }
        var counts: [String: Int] = [:]
        for record in launches { counts[record.appName, default: 0] += 1 }
        guard let top = counts.max(by: { $0.value < $1.value }) else { return "—" }
        return "\(top.key) (\(top.value))"
    }

    private func app(forKey key: String) -> LCAppModel? {
        allApps.first { LCLaunchCoordinator.appKey(for: $0) == key }
    }

    private func appRow(_ app: LCAppModel) -> some View {
        HStack(spacing: 10) {
            Button {
                selectedAppKey = LCLaunchCoordinator.appKey(for: app)
            } label: {
                HStack(spacing: 10) {
                    IconImageView(icon: app.appInfo.iconIsDarkIcon(LCUtils.appGroupUserDefault.bool(forKey: "darkModeIcon")))
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.displayName)
                            .font(.footnote.weight(.medium))
                            .lineLimit(2)
                        Text(app.bundleIdentifier)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                launch(app)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Launch \(app.displayName)")
            .disabled(!LCLaunchCoordinator.preflight(for: app).canLaunch)
        }
    }

    private func launch(_ app: LCAppModel) {
        selectedAppKey = LCLaunchCoordinator.appKey(for: app)
        Task {
            do {
                try await LCLaunchCoordinator.launch(app, source: "Launch Center")
                await MainActor.run { actionMessage = "Launch requested for \(app.displayName)." }
            } catch {
                await MainActor.run { actionMessage = error.localizedDescription }
            }
        }
    }
}
