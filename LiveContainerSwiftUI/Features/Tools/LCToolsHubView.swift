//
//  LCToolsHubView.swift
//  LiveContainerSwiftUI
//
//  Additive tools hub. Existing upstream Tweaks/Sources/JIT views are reused
//  as-is so their signing and networking behavior is unchanged.
//

import SwiftUI

struct LCToolsHubView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @State private var presentedTool: ToolDestination?

    private let tools: [Tool] = [
        Tool(title: "IPA Workshop", subtitle: "Inspect an IPA without modifying it", systemImage: "doc.text.magnifyingglass", destination: .ipaWorkshop),
        Tool(title: "Signing Diagnostics", subtitle: "Certificates, entitlements, signatures", systemImage: "signature", destination: .signing),
        Tool(title: "Runtime Monitor", subtitle: "Launch history and recorded errors", systemImage: "waveform.path.ecg", destination: .runtime),
        Tool(title: "Backup Center", subtitle: "Configuration and metadata backups", systemImage: "externaldrive.badge.timemachine", destination: .backup),
        Tool(title: "Safe Mode", subtitle: "Inspect failures and recovery guidance", systemImage: "lifepreserver", destination: .safeMode),
        Tool(title: "AI Assistant", subtitle: "Explain logs and diagnostic data", systemImage: "sparkles", destination: .assistant),
        Tool(title: "Appearance", subtitle: "Theme, accent color, layout", systemImage: "paintbrush", destination: .appearance),
        Tool(title: "Tweaks", subtitle: "Manage injected dylibs", systemImage: "wrench.and.screwdriver", destination: .tweaks),
        Tool(title: "Sources", subtitle: "AltStore/SideStore sources", systemImage: "books.vertical", destination: .sources),
        Tool(title: "JIT Diagnostics", subtitle: "Upstream JIT-less setup check", systemImage: "bolt.badge.clock", destination: .jitDiagnostics)
    ]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: ModernTheme.spacing) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Tools")
                            .font(.system(.title2, design: .rounded).weight(.bold))
                        Text("Inspect, diagnose and organize without changing your apps.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modernCard()

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        ForEach(tools) { tool in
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
                case .tweaks: LCTweaksView()
                case .sources: LCSourcesView()
                case .jitDiagnostics: LCJITLessDiagnoseView()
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

struct Tool: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let systemImage: String
    let destination: ToolDestination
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
        }
    }
}
