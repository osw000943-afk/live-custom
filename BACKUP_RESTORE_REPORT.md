# BACKUP_RESTORE_REPORT.md — LiveContainer Custom

Có **hai cơ chế riêng biệt**, không trùng chức năng.

## 1. Backup Center (`LCBackupCenterView`)

- File: `Documents/Backups/lc-backup-<timestamp>.json`.
- Nội dung: UI settings (appearance, accent, grid, favorites, sort) theo đúng kiểu dữ liệu gốc (String/Bool/Array) + metadata app (tên, bundle ID, version, ngày cài, lần chạy cuối, container folder).
- Checksum: SHA-256 trên **canonical JSON** (`outputFormatting = .sortedKeys`) → ổn định giữa encode/verify.
- Restore: verify checksum → xác nhận destructive → ghi lại setting đúng type → post `UserDefaults.didChangeNotification` để theme cập nhật ngay.
- **Không** backup/restore: app bundle, container data, certificate, private key, provisioning profile, entitlement.

## 2. App Snapshot (`LCSnapshotManager`)

- File: `Documents/Snapshots/<app>/<id>.tar` + `manifest.json`.
- Nội dung: file trong container folder của app mà host đọc được; mỗi file có path/size/SHA-256; archive có SHA-256 riêng.
- Loại trừ: `Info.plist`, `LCAppInfo.plist`, `LCContainerInfo.plist`, `containerLock.plist`; giới hạn 20.000 file / 500 MB và báo cáo nếu cắt.
- Restore: verify archive checksum → extract temp → verify từng file → ghi đè vào folder **đã tồn tại**; file không khớp hoặc container biến mất → skip + báo cáo.
- Yêu cầu xác nhận destructive trước restore và trước delete.
- Export: share archive `.tar` ra Files. Import `.tar` từ Files → validate manifest → tạo record.
- So sánh hai snapshot: file thêm/xoá/thay đổi + tổng số file/dung lượng.

## Điều không làm được

- Không sao chép dữ liệu nằm ngoài sandbox của LiveContainer.
- Không khôi phục container đã bị xoá (không tự tạo lại identity).
- Không backup chứng chỉ / provisioning / entitlements.
- Không tự động restore hay ghi đè khi chưa xác nhận.

## Trạng thái kiểm thử

| Hạng mục | Trạng thái |
|---|---|
| Review logic checksum/type | Passed (static) |
| `sha256sum -c CORE_BASELINE.sha256` | Passed |
| Tạo snapshot trên simulator/thiết bị | Not tested |
| Restore ghi đè file thật | Not tested |
| Export/import archive qua Files | Not tested |
| Dữ liệu guest bị iOS bảo vệ | Blocked (theo thiết kế, không truy cập) |
