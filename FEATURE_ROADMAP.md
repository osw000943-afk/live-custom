# FEATURE_ROADMAP.md — LiveContainer Custom

Trạng thái tính theo source tree hiện tại. "Implemented" nghĩa là có service + UI + xử lý lỗi thật, **không** có nghĩa đã test trên thiết bị.

| # | Tính năng | Milestone | Trạng thái | File chính | Giới hạn thực tế |
|---|---|---|---|---|---|
| 01 | Smart Launch | 2 | Implemented | `Features/Launch/LCLaunchCoordinator.swift`, `LCSmartLaunchView.swift` | JIT realtime không có API; chỉ ghi cấu hình. Dùng `runApp()` gốc. |
| 02 | App Snapshot | 4 | Implemented | `Features/Snapshot/LCSnapshotManager.swift`, `LCSnapshotView.swift`, `Features/Core/LCTarArchive.swift` | Chỉ file container host đọc được; loại identity/lock file; restore có xác nhận + verify hash. |
| 03 | IPA Update Tracker | 2 | Implemented | `Features/IPAHistory/LCIPAHistoryTracker.swift`, `LCIPAHistoryView.swift` | Record được tạo khi chọn IPA trong luồng import gốc; tự cập nhật ứng dụng bị cấm. |
| 04 | Storage Manager | 4 | Implemented | `Features/Storage/LCStorageManagerView.swift` | Tái dùng `LCStorageManagementModel`; không quét liên tục; dọn chỉ temp đã xác minh + xác nhận. |
| 05 | Activity Center | 1 | Implemented | `Features/Core/LCActivityLogger.swift`, `Features/Activity/LCActivityCenterView.swift` | Log redact secret; timeline/search/filter/export; không ghi private key/token. |
| 06 | Compatibility Checker | 3 | Implemented | `Features/Compatibility/LCCompatibilityChecker.swift`, `LCCompatibilityCheckerView.swift` | Chỉ indicator tĩnh; không sửa binary, không khẳng định chạy được. |
| 07 | App Profiles | 2 | Implemented | `Features/Profiles/LCProfileManagerView.swift` | Metadata/preferencesOnly; không đụng signing/bundle ID/container. |
| 08 | Batch Import | 3 | Implemented | `Features/BatchImport/LCBatchImportView.swift`, `Views/AppList/LCAppListView+Batch.swift` | Tuần tự, đi qua `startInstallApp`; pause/cancel giữa các file; retry không sống qua restart. |
| 09 | Library Health Scanner | 3 | Implemented | `Features/Health/LCLibraryHealthScanner.swift`, `LCLibraryHealthView.swift` | Read-only; đề xuất nhưng không tự xóa/sửa. |
| 10 | Quick Actions | 1 | Implemented | `Features/QuickActions/LCQuickActionsView.swift` | `LCFeatureRegistry` lọc action chưa có implementation. |

## Milestone

1. **Foundation** — audit, Activity Center, Quick Actions, sửa UI (theme live, backup typed settings, nested nav, favorites state, badge/bundle ID, delete stale state).
2. **Application Management** — Smart Launch, App Profiles, IPA Update Tracker.
3. **IPA Tools** — Compatibility Checker, Batch Import, Library Health Scanner.
4. **Data Management** — App Snapshot, Storage Manager.
5. **Integration & Polish** — Dashboard, wiring chéo, docs, static checks trong CI, regression.

## Ma trận tích hợp

| Từ | Có thể mở |
|---|---|
| App Details | Compatibility Checker, Version History, App Profiles, App Snapshot, App Settings gốc |
| Activity Center | App Details của sự kiện có appKey |
| Version History | So sánh entitlement key + xuất báo cáo |
| Storage Manager | App Snapshot |
| Quick Actions | Import IPA, Library, Launch Center, Activity Center, Compatibility, Health, Storage, Snapshot |
| Tools | Dashboard và mọi tool theo 5 nhóm |

## Chưa làm (không đánh dấu hoàn thành)

- JIT realtime, CPU/RAM, crash log của guest app: loader không expose.
- Sao chép/sRestore toàn bộ dữ liệu bị iOS sandbox bảo vệ.
- Tự cập nhật IPA / tự thay cert / tự cấp entitlement.
- Test thiết bị thật (xem `TEST_REPORT.md`).
