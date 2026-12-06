//
//  LCLibraryHealthView.swift
//  LiveContainerSwiftUI
//
//  Health report UI. Suggestions are advisory; no repair action deletes data.
//

import SwiftUI

struct LCLibraryHealthView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @EnvironmentObject private var sharedModel: SharedModel
    @State private var isScanning = false
    @State private var report: LCHealthReport?
    @State private var appFilter: String?
    @State private var message: String?

    var body: some View {
        List {
            Section {
                Text("Checks app records, metadata, icons, container references, duplicate IPAs, unlinked backups and temporary leftovers. The scanner is read-only and never deletes or repairs data automatically.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button {
                    Task { await scan(filter: nil) }
                } label: {
                    Label("Scan library", systemImage: "stethoscope")
                }
                .disabled(isScanning)

                Button {
                    scanSelectedApp()
                } label: {
                    Label("Scan one app", systemImage: "app.badge.magnifyingglass")
                }
                .disabled(isScanning)

                Picker("Single app", selection: $appFilter) {
                    Text("Entire library").tag(nil as String?)
                    ForEach(sharedModel.apps + sharedModel.hiddenApps, id: \.self) { app in
                        Text(app.displayName).tag(LCLaunchCoordinator.appKey(for: app) as String?)
                    }
                }

                if isScanning {
                    ModernLoadingRow(label: "Scanning…")
                }
            }

            if let report {
                Section("Latest report") {
                    ModernInfoRow(title: "Time", value: report.date.lcDisplayString, systemImage: "calendar")
                    ModernInfoRow(title: "Apps checked", value: "\(report.scannedAppCount)", systemImage: "square.stack.3d.up")
                    ForEach(LCHealthStatus.allCases, id: \.self) { status in
                        let count = report.issues.filter { $0.status == status }.count
                        if count > 0 {
                            ModernInfoRow(title: status.displayName, value: "\(count)", systemImage: image(for: status))
                        }
                    }
                    Button("Rescan") {
                        Task { await scan(filter: nil) }
                    }
                    .disabled(isScanning)
                }

                Section("Findings") {
                    ForEach(report.issues) { issue in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Image(systemName: image(for: issue.status))
                                    .foregroundStyle(color(for: issue.status))
                                Text(issue.title)
                                    .font(.footnote.weight(.semibold))
                            }
                            Text(issue.detail)
                                .font(.caption)
                            Text("Suggestion: \(issue.suggestion)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if let name = issue.appName {
                                Text("App: \(name)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if store.state.healthReports.count > 1 {
                Section("Previous reports") {
                    ForEach(Array(store.state.healthReports.dropFirst())) { old in
                        Button {
                            report = old
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(old.date.lcDisplayString)
                                    .font(.footnote)
                                Text("\(old.scannedAppCount) app(s), \(old.issues.count) finding(s)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Library Health")
        .onAppear {
            report = store.state.healthReports.first
            LCActivityLogger.log(.library, status: .info, message: "Library Health Scanner opened")
        }
    }

    private func scan(filter: String?) async {
        isScanning = true
        let apps = sharedModel.apps
        let hidden = sharedModel.hiddenApps
        let all = apps + hidden
        let snapshots = LCLibraryHealthScanner.snapshot(all).filter { snapshot in
            guard let filter else { return true }
            return snapshot.key == filter
        }
        let state = LCFeatureStore.shared.state
        let newReport = await LCLibraryHealthScanner.scan(snapshots: snapshots, state: state)
        await MainActor.run {
            isScanning = false
            report = newReport
            LCFeatureStore.shared.mutate { store in
                store.healthReports.insert(newReport, at: 0)
                if store.healthReports.count > 20 {
                    store.healthReports.removeLast(store.healthReports.count - 20)
                }
            }
            let findings = newReport.issues.filter { $0.status != .healthy }.count
            LCActivityLogger.log(.library, status: findings == 0 ? .success : .warning, message: "Library scan finished: \(newReport.scannedAppCount) app(s), \(findings) finding(s)")
        }
    }

    private func scanSelectedApp() {
        guard let filter = appFilter else {
            message = "Select a single app first, or use Scan library."
            return
        }
        Task { await scan(filter: filter) }
    }

    private func image(for status: LCHealthStatus) -> String {
        switch status {
        case .healthy: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .needsInspection: return "questionmark.circle.fill"
        case .unknown: return "questionmark.circle"
        }
    }

    private func color(for status: LCHealthStatus) -> Color {
        switch status {
        case .healthy: return .green
        case .warning: return .orange
        case .needsInspection: return .red
        case .unknown: return .secondary
        }
    }
}
