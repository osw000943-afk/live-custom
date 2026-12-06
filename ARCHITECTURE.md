# ARCHITECTURE.md — LiveContainer Custom

## Nguyên tắc

Fork này **không viết lại core**. 120 file trong `CORE_BASELINE.sha256` (ZSign, loader, `LCAppInfo`, `LCContainer`, `LCUtils`, entitlements, pbxproj) được giữ nguyên byte-for-byte. Mọi tính năng mới nằm ở layer `LiveContainerSwiftUI/Features/**` và gọi lại API có sẵn.

```
LiveContainer (main.c, loader, ZSign)   ← Không đụng
        ↓ dlopen
LiveContainerShared (bootstrap, Mach-O, signing bridge) ← Không đụng
        ↓
LiveContainerSwiftUI
  ├─ Upstream UI (legacyBody)          ← Giữ nguyên method/protocol
  ├─ Custom UI (modernBody, Tools, App Details) ← Chỉ đổi presentation
  └─ Features/** (mới)                 ← Layer độc lập
```

## Layer dữ liệu mới

`Features/Core/LCFeatureStore.swift` — singleton `ObservableObject`, lưu một file JSON duy nhất:

```
Documents/LiveContainerCustom/feature-state.json
```

- Mọi mutate chạy trên main queue; encode + write chạy trên queue utility.
- Ghi debounced 0.35s với `saveToken` để bỏ ghi cũ.
- Decode dùng `decodeIfPresent` → file thiếu/cũ/hỏng vẫn khởi động được.
- Dung lượng có giới hạn: events 800, launches 500, IPA history 200, snapshots 100, reports 20–50, batch sessions 10.
- Không đụng schema `LCAppInfo.plist` / `LCContainerInfo.plist`. Với UserDefaults: chỉ **đọc** `LCModernFavorites`, `LCModernLibraryGrid`, `darkModeIcon`, `LCDontSignApp`, `LCCertificateTeamId`, `error`, `SigningInProgress`; hai ngoại lệ ghi có chủ đích là restore có xác nhận các key fork (`LCBackupCenterView`) và làm mới `LCGuestURLSchemes` sau khi xoá app (`LCAppDetailView`). Không ghi key signing/certificate/container identity.

Nội dung: activity events, launch records, profiles, IPA import records, snapshots, compatibility reports, batch sessions, health reports, quick-action config.

## Service độc lập

| Service | Vai trò | Core dependency |
|---|---|---|
| `LCActivityLogger` | Append event + redact secret | `LCFeatureStore` |
| `LCFileHelper` | Size, streaming SHA-256, JSON export | CryptoKit |
| `LCTarArchive` | ustar store-format write/extract | Foundation |
| `LCLaunchCoordinator` | Preflight + gọi `runApp()` | `LCAppModel` (đọc/gọi API có sẵn) |
| `LCIPAHistoryTracker` | Hash IPA, đọc metadata installed app | `LCPureMachOParser` |
| `LCCompatibilityChecker` | Phân tích `LCIPAAnalysis` | Chỉ đọc |
| `LCIPAHistoryTracker` / `LCLibraryHealthScanner` | Đọc plist, file, backup | Chỉ đọc |
| `LCSnapshotManager` | Copy file container, tar, verify SHA-256 | `LCPath` (đọc path) |
| `LCStorageManagerView` | Reuse `LCStorageManagementModel` | Không sửa model |

## Luồng import & batch

```
Quick action / Tools ──post .lcImportIPARequested──▶ LCAppListView.modernBody
                                                    └─ betterFileImporter (gốc)
                                                       └─ startInstallApp (gốc)

Batch view ─ chọn nhiều file ─ hash (background) ─ post .lcBatchImportRequested
     │
     └▶ LCAppListView+Batch.processBatch (tuần tự)
             └─ for each: startInstallApp (gốc) → cập nhật LCBatchSession → record IPA history
```

Determinant: batch **không** mở luồng signing riêng, **không** chạy đồng thời. Pause/cancel có hiệu lực giữa hai file.

## Snapshot & Restore

```
app.uiContainers → locate folder under Data/Application hoặc app-group
   → copy file (bỏ Info.plist, LCAppInfo.plist, LCContainerInfo.plist, lock)
   → manifest.json (path, size, sha256 từng file)
   → tar archive → SHA-256 archive → LCSnapshotRecord
```

Restore: verify archive checksum → extract temp → verify từng file → copy đè vào **folder đã tồn tại** (có xác nhận). File lạ/containers không tồn tại bị skip và báo cáo. Không tạo container identity mới.

## Điểm mở rộng an toàn đã dùng

1. Target `LiveContainerSwiftUI` là filesystem-synchronized → thêm file mới không cần sửa `project.pbxproj`.
2. `SharedModel` / `LCAppSortManager` injection giữ nguyên tại app root.
3. Theme dùng `ModernThemeStore` (`ObservableObject`) thay cho static read để apply ngay.
4. Mọi sheet navigation tự wrap `NavigationView` trừ view đã có sẵn (`LCTweaksView`, `LCSourcesView`) để tránh double nav bar.

## Rủi ro còn lại

- Không có Xcode/swiftc trong môi trường phát triển → chỉ build qua GitHub Actions; compile errors chỉ phát hiện ở CI.
- `sha256sum -c CORE_BASELINE.sha256` là kiểm tra integrity cuối cùng trước mọi build.
- `LCBatchRequest` truyền URL qua notification, không sống qua restart; UI nói rõ phải chọn lại file.
- Không test thiết bị → mọi luồng ký/launch guest vẫn phải regression trên iPhone/iPad.
