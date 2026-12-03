//
//  LCSigningDiagnosticsView.swift
//  LiveContainerSwiftUI
//
//  Read-only diagnostics built on upstream public APIs. This does not replace
//  or reimplement the ZSign signing engine.
//

import SwiftUI

struct LCSigningDiagnosticsView: View {
    @State private var certStatus: String = "Not checked"
    @State private var expiration: String = "Not available"
    @State private var teamID: String = "Not set"
    @State private var hostEntitlements: String = "Not available"
    @State private var checking = false
    @State private var signatureResults: [(name: String, valid: Bool)] = []

    var body: some View {
        List {
            Section {
                ModernInfoRow(title: "Team ID", value: teamID, systemImage: "person.badge.key")
                ModernInfoRow(title: "Certificate status", value: certStatus, systemImage: "checkmark.seal")
                ModernInfoRow(title: "Certificate expires", value: expiration, systemImage: "calendar.badge.clock")
                ModernInfoRow(title: "Host provisioning profile", value: hostProfileStatus, systemImage: "doc.text")
                Button {
                    Task { await refresh() }
                } label: {
                    Label("Run read-only checks", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(checking)
            } header: {
                Text("Certificate")
            } footer: {
                Text("Status codes come from the upstream certificate checker. This screen never changes the signing certificate.")
            }

            Section {
                if hostEntitlements == "Not available" {
                    ModernUnavailableRow(title: "Host entitlements")
                } else {
                    Text(hostEntitlements)
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                }
            } header: {
                Text("Entitlements")
            }

            Section {
                if signatureResults.isEmpty {
                    Text("No installed app executable was checked yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(signatureResults, id: \.name) { result in
                        HStack {
                            Image(systemName: result.valid ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                .foregroundStyle(result.valid ? .green : .red)
                            Text(result.name)
                                .font(.footnote)
                            Spacer()
                            Text(result.valid ? "Valid" : "Invalid")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Installed app signatures")
            }
        }
        .navigationTitle("Signing Diagnostics")
        .task { await refresh() }
    }

    private var hostProfileStatus: String {
        Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") != nil ? "Present" : "Not found"
    }

    @MainActor
    private func refresh() async {
        checking = true
        defer { checking = false }

        teamID = UserDefaults.standard.string(forKey: "LCCertificateTeamId") ?? "Not set"

        if let path = Bundle.main.executablePath, let xml = getExecutableEntitlementXML(path) {
            hostEntitlements = xml
        } else {
            hostEntitlements = "Not available"
        }

        await checkCertificate()
        checkInstalledSignatures()
    }

    @MainActor
    private func checkCertificate() async {
        guard LCUtils.certificateData() != nil, LCSharedUtils.certificatePassword() != nil else {
            certStatus = "No certificate configured"
            expiration = "Not available"
            return
        }

        let result: (status: Int32, expiration: Date?, ou: String?, error: String?) = await withCheckedContinuation { continuation in
            LCUtils.validateCertificate { status, date, ou, error in
                continuation.resume(returning: (status, date, ou, error))
            }
        }

        if let error = result.error, !error.isEmpty {
            certStatus = error
        } else {
            switch result.status {
            case 0: certStatus = "Good (OCSP)"
            case 1: certStatus = "Revoked (OCSP)"
            default: certStatus = "Unknown / check failed (\(result.status))"
            }
        }

        if let resultOU = result.ou {
            teamID = resultOU
        }
        if let date = result.expiration {
            expiration = date.formatted(date: .abbreviated, time: .omitted)
        } else {
            expiration = "Not available"
        }
    }

    @MainActor
    private func checkInstalledSignatures() {
        var results: [(String, Bool)] = []
        for app in DataManager.shared.model.apps {
            guard let bundlePath = app.appInfo.bundlePath(),
                  let executable = app.appInfo.info()["CFBundleExecutable"] as? String else { continue }
            let path = (bundlePath as NSString).appendingPathComponent(executable)
            guard let cPath = (path as NSString).utf8String else { continue }
            results.append((app.displayName, checkCodeSignature(cPath)))
        }
        signatureResults = results
    }
}
