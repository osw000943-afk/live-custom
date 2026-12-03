//
//  LCAIAssistantView.swift
//  LiveContainerSwiftUI
//
//  Advisory-only UI. It cannot execute repairs, change signatures or delete data.
//

import SwiftUI

struct LCAIAssistantView: View {
    @State private var kind: LCAIKind = .crashLog
    @State private var input = ""
    @State private var result: LCAIResult?
    @State private var analyzing = false
    @State private var errorMessage: String?

    private let provider = LCLocalHeuristicProvider()

    var body: some View {
        List {
            Section {
                Text("Paste an error or crash log. Analysis runs on-device and is advisory only; nothing is changed automatically.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Input type", selection: $kind) {
                    ForEach(LCAIKind.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                TextEditor(text: $input)
                    .frame(minHeight: 130)
                    .font(.caption.monospaced())
                    .accessibilityLabel("Diagnostic text")

                Button {
                    Task { await run() }
                } label: {
                    Label("Analyze", systemImage: "sparkles")
                }
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || analyzing)
            } header: {
                Text("Input")
            }

            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            if let result {
                Section {
                    ModernInfoRow(title: "Provider", value: result.provider)
                    Text(result.summary)
                        .font(.footnote)
                    ForEach(result.findings, id: \.self) { finding in
                        Text(finding)
                            .font(.caption)
                    }
                } header: {
                    Text("Result")
                }

                Section {
                    ForEach(result.suggestions, id: \.self) { suggestion in
                        HStack(alignment: .top) {
                            Image(systemName: "lightbulb")
                                .foregroundStyle(.yellow)
                            Text(suggestion)
                                .font(.caption)
                        }
                    }
                } header: {
                    Text("Suggestions")
                }

                Section {
                    Button {
                        UIPasteboard.general.string = result.report
                    } label: {
                        Label("Copy report", systemImage: "doc.on.doc")
                    }
                    if #available(iOS 16.0, *) {
                        ShareLink(item: result.report) {
                            Label("Share report", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }

            Section {
                ModernInfoRow(title: "Active provider", value: provider.displayName)
                ModernInfoRow(title: "Network access", value: "Not used")
                Text("Remote AI providers can be added later by implementing LCAIProvider. No API key is stored in the app or its source.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Providers")
            }
        }
        .navigationTitle("AI Assistant")
        .overlay {
            if analyzing {
                ProgressView()
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func run() async {
        analyzing = true
        errorMessage = nil
        defer { analyzing = false }
        do {
            let request = LCAIRequest(
                kind: kind,
                text: input,
                context: [
                    "App": DataManager.shared.model.apps.map(\.displayName).prefix(3).joined(separator: ", "),
                    "Version": LCUtils.getVersionInfo() ?? "unknown"
                ]
            )
            let output = try await provider.analyze(request)
            await MainActor.run { result = output }
        } catch {
            await MainActor.run { errorMessage = error.localizedDescription }
        }
    }
}
