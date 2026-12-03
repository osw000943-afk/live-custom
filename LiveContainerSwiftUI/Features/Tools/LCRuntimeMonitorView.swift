//
//  LCRuntimeMonitorView.swift
//  LiveContainerSwiftUI
//
//  Reports only data that upstream actually records. Unavailable metrics are
//  shown as unavailable instead of fabricated.
//

import SwiftUI

struct LCRuntimeMonitorView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @State private var lastError: String?
    @State private var signingInterrupted = false

    private var launchHistory: [LCAppModel] {
        sharedModel.apps.compactMap { app in
            app.appInfo.lastLaunched.map { _ in app }
        }
    }

    private var neverLaunched: Int {
        sharedModel.apps.filter { $0.appInfo.lastLaunched == nil }.count
    }

    var body: some View {
        List {
            Section {
                ModernInfoRow(title: "Installed apps", value: "\(sharedModel.apps.count)", systemImage: "app.badge")
                ModernInfoRow(title: "Apps with launch record", value: "\(launchHistory.count)", systemImage: "clock")
                ModernInfoRow(title: "Never launched", value: "\(neverLaunched)", systemImage: "hourglass")
                ModernInfoRow(
                    title: "Signing interrupted",
                    value: signingInterrupted ? "Yes — possible crash during signing" : "No record",
                    systemImage: "exclamationmark.triangle"
                )
            } header: {
                Text("Overview")
            }

            Section {
                if let lastError, !lastError.isEmpty {
                    Text(lastError)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                } else {
                    Text("No launch error has been recorded.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Last recorded error")
            } footer: {
                Text("Upstream stores a single last-error string and a signing-in-progress flag. There is no persistent launch log.")
            }

            Section {
                ForEach(launchHistory.sorted { ($0.appInfo.lastLaunched ?? .distantPast) > ($1.appInfo.lastLaunched ?? .distantPast) }, id: \.self) { app in
                    HStack {
                        Image(uiImage: app.appInfo.iconIsDarkIcon(false))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 28, height: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.displayName)
                                .font(.footnote.weight(.semibold))
                            if let date = app.appInfo.lastLaunched {
                                Text(date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Recent launches")
            }

            Section {
                ModernUnavailableRow(title: "Realtime JIT state")
                ModernUnavailableRow(title: "CPU usage")
                ModernUnavailableRow(title: "Memory usage")
                ModernUnavailableRow(title: "Crash log history")
                ModernUnavailableRow(title: "Launch duration")
            } header: {
                Text("Not provided by iOS / upstream")
            } footer: {
                Text("JIT state is evaluated inside the loader process and is not exposed to UI code. iOS does not provide per-guest CPU/RAM metrics for this launch model.")
            }
        }
        .navigationTitle("Runtime Monitor")
        .onAppear {
            lastError = UserDefaults.standard.string(forKey: "error")
            signingInterrupted = UserDefaults.standard.bool(forKey: "SigningInProgress")
        }
    }
}
