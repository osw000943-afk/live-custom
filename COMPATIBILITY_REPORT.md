# COMPATIBILITY_REPORT.md — LiveContainer Custom

## Công cụ

`Features/Compatibility/LCCompatibilityChecker.swift` nhận `LCIPAAnalysis` (từ IPA Workshop analyzer) hoặc `LCIPAImportRecord` (từ Version History) và tạo báo cáo **chỉ đọc**. Không patch binary, không thêm entitlement, không đổi chữ ký, không cài app.

## Nhóm kiểm tra

| Nhóm | Dữ liệu | Indicator |
|---|---|---|
| Mach-O architecture | Fat/thin header (`LCPureMachOParser`) | arm64 → compatible; arm64e-only → warning; không đọc được → cannot determine |
| Minimum deployment target | `MinimumOSVersion` so với `UIDevice.systemVersion` | device ≥ minimum → compatible; cũ hơn → potential issue; thiếu → cannot determine |
| Bundle ID | `CFBundleIdentifier` | reverse-DNS hợp lệ → compatible; lạ/thiếu → warning |
| Info.plist | display name, version, build | đủ → compatible; thiếu → warning |
| Frameworks | Top-level `*.framework` | có → cannot determine (không verify architecture/signature) |
| Dylibs | Top-level `*.dylib` | có → warning (xung đột loader/tweak) |
| Entitlements | `archived-expanded-entitlements.xcent` | có key → warning (signing thường không emit entitlement); không có → cannot determine |
| Provisioning | `embedded.mobileprovision` | luôn cannot determine vì signing thường không áp profile |
| Metadata | size, warnings từ analyzer | bất thường → warning |

## Phân loại

- **Compatible indicator** — tín hiệu tích cực từ metadata, không phải cam kết.
- **Warning** — cần kiểm tra thêm, vẫn có thể chạy.
- **Potential issue** — khả năng cao gây lỗi khi launch trên thiết bị này.
- **Cannot determine** — không đủ dữ liệu tĩnh; không được suy diễn.

## Giới hạn bắt buộc

- Không khẳng định "app sẽ chạy được" chỉ dựa trên phân tích tĩnh.
- Không đọc/đoán entitlement Runtime, JIT state, sandbox thực tế của guest.
- Không tự sửa binary hay tự cấp entitlement.
- Báo cáo được lưu trong custom state (tối đa 50) và export JSON qua share sheet.

## Trạng thái kiểm thử

| Hạng mục | Trạng thái |
|---|---|
| Code review service + UI | Passed (static review) |
| Build Xcode/CI trên source tree hiện tại | **Not tested locally** (Linux, không có Xcode) — cần push để chạy workflow |
| Phân tích IPA thật trên thiết bị | Not tested |
| Độ chính xác indicator với guest app thật | Not tested |
