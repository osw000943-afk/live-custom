//
//  LCCompatibilityCheckerView.swift
//  LiveContainerSwiftUI
//
//  Pre-import, read-only compatibility report. It never patches a binary,
//  changes entitlements or claims that an app is guaranteed to run.
//

import SwiftUI
import UniformTypeIdentifiers

struct LCCompatibilityCheckerView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @State private var report: LCCompatibilityReport?
    @State private var showImporter = false
    @State private var isAnalyzing = false
    @State private var errorText: String?
    @State private var showShare = false
    @State private var shareItems: [Any] = []
    @State private var didInitialize = false

    private let initialBundleID: String?

    init(initialBundleID: String? = nil) {
        self.initialBundleID = initialBundleID
    }

    var body: some View {
        List {
            Section {
                Text("Static analysis provides indicators only. It cannot guarantee that an IPA will install or run on this device. Nothing here modifies the IPA, its signature or entitlements.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Label(report == nil ? "Choose IPA to check" : "Check another IPA", systemImage: "doc.text.magnifyingglass")
                }
                .disabled(isAnalyzing)

                if isAnalyzing {
                    ModernLoadingRow(label: "Reading IPA metadata…")
                }
            }

            if let errorText {
                Section("Error") {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if let report {
                Section("Summary") {
                    ModernInfoRow(title: "File", value: report.fileName, systemImage: "doc")
                    ModernInfoRow(title: "App", value: report.appName, systemImage: "app.badge")
                    ModernInfoRow(title: "Bundle ID", value: report.bundleID, systemImage: "tag")
                    ModernInfoRow(title: "Source", value: report.source, systemImage: "info.circle")
                    ModernInfoRow(title: "Indicators", value: "\(report.findings.filter { $0.verdict == .compatible }.count)", systemImage: "checkmark.circle")
                    ModernInfoRow(title: "Warnings", value: "\(report.findings.filter { $0.verdict == .warning }.count)", systemImage: "exclamationmark.triangle")
                    ModernInfoRow(title: "Potential issues", value: "\(report.findings.filter { $0.verdict == .potentialIssue }.count)", systemImage: "xmark.circle")
                }

                ForEach(LCCompatibilityCategory.allCases, id: \.self) { category in
                    let items = report.findings.filter { $0.category == category }
                    if !items.isEmpty {
                        Section(category.displayName) {
                            ForEach(items) { finding in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Image(systemName: image(for: finding.verdict))
                                            .foregroundStyle(color(for: finding.verdict))
                                        Text(finding.title)
                                            .font(.footnote.weight(.semibold))
                                        Spacer()
                                        ModernBadge(text: finding.verdict.displayName, color: color(for: finding.verdict))
                                    }
                                    Text(finding.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section {
                    Button {
                        export(report)
                    } label: {
                        Label("Export compatibility report", systemImage: "square.and.arrow.up")
                    }
                } footer: {
                    Text("The report is stored in the custom activity data and can be exported as JSON. Saved reports do not install or replace apps.")
                }
            }

            if !store.state.compatibilityReports.isEmpty {
                Section("Saved reports") {
                    ForEach(store.state.compatibilityReports) { saved in
                        Button {
                            report = saved
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(saved.fileName)
                                    .font(.footnote)
                                Text("\(saved.bundleID) · \(saved.date.lcDisplayString)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("Compatibility Checker")
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType.ipa, UTType.tipa]) { result in
            Task { await analyze(result) }
        }
        .sheet(isPresented: $showShare) {
            LCShareSheet(items: shareItems)
        }
        .onAppear {
            guard !didInitialize else { return }
            didInitialize = true
            if let bundleID = initialBundleID {
                if let record = store.state.ipaHistory.filter({ $0.bundleID == bundleID }).first {
                    report = LCCompatibilityChecker.report(from: record)
                } else {
                    errorText = "No recorded IPA metadata matches this app yet. Choose an IPA to check manually."
                }
            } else {
                LCActivityLogger.log(.compatibility, status: .info, message: "Compatibility Checker opened")
            }
        }
    }

    private func analyze(_ result: Result<URL, Error>) async {
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            await MainActor.run { isAnalyzing = true; errorText = nil }
            let analysis = try await LCIPAAnalyzer.analyze(fileURL: url)
            let newReport = LCCompatibilityChecker.report(for: analysis, source: "IPA file")
            await MainActor.run {
                report = newReport
                isAnalyzing = false
                LCFeatureStore.shared.mutate { state in
                    state.compatibilityReports.insert(newReport, at: 0)
                    if state.compatibilityReports.count > 50 {
                        state.compatibilityReports.removeLast(state.compatibilityReports.count - 50)
                    }
                }
                LCActivityLogger.log(
                    .compatibility,
                    appName: analysis.appName,
                    status: .success,
                    message: "Compatibility report created for \(analysis.fileName)",
                    detail: "Indicators are not a guarantee of successful launch."
                )
            }
        } catch {
            await MainActor.run {
                isAnalyzing = false
                errorText = error.localizedDescription
                LCActivityLogger.log(.compatibility, status: .failure, message: "Compatibility analysis failed", detail: error.localizedDescription)
            }
        }
    }

    private func export(_ report: LCCompatibilityReport) {
        do {
            let url = try LCJSONExporter.writeJSON(report, filename: "lc-compatibility")
            shareItems = [url]
            showShare = true
            LCActivityLogger.log(.compatibility, status: .success, message: "Exported compatibility report")
        } catch {
            errorText = "Export failed: \(error.localizedDescription)"
        }
    }

    private func image(for verdict: LCCompatibilityVerdict) -> String {
        switch verdict {
        case .compatible: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .potentialIssue: return "xmark.circle.fill"
        case .cannotDetermine: return "questionmark.circle.fill"
        }
    }

    private func color(for verdict: LCCompatibilityVerdict) -> Color {
        switch verdict {
        case .compatible: return .green
        case .warning: return .orange
        case .potentialIssue: return .red
        case .cannotDetermine: return .secondary
        }
    }
}
