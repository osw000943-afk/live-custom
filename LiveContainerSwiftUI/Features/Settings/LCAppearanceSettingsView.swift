//
//  LCAppearanceSettingsView.swift
//  LiveContainerSwiftUI
//
//  Additive preference screen. Values are stored in the existing app-group
//  defaults under new keys; no upstream preference keys are overwritten.
//

import SwiftUI

struct LCAppearanceSettingsView: View {
    @EnvironmentObject private var themeStore: ModernThemeStore

    var body: some View {
        List {
            Section {
                Picker("Appearance", selection: $themeStore.appearance) {
                    ForEach(ModernAppearance.allCases) { option in
                        Label(option.displayName, systemImage: option.systemImage).tag(option)
                    }
                }
                .pickerStyle(.inline)
            } header: {
                Text("Appearance")
            } footer: {
                Text("System follows the iOS appearance setting. Light and Dark override it for LiveContainer only.")
            }

            Section {
                ForEach(ModernAccent.allCases) { option in
                    Button {
                        themeStore.accent = option
                    } label: {
                        HStack {
                            Image(systemName: themeStore.accent == option ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(option.color)
                            Text(option.displayName)
                            Spacer()
                            Circle()
                                .fill(option.color)
                                .frame(width: 18, height: 18)
                        }
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Accent color")
            }

            Section {
                ModernInfoRow(title: "Grid layout", value: LCUtils.appGroupUserDefault.bool(forKey: "LCModernLibraryGrid") ? "On" : "Off")
                ModernInfoRow(title: "Favorites", value: "\(LCUtils.appGroupUserDefault.array(forKey: "LCModernFavorites")?.count ?? 0)")
            } header: {
                Text("Library")
            } footer: {
                Text("Layout and favorites are managed from the App Library screen.")
            }
        }
        .navigationTitle("Appearance")
    }
}
