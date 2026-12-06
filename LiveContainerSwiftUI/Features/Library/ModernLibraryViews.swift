//
//  ModernLibraryViews.swift
//  LiveContainerSwiftUI
//
//  Additive UI components for the custom fork. No core model/signing code is touched.
//

import SwiftUI

struct ModernLibraryHeader: View {
    let total: Int
    let jitCount: Int
    let favoriteCount: Int
    let lastLaunch: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("App Library")
                        .font(.system(.title2, design: .rounded).weight(.bold))
                    Text("\(total) app\(total == 1 ? "" : "s") ready")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
            }

            HStack(spacing: 10) {
                ModernStatTile(title: "JIT needed", value: "\(jitCount)", systemImage: "bolt.fill")
                ModernStatTile(title: "Favorites", value: "\(favoriteCount)", systemImage: "star.fill")
                ModernStatTile(
                    title: "Last launch",
                    value: lastLaunch.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Never",
                    systemImage: "clock"
                )
            }
        }
        .modernCard(padding: 14)
    }
}

struct ModernStatTile: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption)
                .foregroundStyle(.tint)
            Text(value)
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(Color(uiColor: .tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct ModernAppTile: View {
    let app: LCAppModel
    let isFavorite: Bool
    let darkIcon: Bool
    let onRun: () -> Void
    let onFavorite: () -> Void
    let onDetails: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Button(action: onRun) {
                    IconImageView(icon: app.appInfo.iconIsDarkIcon(darkIcon))
                        .frame(height: 58)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button(action: onFavorite) {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundStyle(isFavorite ? .yellow : .secondary)
                        .padding(4)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorite ? "Remove from favorites" : "Add to favorites")
            }

            Button(action: onDetails) {
                VStack(spacing: 3) {
                    Text(app.displayName)
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(app.bundleIdentifier)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("v\(app.version)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    if app.uiIsJITNeeded || app.uiIs32bit {
                        ModernBadge(text: "JIT", systemImage: "bolt.fill", color: .orange)
                    }
                    if app.uiIsShared {
                        ModernBadge(text: "Shared", systemImage: "square.and.arrow.up", color: .blue)
                    }
                    if app.uiIsLocked {
                        ModernBadge(text: "Locked", systemImage: "lock.fill", color: .purple)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 18)
        }
        .padding(9)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
