# Changelog — LiveContainer Custom Fork

All notable changes in this fork are documented here. Upstream history is preserved via the `upstream/main` remote at baseline commit `f7965ef83fe281f008de180c2ac4a90f093451f9`.

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). This fork does not claim to be an official upstream release.

## [Unreleased]

### Milestone 1 — Foundation
- `Features/Core/LCFeatureStore.swift`: atomic, debounced JSON store at `Documents/LiveContainerCustom/feature-state.json` with generation-token writes and graceful recovery from damaged custom state. Upstream persistence is untouched.
- `Features/Core/LCActivityLogger.swift`: append-only activity events with redaction of passwords/tokens/private keys and bounded history.
- `Features/Core/LCFeatureSupport.swift`: read-only file size, streaming SHA-256, JSON export and share-sheet helpers.
- `Features/Activity/LCActivityCenterView.swift`: real event timeline with search, type/severity filters, detail view, JSON export, confirmation-gated clearing and live host error/signing status.
- `Features/QuickActions/LCQuickActionsView.swift`: configurable actions with pin/hide/reorder; unimplemented actions are filtered out by `LCFeatureRegistry`.
- Pinned quick-action strip on the custom App Library; import action routes through the existing file importer.
- Tools hub regrouped into implemented categories (IPA, Signing, Launch/Runtime, Backup/Storage, Diagnostics).
- Launch attempts, installations, backups, restores, re-signing and app deletion now emit real activity events from UI wrappers; no launch/signing core method was modified.

### Milestone 2 — Application management
- `Features/Launch/LCLaunchCoordinator.swift`: shared preflight (already running / signing / unsigned / recorded host error) and launch wrapper using the unchanged `runApp()` path.
- `Features/Launch/LCSmartLaunchView.swift`: Launch Center with favorites, recent apps, full launch history, statistics, recorded errors, JIT configuration text and preflight-gated launch buttons.
- `Features/Profiles/LCProfileManagerView.swift`: multiple metadata profiles per app (name, note, favorite, display and launch preferences) with export/import and confirmation-gated restore. No profile touches signing, bundle ID or containers.
- `Features/IPAHistory/LCIPAHistoryTracker.swift` + `LCIPAHistoryView.swift`: real import records (SHA-256, size, timestamp), two-record comparison of Info.plist/architectures/frameworks/dylibs/entitlements, notable-change detection and JSON report export. The original import flow still performs the install.
- App Details links to App Profiles and IPA Version History; Tools hub gained Launch Center, App Profiles and Version History.
- Quick Actions gained "Recent apps" and "Launch favorite app"; both are only exposed after their implementations exist.

### Milestone 3 — IPA tools
- `Features/Compatibility/LCCompatibilityChecker.swift` + `LCCompatibilityCheckerView.swift`: static, read-only compatibility report with compatible/warning/potential-issue/cannot-determine findings, saved history and JSON export. Explicitly does not guarantee launch success or modify binaries.
- `Features/BatchImport/LCBatchImportView.swift` + `Views/AppList/LCAppListView+Batch.swift`: multiple-file queue that hands each IPA one at a time to the unchanged `startInstallApp` flow; per-file and overall progress, duplicate-by-hash detection, between-file pause/cancel, retry, final results and restart-aware recovery messaging.
- `Features/Health/LCLibraryHealthScanner.swift` + `LCLibraryHealthView.swift`: read-only library scan (duplicate IPAs, missing metadata, icon references, invalid records, abnormal Bundle IDs, unlinked backups, container references, temporary leftovers) with grouped report, suggestions and rescan. No automatic deletion or repair.
- Compatibility Checker and Library Health are also reachable from App Details and Quick Actions.

