//
//  LCIPAHistoryView.swift
//  LiveContainerSwiftUI
//
//  Version history for IPAs processed by the existing import flow. Comparison
//  is read-only and never installs, replaces or signs anything.
//

import SwiftUI

struct LCIPAComparisonReport: Codable {
    let generatedAt: Date
    let lhs: LCIPAImportRecord
    let rhs: LCIPAImportRecord
    let notableChanges: [String]
}

struct LCIPAHistoryView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @State private var query = ""
    @State private var comparisonIDs: [UUID] = []
    @State private var showShare = false
    @State private var shareItems: [Any] = []
    @State private var message: String?
    @State private var initialFilterApplied = false

    private let initialBundleID: String?

    init(initialBundleID: String? = nil) {
        self.initialBundleID = initialBundleID
    }

    private var records: [LCIPAImportRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = store.state.ipaHistory
        let filtered = initialBundleID.map { bundleID in
            base.filter { $0.bundleID == bundleID }
        } ?? base
        guard !needle.isEmpty else { return filtered }
        return filtered.filter { record in
            [record.fileName, record.appName, record.bundleID, record.sha256]
                .joined(separator: " ")
                .localizedCaseInsensitiveContains(needle)
        }
    }

    private var lhs: LCIPAImportRecord? {
        guard comparisonIDs.count >= 1 else { return nil }
        return store.state.ipaHistory.first { $0.id == comparisonIDs[0] }
    }

    private var rhs: LCIPAImportRecord? {
        guard comparisonIDs.count >= 2 else { return nil }
        return store.state.ipaHistory.first { $0.id == comparisonIDs[1] }
    }

    var body: some View {
        List {
            Section {
                Text("Each record is created from a real IPA selection in the App Library. Hashes and sizes are measured from the selected file; app metadata is filled in after the original import flow finishes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let lhs, let rhs {
                Section("Comparison") {
                    LCComparisonRow(title: "App name", lhs: lhs.appName, rhs: rhs.appName)
                    LCComparisonRow(title: "Bundle ID", lhs: lhs.bundleID, rhs: rhs.bundleID)
                    LCComparisonRow(title: "Version", lhs: lhs.version, rhs: rhs.version)
                    LCComparisonRow(title: "Build", lhs: lhs.build, rhs: rhs.build)
                    LCComparisonRow(title: "Minimum OS", lhs: lhs.minimumOS, rhs: rhs.minimumOS)
                    LCComparisonRow(title: "Size", lhs: LCFileHelper.formattedSize(lhs.size), rhs: LCFileHelper.formattedSize(rhs.size))
                    LCComparisonRow(title: "Architectures", lhs: lhs.architectures.joined(separator: ", "), rhs: rhs.architectures.joined(separator: ", "))
                    LCComparisonRow(title: "Frameworks", lhs: lhs.frameworks.joined(separator: ", "), rhs: rhs.frameworks.joined(separator: ", "))
                    LCComparisonRow(title: "Dylibs", lhs: lhs.dylibs.joined(separator: ", "), rhs: rhs.dylibs.joined(separator: ", "))
                    LCComparisonRow(title: "Entitlement keys", lhs: lhs.entitlementKeys.joined(separator: ", "), rhs: rhs.entitlementKeys.joined(separator: ", "))

                    let changes = Self.notableChanges(lhs: lhs, rhs: rhs)
                    if changes.isEmpty {
                        Text("No notable differences detected in the recorded fields.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(changes, id: \.self) { change in
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "exclamationmark.circle")
                                    .foregroundStyle(.orange)
                                Text(change)
                                    .font(.caption)
                            }
                        }
                    }

                    Button {
                        exportComparison(lhs: lhs, rhs: rhs, changes: changes)
                    } label: {
                        Label("Export comparison report", systemImage: "square.and.arrow.up")
                    }
                }
            }

            Section {
                if records.isEmpty {
                    ModernEmptyState(systemImage: "clock.arrow.circlepath", title: "No IPA records", message: "Import an IPA from the App Library to create the first record.")
                } else {
                    ForEach(records) { record in
                        NavigationLink {
                            IPAImportRecordDetailView(record: record)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: statusImage(record.status))
                                    .foregroundStyle(statusColor(record.status))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.fileName)
                                        .font(.footnote.weight(.medium))
                                        .lineLimit(2)
                                    Text("\(record.appName) · \(record.version) · \(record.date.lcDisplayString)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                if let slot = comparisonIDs.firstIndex(of: record.id) {
                                    ModernBadge(text: slot == 0 ? "A" : "B", color: .blue)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                toggleComparison(record.id)
                            } label: {
                                Label("Compare", systemImage: "doc.on.doc")
                            }
                            .tint(.blue)
                        }
                    }
                }
            } header: {
                Text("Records")
            } footer: {
                Text("Swipe a record to add it to a two-way comparison. Comparison never changes an installed app.")
            }

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Version History")
        .searchable(text: $query, prompt: "Search records")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(comparisonIDs.isEmpty ? "Select records" : "Clear") {
                    comparisonIDs.removeAll()
                }
            }
        }
        .sheet(isPresented: $showShare) {
            LCShareSheet(items: shareItems)
        }
        .onAppear {
            if !initialFilterApplied {
                initialFilterApplied = true
                if initialBundleID == nil {
                    LCActivityLogger.log(.importIPA, status: .info, message: "Version History opened")
                }
            }
        }
    }

    private func toggleComparison(_ id: UUID) {
        if let index = comparisonIDs.firstIndex(of: id) {
            comparisonIDs.remove(at: index)
        } else if comparisonIDs.count < 2 {
            comparisonIDs.append(id)
        } else {
            comparisonIDs.removeFirst()
            comparisonIDs.append(id)
        }
    }

    private func statusImage(_ status: LCActivityStatus) -> String {
        switch status {
        case .success: return "checkmark.circle.fill"
        case .failure: return "xmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .info: return "clock.circle"
        }
    }

    private func statusColor(_ status: LCActivityStatus) -> Color {
        switch status {
        case .success: return .green
        case .failure: return .red
        case .warning: return .orange
        case .info: return .secondary
        }
    }

    private static func notableChanges(lhs: LCIPAImportRecord, rhs: LCIPAImportRecord) -> [String] {
        var changes: [String] = []
        if lhs.bundleID != rhs.bundleID { changes.append("Bundle ID changed: \(lhs.bundleID) → \(rhs.bundleID)") }
        if lhs.version != rhs.version { changes.append("Version changed: \(lhs.version) → \(rhs.version)") }
        if lhs.build != rhs.build { changes.append("Build changed: \(lhs.build) → \(rhs.build)") }
        if lhs.minimumOS != rhs.minimumOS { changes.append("Minimum OS changed: \(lhs.minimumOS) → \(rhs.minimumOS)") }
        let removedArchs = Set(lhs.architectures).subtracting(rhs.architectures)
        let addedArchs = Set(rhs.architectures).subtracting(lhs.architectures)
        if !removedArchs.isEmpty { changes.append("Architectures removed: \(removedArchs.sorted().joined(separator: ", "))") }
        if !addedArchs.isEmpty { changes.append("Architectures added: \(addedArchs.sorted().joined(separator: ", "))") }
        let removedFrameworks = Set(lhs.frameworks).subtracting(rhs.frameworks)
        let addedFrameworks = Set(rhs.frameworks).subtracting(lhs.frameworks)
        if !removedFrameworks.isEmpty { changes.append("Frameworks removed: \(removedFrameworks.sorted().joined(separator: ", "))") }
        if !addedFrameworks.isEmpty { changes.append("Frameworks added: \(addedFrameworks.sorted().joined(separator: ", "))") }
        let removedDylibs = Set(lhs.dylibs).subtracting(rhs.dylibs)
        let addedDylibs = Set(rhs.dylibs).subtracting(lhs.dylibs)
        if !removedDylibs.isEmpty { changes.append("Dylibs removed: \(removedDylibs.sorted().joined(separator: ", "))") }
        if !addedDylibs.isEmpty { changes.append("Dylibs added: \(addedDylibs.sorted().joined(separator: ", "))") }
        let entitlementChange = Set(lhs.entitlementKeys).symmetricDifference(rhs.entitlementKeys)
        if !entitlementChange.isEmpty { changes.append("Entitlement keys changed: \(entitlementChange.sorted().joined(separator: ", "))") }
        let delta = rhs.size - lhs.size
        if abs(delta) > max(lhs.size, 1) / 5 {
            changes.append("Size changed by \(LCFileHelper.formattedSize(abs(delta))) (\(delta >= 0 ? "larger" : "smaller"))")
        }
        return changes
    }

    private func exportComparison(lhs: LCIPAImportRecord, rhs: LCIPAImportRecord, changes: [String]) {
        do {
            let report = LCIPAComparisonReport(
                generatedAt: Date(),
                lhs: lhs,
                rhs: rhs,
                notableChanges: changes
            )
            let url = try LCJSONExporter.writeJSON(report, filename: "lc-ipa-comparison")
            shareItems = [url]
            showShare = true
            LCActivityLogger.log(.importIPA, status: .success, message: "Exported IPA comparison report")
        } catch {
            message = "Export failed: \(error.localizedDescription)"
        }
    }
}

