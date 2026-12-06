//
//  LCToolsHubView.swift
//  LiveContainerSwiftUI
//
//  Additive tools hub. Existing upstream Tweaks/Sources/JIT views are reused
//  as-is so their signing and networking behavior is unchanged. Only tools that
//  are implemented in this build are listed.
//

import SwiftUI

struct LCToolsHubView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @ObservedObject private var featureStore = LCFeatureStore.shared
    @State private var presentedTool: ToolDestination?

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: ModernTheme.spacing) {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Tools")
                                .font(.system(.title2, design: .rounded).weight(.bold))
                            Text("Inspect, diagnose and organize without changing your apps.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 10) {
                            ModernStatTile(title: "Apps", value: "\(sharedModel.apps.count)", systemImage: "square.stack.3d.up")
                            ModernStatTile(title: "Launches", value: "\(featureStore.state.launches.count)", systemImage: "play.circle")
                            ModernStatTile(title: "Events", value: "\(featureStore.state.events.count)", systemImage: "list.bullet")
                        }
                        Button {
                            presentedTool = .dashboard
                        } label: {
                            Label("Open dashboard", systemImage: "chart.bar")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modernCard()

                    ForEach(LCToolGroup.allCases) { group in
                        let groupTools = group.tools
                        if !groupTools.isEmpty {
                            VStack(spacing: 10) {
                                ModernSectionHeader(title: group.rawValue, systemImage: group.systemImage)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                                    ForEach(groupTools) { tool in
                                        Button {
                                            presentedTool = tool.destination
                                        } label: {
                                            VStack(alignment: .leading, spacing: 10) {
                                                Image(systemName: tool.systemImage)
                                                    .font(.title2)
                                                    .foregroundStyle(.tint)
                                                Text(tool.title)
                                                    .font(.subheadline.weight(.semibold))
                                                    .minimumScaleFactor(0.8)
                                                Text(tool.subtitle)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2)
                                                    .multilineTextAlignment(.leading)
                                                Spacer(minLength: 0)
                                            }
                                            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                                            .padding(12)
                                            .background(Color(uiColor: .secondarySystemBackground))
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(tool.title)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Tools")
            .sheet(item: $presentedTool) { destination in
                toolSheet(for: destination)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear { syncDeepLinkTab() }
        .onChange(of: sharedModel.selectedTab) { _ in
            syncDeepLinkTab()
        }
    }

    @ViewBuilder
    private func toolSheet(for destination: ToolDestination) -> some View {
        switch destination {
        case .tweaks:
            LCTweaksView(onDone: { presentedTool = nil })
        case .sources:
            LCSourcesView(onDone: { presentedTool = nil })
        default:
            NavigationView {
                Group {
                    switch destination {
                    case .ipaWorkshop: LCIPAWorkshopView()
                    case .signing: LCSigningDiagnosticsView()
                    case .runtime: LCRuntimeMonitorView()
                    case .backup: LCBackupCenterView()
                    case .safeMode: LCSafeModeView()
                    case .assistant: LCAIAssistantView()
                    case .appearance: LCAppearanceSettingsView()
                    case .activityCenter: LCActivityCenterView()
                    case .quickActions: LCQuickActionsView(onDismiss: { presentedTool = nil })
                    case .launchCenter: LCSmartLaunchView()
                    case .profiles: LCProfileManagerView()
                    case .ipaHistory: LCIPAHistoryView()
                    case .compatibility: LCCompatibilityCheckerView()
                    case .batchImport: LCBatchImportView()
                    case .health: LCLibraryHealthView()
                    case .snapshot: LCSnapshotView()
                    case .storage: LCStorageManagerView()
                    case .dashboard: LCDashboardView { destination in presentedTool = destination }
                    case .jitDiagnostics: LCJITLessDiagnoseView()
                    case .tweaks, .sources: EmptyView()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { presentedTool = nil }
                    }
                }
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
    }

    private func syncDeepLinkTab() {
        switch sharedModel.selectedTab {
        case .tweaks:
            presentedTool = .tweaks
        case .sources:
            presentedTool = .sources
        default:
            break
        }
    }
}

enum LCToolGroup: String, CaseIterable, Identifiable {
    case ipa = "IPA & Compatibility"
    case signing = "Signing & Entitlements"
    case launch = "Launch & Runtime"
    case backup = "Backup & Storage"
    case diagnostics = "Diagnostics & Maintenance"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .ipa: return "doc.text.magnifyingglass"
        case .signing: return "signature"
        case .launch: return "bolt.horizontal"
        case .backup: return "externaldrive"
        case .diagnostics: return "stethoscope"
        }
    }

    var tools: [Tool] {
        switch self {
        case .ipa:
            return [
                Tool(title: "IPA Workshop", subtitle: "Inspect an IPA without modifying it", systemImage: "doc.text.magnifyingglass", destination: .ipaWorkshop),
                Tool(title: "Version History", subtitle: "Imported IPAs and comparison reports", systemImage: "clock.arrow.circlepath", destination: .ipaHistory),
                Tool(title: "Compatibility Checker", subtitle: "Static pre-import indicators", systemImage: "checkmark.shield", destination: .compatibility),
                Tool(title: "Batch Import", subtitle: "Sequential import with duplicate detection", systemImage: "square.stack.3d.down.right", destination: .batchImport)
            ]
        case .signing:
            return [
                Tool(title: "Signing Diagnostics", subtitle: "Certificates, entitlements, signatures", systemImage: "signature", destination: .signing)
            ]
        case .launch:
            return [
                Tool(title: "Launch Center", subtitle: "Favorites, recent apps and statistics", systemImage: "bolt.circle", destination: .launchCenter),
                Tool(title: "App Profiles", subtitle: "Per-app notes and display preferences", systemImage: "person.crop.square", destination: .profiles),
                Tool(title: "Runtime Monitor", subtitle: "Recorded launches and host errors", systemImage: "waveform.path.ecg", destination: .runtime),
                Tool(title: "Quick Actions", subtitle: "Pin and reorder your favorite actions", systemImage: "bolt.circle", destination: .quickActions)
            ]
        case .backup:
            return [
                Tool(title: "App Snapshot", subtitle: "Versioned container data snapshots", systemImage: "camera.on.rectangle", destination: .snapshot),
                Tool(title: "Storage Manager", subtitle: "Category breakdown and large files", systemImage: "internaldrive", destination: .storage),
                Tool(title: "Backup Center", subtitle: "Configuration and metadata backups", systemImage: "externaldrive.badge.timemachine", destination: .backup)
            ]
        case .diagnostics:
            return [
                Tool(title: "Dashboard", subtitle: "Real counts and on-demand storage", systemImage: "chart.bar", destination: .dashboard),
                Tool(title: "Activity Center", subtitle: "Timeline, filters and export", systemImage: "list.bullet", destination: .activityCenter),
                Tool(title: "Library Health", subtitle: "Read-only library scan and report", systemImage: "stethoscope", destination: .health),
                Tool(title: "Safe Mode", subtitle: "Inspect failures and recovery guidance", systemImage: "lifepreserver", destination: .safeMode),
                Tool(title: "AI Assistant", subtitle: "Explain logs and diagnostic data", systemImage: "sparkles", destination: .assistant),
                Tool(title: "Appearance", subtitle: "Theme, accent color, layout", systemImage: "paintbrush", destination: .appearance),
                Tool(title: "Tweaks", subtitle: "Manage injected dylibs", systemImage: "wrench.and.screwdriver", destination: .tweaks),
                Tool(title: "Sources", subtitle: "AltStore/SideStore sources", systemImage: "books.vertical", destination: .sources),
                Tool(title: "JIT Diagnostics", subtitle: "Upstream JIT-less setup check", systemImage: "bolt.badge.clock", destination: .jitDiagnostics)
            ]
        }
    }
}

struct Tool: Identifiable {
    let title: String
    let subtitle: String
    let systemImage: String
    let destination: ToolDestination

    var id: String { destination.id }
}

enum ToolDestination: Identifiable {
    case ipaWorkshop
    case signing
    case runtime
    case backup
    case safeMode
    case assistant
    case appearance
    case tweaks
    case sources
    case jitDiagnostics
    case activityCenter
    case quickActions
    case launchCenter
    case profiles
    case ipaHistory
    case compatibility
    case batchImport
    case health
    case snapshot
    case storage
    case dashboard

    var id: String {
        switch self {
        case .ipaWorkshop: return "ipa"
        case .signing: return "signing"
        case .runtime: return "runtime"
        case .backup: return "backup"
        case .safeMode: return "safe"
        case .assistant: return "assistant"
        case .appearance: return "appearance"
        case .tweaks: return "tweaks"
        case .sources: return "sources"
        case .jitDiagnostics: return "jit"
        case .activityCenter: return "activity"
        case .quickActions: return "quick"
        case .launchCenter: return "launch"
        case .profiles: return "profiles"
        case .ipaHistory: return "ipaHistory"
        case .compatibility: return "compatibility"
        case .batchImport: return "batchImport"
        case .health: return "health"
        case .snapshot: return "snapshot"
        case .storage: return "storage"
        case .dashboard: return "dashboard"
        }
    }
}
