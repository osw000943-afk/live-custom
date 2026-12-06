//
//  LCActivityCenterView.swift
//  LiveContainerSwiftUI
//
//  Timeline of real host-observable events. The view never invents activity:
//  empty sections stay empty until a producer logs an event.
//

import SwiftUI

struct LCActivityCenterView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @EnvironmentObject private var sharedModel: SharedModel
    @State private var query = ""
    @State private var kindFilter: LCActivityKind?
    @State private var severityFilter: LCActivitySeverity?
    @State private var selectedEvent: LCActivityEvent?
    @State private var showClearConfirm = false
    @State private var showFilters = false
    @State private var showShare = false
    @State private var shareItems: [Any] = []

    private var filteredEvents: [LCActivityEvent] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.state.events.filter { event in
            if let kindFilter, event.kind != kindFilter { return false }
            if let severityFilter, event.severity != severityFilter { return false }
            guard !needle.isEmpty else { return true }
            let haystack = [event.message, event.detail ?? "", event.appName ?? "", event.kind.displayName]
                .joined(separator: " ")
            return haystack.localizedCaseInsensitiveContains(needle)
        }
    }

    var body: some View {
        List {
            Section {
                ModernInfoRow(
                    title: "Host error",
                    value: UserDefaults.standard.string(forKey: "error").map { LCRedactor.clean($0) } ?? "None recorded",
                    systemImage: "exclamationmark.triangle"
                )
                ModernInfoRow(
                    title: "Signing in progress",
                    value: UserDefaults.standard.bool(forKey: "SigningInProgress") ? "Yes" : "No",
                    systemImage: "signature"
                )
                ModernInfoRow(title: "Recorded events", value: "\(store.state.events.count)", systemImage: "list.bullet")
                ModernInfoRow(title: "Recorded launches", value: "\(store.state.launches.count)", systemImage: "play.circle")
            } header: {
                Text("Live status")
            } footer: {
                Text("Host values are read directly from LiveContainer. No runtime JIT or memory metrics are exposed by the loader.")
            }

            Section {
                if filteredEvents.isEmpty {
                    ModernEmptyState(
                        systemImage: "list.bullet",
                        title: "No matching events",
                        message: "Events appear here after a real import, launch, backup or diagnostic action."
                    )
                } else {
                    ForEach(filteredEvents) { event in
                        Button {
                            selectedEvent = event
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: event.kind.systemImage)
                                    .foregroundStyle(severityColor(event.severity))
                                    .frame(width: 22)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(event.message)
                                        .font(.footnote)
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    HStack(spacing: 6) {
                                        Text(event.date.lcDisplayString)
                                        Text(event.appName ?? event.kind.displayName)
                                        Text(event.status.displayName)
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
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
            } header: {
                HStack {
                    Text("Timeline")
                    Spacer()
                    Text("\(filteredEvents.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button {
                    exportLog()
                } label: {
                    Label("Export events as JSON", systemImage: "square.and.arrow.up")
                }
                .disabled(store.state.events.isEmpty)

                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label("Clear all events", systemImage: "trash")
                }
                .disabled(store.state.events.isEmpty)
            } header: {
                Text("Manage")
            } footer: {
                Text("Export writes a temporary JSON file and opens the system share sheet. Secrets are redacted before storage.")
            }
        }
        .navigationTitle("Activity Center")
        .searchable(text: $query, prompt: "Search events")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showFilters = true
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
                .accessibilityLabel("Filter events")
            }
        }
        .sheet(item: $selectedEvent) { event in
            NavigationView {
                List {
                    Section {
                        ModernInfoRow(title: "Time", value: event.date.lcDisplayString)
                        ModernInfoRow(title: "Type", value: event.kind.displayName)
                        ModernInfoRow(title: "Status", value: event.status.displayName)
                        ModernInfoRow(title: "Severity", value: event.severity.displayName)
                        if let appName = event.appName {
                            ModernInfoRow(title: "App", value: appName)
                        }
                    }
                    Section("Message") {
                        Text(event.message)
                            .font(.footnote)
                            .textSelection(.enabled)
                    }
                    if let detail = event.detail {
                        Section("Details") {
                            Text(detail)
                                .font(.footnote)
                                .textSelection(.enabled)
                        }
                    }
                    if let key = event.appKey,
                       let app = (sharedModel.apps + sharedModel.hiddenApps).first(where: { LCLaunchCoordinator.appKey(for: $0) == key }) {
                        Section("Related app") {
                            NavigationLink {
                                LCAppDetailView(model: app)
                            } label: {
                                Label("Open App Details", systemImage: "app.badge")
                            }
                        }
                    }
                }
                .navigationTitle("Event details")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { selectedEvent = nil }
                    }
                }
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showFilters) {
            NavigationView {
                Form {
                    Section("Event type") {
                        Picker("Type", selection: $kindFilter) {
                            Text("All").tag(nil as LCActivityKind?)
                            ForEach(LCActivityKind.allCases, id: \.self) { kind in
                                Text(kind.displayName).tag(kind as LCActivityKind?)
                            }
                        }
                    }
                    Section("Severity") {
                        Picker("Severity", selection: $severityFilter) {
                            Text("All").tag(nil as LCActivitySeverity?)
                            ForEach(LCActivitySeverity.allCases, id: \.self) { severity in
                                Text(severity.displayName).tag(severity as LCActivitySeverity?)
                            }
                        }
                    }
                    Section {
                        Button("Reset filters") {
                            kindFilter = nil
                            severityFilter = nil
                        }
                    }
                }
                .navigationTitle("Filters")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { showFilters = false }
                    }
                }
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showShare) {
            LCShareSheet(items: shareItems)
        }
        .alert("Clear all events?", isPresented: $showClearConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive) {
                store.clearEvents()
                LCActivityLogger.log(.system, status: .success, message: "Activity log cleared by user")
            }
        } message: {
            Text("Launch history and other records are kept. Only the event timeline is removed.")
        }
        .onAppear {
            LCActivityLogger.log(.system, status: .info, message: "Activity Center opened")
        }
    }

    private func severityColor(_ severity: LCActivitySeverity) -> Color {
        switch severity {
        case .error: return .red
        case .warning: return .orange
        case .info: return .accentColor
        }
    }

    private func exportLog() {
        do {
            let url = try LCJSONExporter.writeJSON(store.state.events, filename: "lc-activity")
            shareItems = [url]
            showShare = true
            LCActivityLogger.log(.system, status: .success, message: "Exported \(store.state.events.count) activity events")
        } catch {
            LCActivityLogger.log(.system, status: .failure, message: "Activity export failed", detail: error.localizedDescription)
        }
    }
}
