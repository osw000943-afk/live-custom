//
//  LCFeatureStore.swift
//  LiveContainerSwiftUI
//
//  Additive, atomic JSON store for custom-fork data. All mutations happen on the
//  main queue; encoding and disk writes happen on a background queue with a
//  generation token so stale writes cannot overwrite newer state.
//

import Foundation
import SwiftUI

final class LCFeatureStore: ObservableObject {
    static let shared = LCFeatureStore()

    @Published var state: LCFeatureState

    private let queue = DispatchQueue(label: "com.livecontainer.custom.featurestore", qos: .utility)
    private var saveToken: UInt64 = 0

    private static var directory: URL {
        LCPath.docPath.appendingPathComponent("LiveContainerCustom", isDirectory: true)
    }

    private static var fileURL: URL {
        directory.appendingPathComponent("feature-state.json")
    }

    private init() {
        var loaded = LCFeatureState()
        do {
            let data = try Data(contentsOf: Self.fileURL)
            loaded = try JSONDecoder().decode(LCFeatureState.self, from: data)
        } catch {
            // A missing or damaged custom-state file must never prevent launch.
            // Upstream app data is not read or modified here.
            loaded = LCFeatureState()
        }
        state = loaded
    }

    func mutate(_ block: @escaping (inout LCFeatureState) -> Void) {
        DispatchQueue.main.async {
            block(&self.state)
            self.scheduleSave()
        }
    }

    func clearEvents() {
        mutate { state in
            state.events.removeAll()
        }
    }

    func replaceQuickActions(_ items: [LCQuickActionItem]) {
        mutate { state in
            state.quickActions.schemaVersion = 1
            state.quickActions.items = items
        }
    }

    var visiblePinnedQuickActions: [LCQuickActionKind] {
        state.quickActions.items
            .filter { $0.isVisible && $0.isPinned && LCFeatureRegistry.isAvailable($0.kind) }
            .map(\.kind)
    }

    var visibleQuickActions: [LCQuickActionKind] {
        state.quickActions.items
            .filter { $0.isVisible && LCFeatureRegistry.isAvailable($0.kind) }
            .map(\.kind)
    }

    private func scheduleSave() {
        saveToken &+= 1
        let token = saveToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, token == self.saveToken else { return }
            let snapshot = self.state
            self.queue.async {
                do {
                    let fm = FileManager.default
                    try fm.createDirectory(at: Self.directory, withIntermediateDirectories: true)
                    let data = try JSONEncoder().encode(snapshot)
                    try data.write(to: Self.fileURL, options: .atomic)
                } catch {
                    NSLog("[LCFeatureStore] could not save custom state: %@", error.localizedDescription)
                }
            }
        }
    }
}