### Milestone 4 — Data management
- `Features/Core/LCTarArchive.swift`: dependency-free ustar store-format writer/reader with header checks and path validation.
- `Features/Snapshot/LCSnapshotManager.swift` + `LCSnapshotView.swift`: versioned snapshots of host-readable container files with per-file SHA-256 manifest, whole-archive checksum, compare, export to Files, archive import, delete and confirmation-gated restore. Identity files, app bundles and certificates are excluded; skipped files are reported.
- `Features/Storage/LCStorageManagerView.swift`: category breakdown (app bundles, application data, backups, temporary, IPA files, metadata), proportional bar chart, large-file and old-backup discovery, cancellation and confirmation-gated cleanup of verified extraction folders. Reuses existing `LCStorageManagementModel`.
- App Details can open snapshots directly; Quick Actions gained Storage Manager and Create Snapshot.

### Milestone 5 — Integration & polish
- `Features/Dashboard/LCDashboardView.swift`: dashboard with real counts, latest launch/backup/error and on-demand storage measurement; compact summary card on the Tools hub.
- Activity Center event details can now open App Details for events that carry an app key.
- Tools grouped into five implemented categories; library pinned quick actions now cover every registered quick-action kind (unregistered kinds stay hidden).
- `.github/workflows/build.yml`: added `static-checks` job (core SHA-256 baseline, JSON/YAML validation, secret scan) as a prerequisite for the macOS build job.
- Documentation: `FEATURE_ROADMAP.md`, `ARCHITECTURE.md`, `COMPATIBILITY_REPORT.md`, `BACKUP_RESTORE_REPORT.md`, rewritten `TEST_REPORT.md`.

### Fixed (full audit before CI)
- Restored missing `.jitDiagnostics` tool case and `CaseIterable` conformance for activity severity (compile blockers).
- Replaced the iOS 17-only two-argument `onChange` with the iOS 15-compatible form.
- Snapshot restore now honours nested paths and shared-vs-private container provenance; multiple-file swipe deletion removes all selected profiles.
- Batch start/retry now refuses to overwrite an in-flight queue; backup filenames include a UUID suffix.
- Tweaks/Sources sheets receive their own Done button; favourites refresh after a typed settings restore.

### Fixed (Milestone 1)
- Theme changes now apply immediately through `ModernThemeStore` instead of waiting for an unrelated re-render.
- Backup Center preserves Bool/array setting types and uses canonical sorted-key payload encoding so checksum verification is stable across decode/encode.
- Backup/restore failures and integrity mismatches are recorded and surfaced.
- Search debounce state is no longer recreated on view re-evaluation (`@StateObject`).
- Long bundle IDs wrap instead of being clipped; app badges no longer overflow grid cells.
- App Details deletion now removes the app from all library lists, refreshes guest URL schemes, logs the event and pops the detail screen.
- Removed a force-unwrap in the App Details preview.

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
- **Final 10-feature build:** run `47609218171`, commit `0721e85` — `static-checks` and `build` both green on `macos-15` / Xcode 26.3. Artifact `LiveContainer-Custom-v3.8.14.ipa` (5.868.764 byte), ad-hoc unsigned. Two earlier compile failures were fixed and documented in `TEST_REPORT.md`. Device testing remains pending.

### Not changed
- `ZSign/**`, `LCBootstrap.m`, `LCMachOUtils.*`, `LCSharedUtils.*`, `dyld_bypass_validation.*`, `TweakLoader/**`, `LiveProcess/**`, `LaunchAppExtension/**`, `SideStoreSupport/**`, `litehook/**`, `TestJITLess/**`.
- `LCAppInfo.*`, `LCAppModel.swift`, `LCContainer.swift`, `LCStorageManagementModel.swift`, `LCUtils.*`, `LCUtilsExtensions.swift`, `Shared.swift`, `unarchive.*`.
- `project.pbxproj`, `xcconfigs/**`, all entitlement files, `LiveContainer/Info.plist`.
- Bundle IDs, deployment targets, app groups, certificate/team ID logic and container on-disk schema.

### Known limitations
- New UI strings are English-only in this iteration; upstream `.loc` localization is unchanged but not applied to newly added labels.
- Backup Center stores metadata and settings only; it does not copy guest app data or certificates.
- No device build/run verification was possible in the development environment (see `TEST_REPORT.md`).
