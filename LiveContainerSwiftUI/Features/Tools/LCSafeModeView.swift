//
//  LCSafeModeView.swift
//  LiveContainerSwiftUI
//
//  Diagnostic-only safe mode. It never deletes app data or changes signing state.
//

import SwiftUI
import UniformTypeIdentifiers

struct LCSafeModeView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @State private var lastError: String?
    @State private var signingInterrupted = false
    @State private var showReport = false

    private var report: String {
        var lines: [String] = ["LiveContainer Custom — Safe Mode report"]
        lines.append("App count: \(sharedModel.apps.count)")
        lines.append("Hidden apps: \(sharedModel.hiddenApps.count)")
        lines.append("Signing interrupted flag: \(signingInterrupted ? "yes" : "no")")
        lines.append("Last error: \(lastError ?? "none")")
        lines.append("")
        lines.append(contentsOf: [
            "Recovery guidance:",
            "1. Reinstall the host LiveContainer with the same certificate before changing anything else.",
            "2. Check Signing Diagnostics for certificate and signature status.",
            "3. If only one app fails, use its App Settings > Force Sign.",
            "4. If JIT is required, confirm your JIT enabler is installed and reachable.",
            "5. Do not delete app data unless you have a verified backup."
        ])
        return lines.joined(separator: "\n")
    }

    var body: some View {
        List {
            Section {
                Text("Safe Mode inspects failure indicators and shows recovery steps. It does not remove data, reset containers or modify signatures.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                ModernInfoRow(
                    title: "Last recorded error",
                    value: lastError ?? "None",
                    systemImage: "exclamationmark.triangle"
                )
                ModernInfoRow(
                    title: "Signing interruption",
                    value: signingInterrupted ? "Detected" : "Not detected",
                    systemImage: "signature"
                )
                ModernInfoRow(title: "Container deletion", value: "Disabled in Safe Mode", systemImage: "lock.shield")
            } header: {
                Text("State")
            }

            Section {
                NavigationLink {
                    LCSigningDiagnosticsView()
                } label: {
                    Label("Open Signing Diagnostics", systemImage: "signature")
                }
                NavigationLink {
                    LCRuntimeMonitorView()
                } label: {
                    Label("Open Runtime Monitor", systemImage: "waveform.path.ecg")
                }
                Button {
                    showReport = true
                } label: {
                    Label("View report", systemImage: "doc.text")
                }
                if #available(iOS 16.0, *) {
                    ShareLink(item: report) {
                        Label("Share report", systemImage: "square.and.arrow.up")
                    }
                }
            } header: {
                Text("Actions")
            }
        }
        .navigationTitle("Safe Mode")
        .sheet(isPresented: $showReport) {
            NavigationView {
                ScrollView {
                    Text(report)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { showReport = false }
                    }
                }
                .navigationTitle("Report")
                .navigationBarTitleDisplayMode(.inline)
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .onAppear {
            lastError = UserDefaults.standard.string(forKey: "error")
            signingInterrupted = UserDefaults.standard.bool(forKey: "SigningInProgress")
        }
    }
}