struct IPAImportRecordDetailView: View {
    let record: LCIPAImportRecord

    var body: some View {
        List {
            Section("File") {
                ModernInfoRow(title: "Name", value: record.fileName, systemImage: "doc")
                ModernInfoRow(title: "Date", value: record.date.lcDisplayString, systemImage: "calendar")
                ModernInfoRow(title: "Size", value: LCFileHelper.formattedSize(record.size), systemImage: "internaldrive")
                ModernInfoRow(title: "SHA-256", value: record.sha256.isEmpty ? "Not computed" : record.sha256, systemImage: "number")
                ModernInfoRow(title: "Status", value: record.status.displayName, systemImage: "checkmark.circle")
            }
            Section("Info.plist") {
                ModernInfoRow(title: "App", value: record.appName, systemImage: "app.badge")
                ModernInfoRow(title: "Bundle ID", value: record.bundleID, systemImage: "tag")
                ModernInfoRow(title: "Version", value: record.version, systemImage: "number")
                ModernInfoRow(title: "Build", value: record.build, systemImage: "hammer")
                ModernInfoRow(title: "Minimum OS", value: record.minimumOS, systemImage: "applelogo")
            }
            Section("Binary & dependencies") {
                ModernInfoRow(title: "Architectures", value: record.architectures.isEmpty ? "Not read" : record.architectures.joined(separator: ", "), systemImage: "cpu")
                ModernInfoRow(title: "Frameworks", value: record.frameworks.isEmpty ? "None recorded" : record.frameworks.joined(separator: ", "), systemImage: "square.stack.3d.up")
                ModernInfoRow(title: "Dylibs", value: record.dylibs.isEmpty ? "None recorded" : record.dylibs.joined(separator: ", "), systemImage: "circlebadge")
                ModernInfoRow(title: "Entitlement keys", value: record.entitlementKeys.isEmpty ? "Not found" : record.entitlementKeys.joined(separator: ", "), systemImage: "key")
            }
            if let error = record.error {
                Section("Error") {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle(record.fileName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
