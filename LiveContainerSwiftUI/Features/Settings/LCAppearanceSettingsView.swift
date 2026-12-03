//
//  LCAppearanceSettingsView.swift
//  LiveContainerSwiftUI
//
//  Additive preference screen. Values are stored in the existing app-group
//  defaults under new keys; no upstream preference keys are overwritten.
//

import SwiftUI

struct LCAppearanceSettingsView: View {
    @State private var appearance: ModernAppearance = ModernTheme.appearance
    @State private var accent: ModernAccent = ModernTheme.accent

    var body: some View {
        List {
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(ModernAppearance.allCases) { option in
                        Label(option.displayName, systemImage: option.systemImage).tag(option)
                    }
                }
                .pickerStyle(.inline)
                .onChange(of: appearance) { newValue in
                    ModernTheme.appearance = newValue
                }
            } header: {
                Text("Appearance")
            } footer: {
                Text("System follows the iOS appearance setting. Light and Dark override it for LiveContainer only.")
            }

            Section {
                ForEach(ModernAccent.allCases) { option in
                    Button {
                        accent = option
                        ModernTheme.accent = option
                    } label: {
                        HStack {
                            Image(systemName: accent == option ? "checkmark.circle.fill" : "circle")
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
