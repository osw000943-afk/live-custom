//
//  ModernDesignSystem.swift
//  LiveContainerSwiftUI
//
//  Custom fork UI layer. This file is additive: it does not replace or modify
//  any upstream signing, loader, model or persistence code.
//

import SwiftUI

enum ModernAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var systemImage: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum ModernAccent: String, CaseIterable, Identifiable {
    case blue
    case indigo
    case purple
    case pink
    case red
    case orange
    case green
    case teal

    var id: String { rawValue }

    var displayName: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .pink: return .pink
        case .red: return .red
        case .orange: return .orange
        case .green: return .green
        case .teal: return .teal
        }
    }
}

enum ModernTheme {
    static let defaults = LCUtils.appGroupUserDefault

    private static let appearanceKey = "LCModernAppearance"
    private static let accentKey = "LCModernAccentColor"

    static var appearance: ModernAppearance {
        get {
            ModernAppearance(rawValue: defaults.string(forKey: appearanceKey) ?? "") ?? .system
        }
        set { defaults.set(newValue.rawValue, forKey: appearanceKey) }
    }

    static var accent: ModernAccent {
        get {
            ModernAccent(rawValue: defaults.string(forKey: accentKey) ?? "") ?? .blue
        }
        set { defaults.set(newValue.rawValue, forKey: accentKey) }
    }

    static var cornerRadius: CGFloat { 16 }
    static var compactSpacing: CGFloat { 8 }
    static var spacing: CGFloat { 14 }
}

struct ModernCardModifier: ViewModifier {
    var padding: CGFloat = 14
    var inset: Bool = false

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: ModernTheme.cornerRadius, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: ModernTheme.cornerRadius, style: .continuous)
                    .strokeBorder(Color(uiColor: .separator).opacity(0.25), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 2)
            .padding(.horizontal, inset ? 0 : 4)
    }
}

extension View {
    func modernCard(padding: CGFloat = 14) -> some View {
        modifier(ModernCardModifier(padding: padding))
    }
}

struct ModernSectionHeader: View {
    let title: String
    var systemImage: String? = nil
    var action: (() -> Void)? = nil
    var actionTitle: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(.tint)
            }
            Text(title)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
            Spacer()
            if let action, let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 6)
    }
}

struct ModernBadge: View {
    let text: String
    var systemImage: String? = nil
    var color: Color = .accentColor

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.14), in: Capsule())
        .foregroundStyle(color)
        .accessibilityLabel(text)
    }
}

struct ModernInfoRow: View {
    let title: String
    let value: String
    var systemImage: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let systemImage {
                Image(systemName: systemImage)
                    .frame(width: 20)
                    .foregroundStyle(.secondary)
            }
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.footnote)
    }
}

struct ModernEmptyState: View {
    let systemImage: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }
}

struct ModernUnavailableRow: View {
    let title: String

    var body: some View {
        ModernInfoRow(title: title, value: "Not available on iOS", systemImage: "questionmark.circle")
    }
}

struct ModernLoadingRow: View {
    let label: String

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(label)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

struct ModernToolbarMenu<Label: View>: View {
    let label: Label
    let actions: [ModernToolbarAction]

    var body: some View {
        Menu {
            ForEach(actions) { action in
                Button {
                    action.handler()
                } label: {
                    Label(action.title, systemImage: action.systemImage)
                }
            }
        } label: {
            label
        }
    }
}

struct ModernToolbarAction: Identifiable {
    let id = UUID()
    let title: String
    let systemImage: String
    let handler: () -> Void
}
