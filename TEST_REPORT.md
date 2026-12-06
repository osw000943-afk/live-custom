# TEST_REPORT.md — LiveContainer Custom

Phân loại: **Passed** / **Failed** / **Not tested** / **Blocked**. Không tự nhận đã chạy trên iPhone/iPad khi chưa chạy.

---

## 1. Kiểm tra tĩnh (Passed)

| Hạng mục | Phương pháp | Kết quả |
|---|---|---|
| Toàn vẹn core | `sha256sum -c CORE_BASELINE.sha256` | **Passed — 120/120 khớp** sau tất cả milestone |
| Cân bằng delimiter Swift | Script Python quét toàn bộ file Swift mới/sửa (bỏ qua string/comment) | **Passed** |
| Cấu trúc JSON | `json.load` cho các file JSON trong repo | **Passed** |
| Cấu trúc workflow | `yaml.safe_load(.github/workflows/build.yml)` | **Passed** |
| Secret scan (local approximation) | Regex private-key / credential literal | **Passed — không tìm thấy** |
| filesystem-synchronized target | Kiểm tra `PBXFileSystemSynchronizedRootGroup` trong pbxproj | **Passed** — file mới tự động vào target |

## 2. Build / CI

| Hạng mục | Trạng thái |
|---|---|
| CI build end-to-end (commit `9e28bd0`, Xcode 26.3, `macos-15`) | **Passed** — archive + IPA chưa ký, run `47095213877` (baseline trước 10 feature) |
| **CI build trên source tree sau 10 feature** | **Passed** — run `47609218171`, commit `0721e85`, `static-checks` 3s + `build` 1m47s, `xcodebuild archive` exit 0 |
| **Đóng gói IPA** | **Passed** — `LiveContainer-Custom-v3.8.14.ipa`, 5.868.764 byte; `unzip -t` OK |
| **Artifact** | **Passed** — IPA + archive tar + build log + signature log được upload |
| **Trạng thái ký host app** | **Ad-hoc / chưa ký có chữ ký Distribution** — đúng chế độ `ad-hoc-unsigned`; chữ ký cuối do công cụ sideload áp đặt |
| Ký host app bằng Secrets | **Blocked** — không có secrets trong repo; workflow có nhánh riêng |
| Cài IPA lên thiết bị | **Not tested** |

### Lỗi build CI đã gặp và sửa trong lần nâng cấp này

| Run | Lỗi | Fix | Commit |
|---|---|---|---|
| `47608341334` | `expected '(' in argument list of function declaration` tại `LCSmartLaunchView.swift:205` | `private func mostLaunchedName -> String` → `private var mostLaunchedName: String` | `32e7121` |
| `47608511764` | 24 lỗi Swift: shadowing `severity(for:)`, `FileHandle(forReadingFrom:)` non-optional/throwing, `NSMutableDictionary?`, `Section(...) footer:`, `IndexSet`, `Dictionary.Keys.intersection`, `LCSnapshotFile` không Identifiable, `sharedModel` private, `buildIf` iOS 16 trong toolbar | Sửa từng file; split body `LCProfileManagerView` để tránh type-check timeout | `0721e85` |
| `47609218171` | — | **Passed** | `0721e85` |

## 3. Checklist yêu cầu

| # | Hạng mục | Trạng thái | Ghi chú |
|---|---|---|---|
| 1 | Import một IPA | Not tested | Luồng gốc giữ nguyên; record được tạo bởi tracker |
| 2 | Import nhiều IPA | Not tested | Batch tuần tự qua `startInstallApp` |
| 3 | Phát hiện IPA trùng | Not tested | SHA-256; code review passed |
| 4 | Mở App Details | Not tested | Commit trước đó code-review passed |
| 5 | Compatibility Checker | Not tested | Service/UI review passed |
| 6 | Xem Entitlements | Not tested | Dùng `LCMachOUtils` gốc, read-only |
| 7 | Xem App Groups | Not tested | Read-only, tab Containers |
| 8 | Tạo Snapshot | Not tested | Cần container thật |
| 9 | Restore Snapshot | Not tested | Có xác nhận + verify hash |
| 10 | Kiểm tra Storage | Not tested | Reuse `LCStorageManagementModel` |
| 11 | Activity Center | Not tested | UI/event review passed |
| 12 | Quick Actions | Not tested | Registry lọc action chưa implement |
| 13 | UI iPhone nhỏ | Not tested | Không có simulator trong env |
| 14 | Light/Dark Mode | Not tested | `ModernThemeStore` review passed |
| 15 | Signing + launch flow gốc | Not tested | Core giữ nguyên 120/120; bắt buộc regression trên thiết bị |

## 4. Lỗi đã sửa trong lần nâng cấp này (static review)

- Theme đổi không apply ngay → `ModernThemeStore` + `onReceive(UserDefaults.didChangeNotification)`.
- Backup mất kiểu Bool/Array và checksum có thể lệch do key order → canonical sorted-key encode + typed settings.
- NavigationView lồng nhau ở Tweaks/Sources → tool sheet không wrap các view đã có NavigationView riêng.
- `SearchContext` bị tạo lại → `@StateObject`.
- Bundle ID bị cắt / badge tràn grid → wrap 2 dòng + badge scroll ngang.
- Xoá app ở App Details để lại state cũ → xoá khỏi mọi list, refresh URL schemes, pop màn hình, ghi log.
- Preview force-unwrap `LCAppInfo` → optional guard.

## 5. Blocked / không thể test ở env này

- Xcode, iOS simulator, thiết bị: không có.
- JIT realtime, CPU/RAM, crash log guest: loader không expose.
- Dữ liệu guest bị sandbox bảo vệ: không truy cập (theo thiết kế).
- Ký host app với Secrets: không có secrets.

## 6. Cách kiểm chứng tiếp theo

```bash
# Trên máy có Xcode hoặc GitHub Actions runner
sha256sum -c CORE_BASELINE.sha256
sh .github/prepare_dependencies.sh
git submodule update --init --recursive

# Push để chạy .github/workflows/build.yml (static-checks → build)
# Sau khi có IPA: tự ký bằng certificate của bạn, cài qua AltStore/SideStore
```

Sau khi có thiết bị: chạy lại đúng 15 mục ở bảng 3, ghi kết quả thật vào bảng này, chỉ đổi sang **Passed** khi đã quan sát được hành vi trên máy.
