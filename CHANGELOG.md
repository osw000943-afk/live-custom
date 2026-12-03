# Changelog — LiveContainer Custom Fork

All notable changes in this fork are documented here. Upstream history is preserved via the `upstream/main` remote at baseline commit `f7965ef83fe281f008de180c2ac4a90f093451f9`.

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). This fork does not claim to be an official upstream release.

## [Unreleased]

### Added
- `PROJECT_AUDIT.md`: full architecture/signing/loader audit with protected-file list and build instructions.
- `CORE_BASELINE.sha256`: SHA-256 manifest of 120 protected upstream files; verified unchanged after all fork changes.
- Modern UI foundation (`LiveContainerSwiftUI/DesignSystem/ModernDesignSystem.swift`): appearance (system/light/dark), eight accent presets, card/section/badge/info/empty-state components.
- Modern App Library presentation via `LCAppListView.modernBody`: summary header, Import IPA action, favorites, grid/list toggle, search and sorting. Upstream install/sign/JIT/deep-link methods are kept verbatim as `legacyBody` and remain the active action handlers.
- Modern four-tab shell via `LCTabView.modernBody`: Library / Containers / Tools / Settings. All upstream lifecycle checks, error/crash handling, download alerts and environment injection are preserved. Upstream tab body preserved as `legacyBody`.
- `LCContainerBrowserView`: read-only container overview, per-app container sizes, keychain group/app identifier and integrity checks.
- Tools hub with IPA Workshop, Signing Diagnostics, Runtime Monitor, Backup Center, Safe Mode, AI Assistant, Appearance, Tweaks, Sources and JIT Diagnostics.
- `LCIPAAnalyzer` + `LCIPAWorkshopView`: read-only IPA metadata, Mach-O architectures, frameworks, dylibs, entitlement keys and two-IPA comparison. Extraction happens in a unique temporary directory; the source IPA and binaries are never modified.
- `LCSigningDiagnosticsView`: read-only certificate status (upstream OCSP checker), expiration, team ID, host entitlements and installed-app signature checks.
- `LCRuntimeMonitorView`: only records upstream actually stores (last launch, install date, last error, signing-interrupted flag); unavailable metrics shown as unavailable.
- `LCSafeModeView`: failure inspection and recovery guidance; no data deletion or signature changes.
- `LCBackupCenterView`: JSON backup of UI settings, app-list metadata and container folder names with SHA-256 integrity check, confirmation-gated restore and local backup management. App data and certificates are excluded.
- `LCAIProvider` / `LCAIAssistantView`: provider interface plus on-device heuristic provider. No API key or endpoint embedded; no automatic repair actions.
- `.github/workflows/build.yml`: workflow_dispatch / push main / tag `v*` / PR, macOS runner, OpenSSL dependency setup, ad-hoc and secret-based signing modes, IPA/archive/log artifacts, signature verification, keychain cleanup, and tagged Release with generated report.

### Changed
- `README.md`: added fork overview, build/CI/secrets documentation and explicit upstream attribution; upstream README retained below the fork section.
- `LiveContainerSwiftUI/Views/LCTabView.swift`: `body` now delegates to `modernBody`; upstream body kept as `legacyBody` for rollback. One new `@State` tab index added and `dispatchURL` additionally syncs that index so upstream deep links still land on the correct screen.
- `LiveContainerSwiftUI/Views/AppList/LCAppListView.swift`: `body` now delegates to `modernBody`; upstream body kept as `legacyBody`. Three UI-only state properties added.

### Fixed
- CI: removed conflicting `-arch arm64` when `-destination generic/platform=iOS` is used.
- CI: restored the `litehook` submodule gitlink (`a7e9f599…`) so `litehook.h` resolves during the loader build.
- Swift: removed unused `ModernToolbarMenu` whose generic parameter shadowed `SwiftUI.Label`.
- CI: switched to Xcode 26.3, which provides the iOS 26 SDK required by upstream `.glassEffect` code.
- Diagnostics: removed a call to `LCP12CertHelper` (declared upstream but never implemented) to avoid a runtime crash.

### Verified
- GitHub Actions build succeeded (run `47095213877`, commit `9e28bd0`) producing an **unsigned** `LiveContainer-Custom-v3.8.14.ipa` (5.27 MB, `codesign -dv`: no signature, TeamIdentifier not set) plus archive, logs and report. Device testing is still pending; see `TEST_REPORT.md`.

### Not changed
- `ZSign/**`, `LCBootstrap.m`, `LCMachOUtils.*`, `LCSharedUtils.*`, `dyld_bypass_validation.*`, `TweakLoader/**`, `LiveProcess/**`, `LaunchAppExtension/**`, `SideStoreSupport/**`, `litehook/**`, `TestJITLess/**`.
- `LCAppInfo.*`, `LCAppModel.swift`, `LCContainer.swift`, `LCStorageManagementModel.swift`, `LCUtils.*`, `LCUtilsExtensions.swift`, `Shared.swift`, `unarchive.*`.
- `project.pbxproj`, `xcconfigs/**`, all entitlement files, `LiveContainer/Info.plist`.
- Bundle IDs, deployment targets, app groups, certificate/team ID logic and container on-disk schema.

### Known limitations
- New UI strings are English-only in this iteration; upstream `.loc` localization is unchanged but not applied to newly added labels.
- Backup Center stores metadata and settings only; it does not copy guest app data or certificates.
- No device build/run verification was possible in the development environment (see `TEST_REPORT.md`).
