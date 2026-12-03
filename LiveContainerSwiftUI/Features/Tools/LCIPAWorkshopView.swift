//
//  LCIPAWorkshopView.swift
//  LiveContainerSwiftUI
//
//  Read-only IPA inspection. No binary or signature is modified.
//

import SwiftUI
import UniformTypeIdentifiers

struct LCIPAWorkshopView: View {
    @State private var primary: LCIPAAnalysis?
    @State private var secondary: LCIPAAnalysis?
    @State private var errorText: String?
    @State private var importingPrimary = false
    @State private var importingSecondary = false

    var body: some View {
        List {
            Section {
                Text("Inspect IPA metadata, architectures, frameworks and entitlements. Files are extracted to a temporary folder and never modified.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button {
                    importingPrimary = true
                } label: {
                    Label(primary?.fileName ?? "Choose primary IPA", systemImage: "doc.badge.plus")
                }
                Button {
                    importingSecondary = true
                } label: {
                    Label(secondary?.fileName ?? "Choose IPA to compare", systemImage: "doc.on.doc")
                }
            } header: {
                Text("Files")
            }

            if let errorText {
                Section {
                    Text(errorText)
                        .foregroundStyle(.red)
                        .font(.footnote)
                } header: {
                    Text("Error")
                }
            }

            if let primary {
                analysisSection(title: "Primary IPA", analysis: primary)
            }

            if let secondary {
                analysisSection(title: "Comparison IPA", analysis: secondary)
            }

            if let primary, let secondary {
                Section {
                    LCComparisonRow(title: "Bundle ID", lhs: primary.bundleID, rhs: secondary.bundleID)
                    LCComparisonRow(title: "Version", lhs: primary.version, rhs: secondary.version)
                    LCComparisonRow(title: "Build", lhs: primary.build, rhs: secondary.build)
                    LCComparisonRow(title: "Minimum OS", lhs: primary.minimumOS, rhs: secondary.minimumOS)
                    LCComparisonRow(title: "Architectures", lhs: primary.architectures.joined(separator: ", "), rhs: secondary.architectures.joined(separator: ", "))
                    LCComparisonRow(title: "Frameworks", lhs: "\(primary.frameworks.count)", rhs: "\(secondary.frameworks.count)")
                    LCComparisonRow(title: "Dylibs", lhs: "\(primary.dylibs.count)", rhs: "\(secondary.dylibs.count)")
                } header: {
                    Text("Comparison")
                }
            }
        }
        .navigationTitle("IPA Workshop")
        .fileImporter(isPresented: $importingPrimary, allowedContentTypes: [UTType.ipa, UTType.tipa]) { result in
            Task { await load(result, isPrimary: true) }
        }
        .fileImporter(isPresented: $importingSecondary, allowedContentTypes: [UTType.ipa, UTType.tipa]) { result in
            Task { await load(result, isPrimary: false) }
        }
    }

    @ViewBuilder
    private func analysisSection(title: String, analysis: LCIPAAnalysis) -> some View {
        Section {
            ModernInfoRow(title: "App", value: analysis.appName)
            ModernInfoRow(title: "Bundle ID", value: analysis.bundleID)
            ModernInfoRow(title: "Version", value: analysis.version)
            ModernInfoRow(title: "Build", value: analysis.build)
            ModernInfoRow(title: "Minimum OS", value: analysis.minimumOS)
            ModernInfoRow(title: "Size", value: ByteCountFormatter.string(fromByteCount: analysis.size, countStyle: .file))
            ModernInfoRow(title: "Architectures", value: analysis.architectures.joined(separator: ", "))
            ModernInfoRow(title: "Frameworks", value: analysis.frameworks.isEmpty ? "None" : analysis.frameworks.joined(separator: ", "))
            ModernInfoRow(title: "Dylibs", value: analysis.dylibs.isEmpty ? "None" : analysis.dylibs.joined(separator: ", "))
            ModernInfoRow(title: "Entitlement keys", value: analysis.entitlementKeys.isEmpty ? "Not found" : analysis.entitlementKeys.joined(separator: ", "))
            ModernInfoRow(title: "Provisioning profile", value: analysis.hasProvisioningProfile ? "Present" : "Not found")
            ForEach(analysis.warnings, id: \.self) { warning in
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text(title)
        }
    }

    private func load(_ result: Result<URL, Error>, isPrimary: Bool) async {
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            let analysis = try await LCIPAAnalyzer.analyze(fileURL: url)
            await MainActor.run {
                errorText = nil
                if isPrimary { primary = analysis } else { secondary = analysis }
            }
        } catch {
            await MainActor.run { errorText = error.localizedDescription }
        }
    }
}

struct LCComparisonRow: View {
    let title: String
    let lhs: String
    let rhs: String

    private var differs: Bool { lhs != rhs }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if differs {
                    ModernBadge(text: "Different", systemImage: "equal.circle", color: .orange)
                }
            }
            HStack(alignment: .top) {
                Text(lhs.isEmpty ? "—" : lhs)
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(rhs.isEmpty ? "—" : rhs)
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 2)
    }
}
