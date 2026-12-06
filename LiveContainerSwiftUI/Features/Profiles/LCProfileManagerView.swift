//
//  LCProfileManagerView.swift
//  LiveContainerSwiftUI
//
//  Per-app metadata profiles. Profiles never touch signing, certificates,
//  provisioning, entitlements, bundle IDs, containers or the loader.
//

import SwiftUI
import UniformTypeIdentifiers

struct LCProfileManagerView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @EnvironmentObject private var sharedModel: SharedModel

    init(initialAppKey: String? = nil) {
        _selectedAppKey = State(initialValue: initialAppKey)
    }

    @State private var selectedAppKey: String?
    @State private var showCreate = false
    @State private var newProfileName = ""
    @State private var renamingProfile: LCAppProfile?
    @State private var renameText = ""
    @State private var editingNoteProfile: LCAppProfile?
    @State private var noteText = ""
    @State private var profilesToDelete: [LCAppProfile] = []
    @State private var showImporter = false
    @State private var pendingProfiles: [String: [LCAppProfile]]?
    @State private var showRestoreConfirm = false
    @State private var showShare = false
    @State private var shareItems: [Any] = []
    @State private var message: String?

    private var allApps: [LCAppModel] {
        sharedModel.apps + sharedModel.hiddenApps
    }

    private var profiles: [LCAppProfile] {
        guard let key = selectedAppKey else { return [] }
        return store.state.profiles[key] ?? []
    }

    private var selectedApp: LCAppModel? {
        guard let key = selectedAppKey else { return nil }
        return allApps.first { LCLaunchCoordinator.appKey(for: $0) == key }
    }

    var body: some View {
        List {
            Section {
                Text("Profiles store notes, favorites and display preferences only. They do not change signing, certificates, provisioning, entitlements, bundle IDs or container identity. Multiple profiles per app are supported.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            appSection
            if selectedAppKey != nil {
                profilesSection
            }
            transferSection

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("App Profiles")
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let decoded = try JSONDecoder().decode([String: [LCAppProfile]].self, from: data)
                guard !decoded.isEmpty else { throw LCProfileError.empty }
                pendingProfiles = decoded
                showRestoreConfirm = true
            } catch {
                message = "Could not read profiles: \(error.localizedDescription)"
                LCActivityLogger.log(.profile, status: .failure, message: "Profile restore file was rejected", detail: error.localizedDescription)
            }
        }
        .alert("New profile", isPresented: $showCreate) {
            TextField("Name", text: $newProfileName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { createProfile() }
        }
        .alert("Rename profile", isPresented: Binding(
            get: { renamingProfile != nil },
            set: { if !$0 { renamingProfile = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renamingProfile = nil }
            Button("Save") { renameProfile() }
        }
        .alert("Delete profile?", isPresented: Binding(
            get: { !profilesToDelete.isEmpty },
            set: { if !$0 { profilesToDelete = [] } }
        )) {
            Button("Cancel", role: .cancel) { profilesToDelete = [] }
            Button("Delete", role: .destructive) { deleteProfiles() }
        } message: {
            Text("Only the selected metadata profile(s) are removed. The app, its data and its signing state are untouched.")
        }
        .alert("Restore profiles?", isPresented: $showRestoreConfirm) {
            Button("Cancel", role: .cancel) { pendingProfiles = nil }
            Button("Restore", role: .destructive) { applyRestore() }
        } message: {
            Text("This replaces the stored profile set with the imported one. App data is not affected.")
        }
        .sheet(item: $editingNoteProfile) { profile in
            NavigationView {
                Form {
                    Section("Note") {
                        TextEditor(text: $noteText)
                            .frame(minHeight: 160)
                    }
                }
                .navigationTitle("Edit note")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { editingNoteProfile = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Save") { saveNote(for: profile) }
                    }
                }
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showShare) {
            LCShareSheet(items: shareItems)
        }
        .onAppear {
            LCActivityLogger.log(.profile, status: .info, message: "App Profiles opened")
        }
    }

    private var appSection: some View {
        Section {
            Picker("Installed app", selection: $selectedAppKey) {
                Text("Select an app").tag(nil as String?)
                ForEach(allApps, id: \.self) { app in
                    Text(app.displayName).tag(LCLaunchCoordinator.appKey(for: app) as String?)
                }
            }
            if let app = selectedApp {
                ModernInfoRow(title: "Bundle ID", value: app.bundleIdentifier, systemImage: "tag")
            }
        } header: {
            Text("App")
        }
    }

    private var profilesSection: some View {
        Section {
            if profiles.isEmpty {
                ModernEmptyState(systemImage: "person.crop.square", title: "No profiles", message: "Create one to keep notes and display preferences for this app.")
            } else {
                ForEach(profiles) { profile in
                    ProfileRow(
                        profile: profile,
                        onRename: { renameText = profile.name; renamingProfile = profile },
                        onEditNote: { noteText = profile.note; editingNoteProfile = profile },
                        onDelete: { profilesToDelete = [profile] }
                    )
                }
                .onDelete { offsets in
                    profilesToDelete = offsets.map { profiles[$0] }
                }
            }
            Button {
                newProfileName = "Profile \(profiles.count + 1)"
                showCreate = true
            } label: {
                Label("Create profile", systemImage: "plus")
            }
        } header: {
            Text("Profiles")
        }
    }

    private var transferSection: some View {
        Section {
            Button {
                exportProfiles()
            } label: {
                Label("Export all profiles", systemImage: "square.and.arrow.up")
            }
            .disabled(store.state.profiles.isEmpty)
            Button {
                showImporter = true
            } label: {
                Label("Restore profiles from file", systemImage: "arrow.clockwise.document")
            }
        } header: {
            Text("Transfer")
        } footer: {
            Text("Restore requires a JSON export from this screen and explicit confirmation. Existing profiles are replaced only after that confirmation.")
        }
    }

    private func createProfile() {
        guard let key = selectedAppKey else { return }
        let name = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let now = Date()
        let profile = LCAppProfile(
            id: UUID(),
            name: name,
            note: "",
            isFavorite: false,
            preferredGrid: nil,
            launchInMultitask: nil,
            createdAt: now,
            updatedAt: now
        )
        LCFeatureStore.shared.mutate { state in
            var all = state.profiles
            var items = all[key] ?? []
            items.append(profile)
            all[key] = items
            state.profiles = all
        }
        LCActivityLogger.log(.profile, appKey: key, status: .success, message: "Created profile \(name)")
        message = "Profile created."
    }

    private func renameProfile() {
        guard let key = selectedAppKey, let target = renamingProfile else { return }
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        update(profileID: target.id, key: key) { $0.name = name; $0.updatedAt = Date() }
        renamingProfile = nil
        LCActivityLogger.log(.profile, appKey: key, status: .success, message: "Renamed a profile")
    }

    private func saveNote(for profile: LCAppProfile) {
        guard let key = selectedAppKey else { return }
        update(profileID: profile.id, key: key) { $0.note = noteText; $0.updatedAt = Date() }
        editingNoteProfile = nil
        LCActivityLogger.log(.profile, appKey: key, status: .success, message: "Updated a profile note")
    }

    private func deleteProfiles() {
        guard let key = selectedAppKey, !profilesToDelete.isEmpty else { return }
        let ids = Set(profilesToDelete.map(\.id))
        LCFeatureStore.shared.mutate { state in
            var all = state.profiles
            var items = all[key] ?? []
            items.removeAll { ids.contains($0.id) }
            if items.isEmpty { all.removeValue(forKey: key) } else { all[key] = items }
            state.profiles = all
        }
        LCActivityLogger.log(.profile, appKey: key, status: .success, message: "Deleted \(ids.count) profile(s)")
        profilesToDelete = []
    }

    private func update(profileID: UUID, key: String, change: @escaping (inout LCAppProfile) -> Void) {
        LCFeatureStore.shared.mutate { state in
            var all = state.profiles
            var items = all[key] ?? []
            if let index = items.firstIndex(where: { $0.id == profileID }) {
                change(&items[index])
                all[key] = items
                state.profiles = all
            }
        }
    }

    private func exportProfiles() {
        do {
            let url = try LCJSONExporter.writeJSON(store.state.profiles, filename: "lc-profiles")
            shareItems = [url]
            showShare = true
            LCActivityLogger.log(.profile, status: .success, message: "Exported all profiles")
        } catch {
            message = "Export failed: \(error.localizedDescription)"
            LCActivityLogger.log(.profile, status: .failure, message: "Profile export failed", detail: error.localizedDescription)
        }
    }

    private func applyRestore() {
        guard let incoming = pendingProfiles else { return }
        LCFeatureStore.shared.mutate { state in
            state.profiles = incoming
        }
        let count = incoming.values.reduce(0) { $0 + $1.count }
        message = "Restored \(count) profile(s) across \(incoming.count) app(s)."
        pendingProfiles = nil
        LCActivityLogger.log(.profile, status: .success, message: "Restored \(count) profiles")
    }
}

enum LCProfileError: LocalizedError {
    case empty

    var errorDescription: String? {
        switch self {
        case .empty: return "The profile file contains no records."
        }
    }
}

struct ProfileRow: View {
    let profile: LCAppProfile
    let onRename: () -> Void
    let onEditNote: () -> Void
    let onDelete: () -> Void

    var body: some View {
        NavigationLink {
            ProfileDetailView(
                profile: profile,
                onRename: onRename,
                onEditNote: onEditNote,
                onDelete: onDelete
            )
        } label: {
            HStack {
                Image(systemName: profile.isFavorite ? "star.fill" : "person.crop.square")
                    .foregroundStyle(profile.isFavorite ? .yellow : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .font(.footnote.weight(.medium))
                    Text(profile.note.isEmpty ? "No note" : profile.note)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
    }
}

struct ProfileDetailView: View {
    let profile: LCAppProfile
    let onRename: () -> Void
    let onEditNote: () -> Void
    let onDelete: () -> Void

    @ObservedObject private var store = LCFeatureStore.shared

    private var liveProfile: LCAppProfile? {
        store.state.profiles.values.flatMap { $0 }.first { $0.id == profile.id }
    }

    var body: some View {
        List {
            if let current = liveProfile {
                Section("Profile") {
                    ModernInfoRow(title: "Name", value: current.name, systemImage: "textformat")
                    ModernInfoRow(title: "Created", value: current.createdAt.lcDisplayString, systemImage: "calendar")
                    ModernInfoRow(title: "Updated", value: current.updatedAt.lcDisplayString, systemImage: "clock")
                    Toggle("Favorite", isOn: Binding(
                        get: { current.isFavorite },
                        set: { value in LCFeatureStore.shared.mutate { state in
                            for (key, original) in state.profiles {
                                var items = original
                                if let index = items.firstIndex(where: { $0.id == current.id }) {
                                    items[index].isFavorite = value
                                    items[index].updatedAt = Date()
                                    state.profiles[key] = items
                                }
                            }
                        } }
                    ))
                }

                Section("Display preference") {
                    Picker("Layout", selection: Binding(
                        get: { current.preferredGrid },
                        set: { value in LCFeatureStore.shared.mutate { state in
                            for (key, original) in state.profiles {
                                var items = original
                                if let index = items.firstIndex(where: { $0.id == current.id }) {
                                    items[index].preferredGrid = value
                                    items[index].updatedAt = Date()
                                    state.profiles[key] = items
                                }
                            }
                        } }
                    )) {
                        Text("Use library setting").tag(nil as Bool?)
                        Text("Grid").tag(true as Bool?)
                        Text("List").tag(false as Bool?)
                    }
                    Picker("Launch preference", selection: Binding(
                        get: { current.launchInMultitask },
                        set: { value in LCFeatureStore.shared.mutate { state in
                            for (key, original) in state.profiles {
                                var items = original
                                if let index = items.firstIndex(where: { $0.id == current.id }) {
                                    items[index].launchInMultitask = value
                                    items[index].updatedAt = Date()
                                    state.profiles[key] = items
                                }
                            }
                        } }
                    )) {
                        Text("Use app setting").tag(nil as Bool?)
                        Text("Multitask").tag(true as Bool?)
                        Text("Standard").tag(false as Bool?)
                    }
                    Text("These are metadata preferences. Multitask launch is only applied if the host supports and allows it.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Note") {
                    Text(current.note.isEmpty ? "No note" : current.note)
                        .font(.footnote)
                    Button("Edit note") { onEditNote() }
                    Button("Rename") { onRename() }
                    Button(role: .destructive) { onDelete() } label: {
                        Text("Delete profile")
                    }
                }
            }
        }
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
