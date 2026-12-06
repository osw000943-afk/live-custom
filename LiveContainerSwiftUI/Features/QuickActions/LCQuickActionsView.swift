//
//  LCQuickActionsView.swift
//  LiveContainerSwiftUI
//
//  Configurable quick-action list. Only actions in LCFeatureRegistry are shown,
//  so a shortcut can never point at an unimplemented feature.
//

import SwiftUI

struct LCQuickActionsView: View {
    @ObservedObject private var store = LCFeatureStore.shared
    @EnvironmentObject private var sharedModel: SharedModel
    @Environment(\.editMode) private var editMode

    var onDismiss: () -> Void = {}

    @State private var showActivityCenter = false
    @State private var showLaunchCenter = false
    @State private var showCompatibility = false
    @State private var showHealth = false
    @State private var showStorage = false
    @State private var showSnapshots = false
    @State private var message: String?

    private var items: [LCQuickActionItem] {
        store.state.quickActions.items.filter { LCFeatureRegistry.isAvailable($0.kind) }
    }

    var body: some View {
        List {
            Section {
                Text("Pin an action to show it on the App Library. Hidden actions stay in this list but are not shown anywhere else.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Actions") {
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.kind.systemImage)
                            .foregroundStyle(.tint)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.kind.displayName)
                                .font(.subheadline.weight(.medium))
                            if editMode?.wrappedValue.isEditing == true {
                                Toggle("Visible", isOn: binding(for: item.id, keyPath: \.isVisible))
                                    .toggleStyle(.switch)
                                    .font(.caption2)
                                Toggle("Pin to App Library", isOn: binding(for: item.id, keyPath: \.isPinned))
                                    .toggleStyle(.switch)
                                    .font(.caption2)
                            }
                        }
                        Spacer()
                        if item.isPinned && item.isVisible {
                            ModernBadge(text: "Pinned", systemImage: "pin.fill", color: .blue)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard editMode?.wrappedValue.isEditing != true else { return }
                        perform(item.kind)
                    }
                }
                .onMove { source, destination in
                    var all = store.state.quickActions.items
                    let availableIndices = all.indices.filter { LCFeatureRegistry.isAvailable(all[$0].kind) }
                    guard let sourcePosition = source.first,
                          sourcePosition < availableIndices.count,
                          destination < availableIndices.count else { return }
                    let from = availableIndices[sourcePosition]
                    let to = availableIndices[destination]
                    let moved = all.remove(at: from)
                    all.insert(moved, at: to)
                    store.replaceQuickActions(all)
                }
            }

            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Quick Actions")
        .toolbar {
            EditButton()
        }
        .sheet(isPresented: $showActivityCenter) {
            NavigationView {
                LCActivityCenterView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showLaunchCenter) {
            NavigationView {
                LCSmartLaunchView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showCompatibility) {
            NavigationView {
                LCCompatibilityCheckerView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showHealth) {
            NavigationView {
                LCLibraryHealthView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showStorage) {
            NavigationView {
                LCStorageManagerView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .sheet(isPresented: $showSnapshots) {
            NavigationView {
                LCSnapshotView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
        }
        .onAppear {
            LCActivityLogger.log(.quickAction, status: .info, message: "Quick Actions opened")
        }
    }

    private func binding(for id: String, keyPath: WritableKeyPath<LCQuickActionItem, Bool>) -> Binding<Bool> {
        Binding(
            get: {
                store.state.quickActions.items.first { $0.id == id }?[keyPath: keyPath] ?? false
            },
            set: { newValue in
                var all = store.state.quickActions.items
                if let index = all.firstIndex(where: { $0.id == id }) {
                    all[index][keyPath: keyPath] = newValue
                    if keyPath == \.isPinned && newValue {
                        all[index].isVisible = true
                    }
                }
                store.replaceQuickActions(all)
            }
        )
    }

    private func firstFavoriteApp() -> LCAppModel? {
        let keys = LCUtils.appGroupUserDefault.array(forKey: "LCModernFavorites") as? [String] ?? []
        let apps = sharedModel.apps + sharedModel.hiddenApps
        for key in keys {
            if let app = apps.first(where: { LCLaunchCoordinator.appKey(for: $0) == key }) {
                return app
            }
        }
        return nil
    }

    private func perform(_ kind: LCQuickActionKind) {
        LCActivityLogger.log(.quickAction, status: .success, message: "Quick action: \(kind.displayName)")
        switch kind {
        case .importIPA:
            sharedModel.selectedTab = .apps
            NotificationCenter.default.post(name: .lcImportIPARequested, object: nil)
            onDismiss()
        case .openLibrary:
            sharedModel.selectedTab = .apps
            onDismiss()
        case .activityCenter:
            showActivityCenter = true
        case .recentApps:
            showLaunchCenter = true
        case .compatibilityCheck:
            showCompatibility = true
        case .scanLibrary:
            showHealth = true
        case .storageManager:
            showStorage = true
        case .createSnapshot:
            showSnapshots = true
        case .launchFavorite:
            guard let favorite = firstFavoriteApp() else {
                message = "No favorite app is configured. Add one from the App Library first."
                return
            }
            onDismiss()
            Task {
                do {
                    try await LCLaunchCoordinator.launch(favorite, source: "Quick Actions")
                } catch {
                    await MainActor.run { message = error.localizedDescription }
                }
            }
        default:
            message = "This action is not available in this build."
        }
    }
}

struct LCQuickActionStrip: View {
    let kinds: [LCQuickActionKind]
    let onImport: () -> Void
    let onLibrary: () -> Void
    let onActivityCenter: () -> Void
    let onRecentApps: () -> Void
    let onLaunchFavorite: () -> Void
    let onCompatibility: () -> Void
    let onScanLibrary: () -> Void
    let onStorage: () -> Void
    let onSnapshot: () -> Void

    var body: some View {
        if !kinds.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ModernSectionHeader(title: "Quick actions", systemImage: "bolt.circle")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(kinds, id: \.self) { kind in
                            Button {
                                LCActivityLogger.log(.quickAction, status: .success, message: "Pinned quick action: \(kind.displayName)")
                                switch kind {
                                case .importIPA: onImport()
                                case .openLibrary: onLibrary()
                                case .activityCenter: onActivityCenter()
                                case .recentApps: onRecentApps()
                                case .launchFavorite: onLaunchFavorite()
                                case .compatibilityCheck: onCompatibility()
                                case .scanLibrary: onScanLibrary()
                                case .storageManager: onStorage()
                                case .createSnapshot: onSnapshot()
                                default: break
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: kind.systemImage)
                                    Text(kind.displayName)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color(uiColor: .tertiarySystemBackground))
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}
