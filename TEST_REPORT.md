# TEST_REPORT.md — LiveContainer Custom Fork

Trạng thái tính đến tag `v3.8.14`. Phân loại theo yêu cầu: **đã kiểm thử**, **đã build nhưng chưa test thiết bị**, **không thể kiểm thử**, **chưa triển khai**. Không tự nhận đã chạy trên iPhone khi chưa từng chạy.

---

## 1. Đã kiểm thử thành công

| Hạng mục | Phương pháp | Kết quả |
|---|---|---|
| Audit upstream | Clone `f7965ef`, đọc README/LICENSE/pbxproj/xcconfig, phân tích signing / loader / UI / CI, đối chiếu trực tiếp file nguồn | Pass |
| Toàn vẹn core sau mọi thay đổi | `sha256sum -c CORE_BASELINE.sha256` (120 file PROTECTED) | **Pass — 120/120 khớp baseline** |
| Cấu trúc JSON / YAML | `json.load` (4 file) + `yaml.safe_load(build.yml)` | Pass |
| Secret scan | Quét nội dung staged commit | Pass — không có key/private key |
| **Build CI end-to-end** | `xcodebuild archive` trên `macos-15` + Xcode 26.3, run `47095213877`, commit `9e28bd0` | **Pass — archive thành công** |
| **Đóng gói IPA** | `zip` + `unzip -t` | **Pass** |
| **Artifact** | `LiveContainer-Custom-v3.8.14.ipa` (5.27 MB), kèm archive tar, build log, report | Đã tải về và kiểm tra cấu trúc |
| **Trạng thái ký host app** | `codesign -dv` trong artifact | **no signature / TeamIdentifier=not set** — đúng yêu cầu build không ký |
| Kiểm tra chữ ký artifact | Bước `Verify artifact signature` trong workflow | Pass (chế độ ad-hoc ghi rõ "final signature applied by sideloading tool") |
| **Màn hình App Details (mới)** | Tạo `LCAppDetailView.swift`, kết nối từ `LCAppListView.modernOpenDetails` | Code review pass — dùng API model hiện có, không đụng core |

### Lỗi build đã gặp và đã sửa

| Lần | Lỗi | Nguyên nhân | Fix |
|---|---|---|---|
| 1 | `xcodebuild: destination implies architecture` (exit 70) | Dùng cùng `-destination generic/platform=iOS` và `-arch arm64` | Bỏ `-arch arm64` ở cả 2 bước archive |
| 2 | `'litehook.h' file not found` (exit 65) | Gitlink submodule `litehook` bị mất lúc chuyển baseline sang working tree | `git update-index --cacheinfo 160000,a7e9f599…,litehook`; CI checkout `submodules: recursive` đã fetch |
| 3 | `type 'Label' has no member 'init'` (exit 65) | Generic param `Label` trong `ModernToolbarMenu` che bí `SwiftUI.Label` | Xóa struct không dùng này |
| 4 | `.glassEffect` / type-check timeout (exit 65) | Xcode 16.4 (SDK iOS 18.5) không có API iOS 26 | Chuyển `xcode-version: '26.3'` (có SDK iOS 26) |

Sau 4 fix: build job xanh, IPA artifact được upload.

---

## 2. Đã build nhưng chưa kiểm thử trên thiết bị

| Hạng mục | Trạng thái |
|---|---|
| IPA `LiveContainer-Custom-v3.8.14.ipa` | Đã build trên CI, chưa cài lên iPhone/iPad |
| Import IPA → patch → sign → chạy guest app | Chưa chạy |
| Luồng ZSign / OCSP với certificate thật | Chưa chạy; core giữ nguyên 120/120 file |
| Container cũ / migration `LCDataUUID` → `LCContainers` | Chưa chạy |
| UI 4 tab, grid/list, favorites, Dark/Light, iPhone nhỏ | Chưa render trên simulator/thiết bị |
| Màn hình App Details (icon, phiên bản, Bundle ID, dung lượng, container, JIT, signing, lịch sử) | Đã triển khai UI, chưa render trên thiết bị |
| Backup Center restore trên dữ liệu thật | Chưa chạy |

**Lưu ý quan trọng:** build thành công **không** có nghĩa là cài được và chạy được trên mọi iPhone. IPA đang **không có chữ ký hợp lệ** — tự ký bằng AltStore/SideStore hoặc certificate của bạn trước khi cài.

---

## 3. Chưa thể kiểm thử do thiếu môi trường / thiết bị

- Môi trường phát triển là Linux, không có Xcode/simulator/thiết bị; mọi build kiểm chứng đều chạy trên GitHub Actions runner.
- Chế độ ký host app bằng Secrets chưa chạy (không có secrets trong repo).
- JIT realtime (`checkJITEnabled()` là static trong loader), CPU/RAM từng guest, crash log history — iOS/upstream không cung cấp.

---

## 4. Tính năng chưa triển khai (không đánh dấu hoàn thành)

| Tính năng | Trạng thái |
|---|---|
| Backup/Restore **dữ liệu guest app** | Chỉ backup metadata/settings; không sao chép container. |
| Remote AI provider | Chỉ có protocol + heuristics on-device; không endpoint/key nhúng. |
| JIT realtime / CPU / RAM / crash logs | Hiển thị "Not available on iOS". |
| Lịch sử khởi chạy đầy đủ | Chỉ `lastLaunched` / `installationDate` có sẵn. |
| Sửa binary / đổi chữ ký trong IPA Workshop | Không làm — công cụ chỉ đọc. |
| Localization cho chuỗi UI mới | Chưa thêm key `.xcstrings` cho label mới. |
| Thay signing engine / loader | Không làm. |

---

## 5. Rủi ro còn lại

1. `LCAppListView` / `LCTabView` giữ `legacyBody` cạnh `modernBody` — source lớn hơn nhưng rollback dễ; compile đã pass.
2. Tool hub mở Tweaks/Sources/JIT Diagnostics dạng sheet; deep link `.sources`/`.tweaks` map qua tab Tools — cần test trên thiết bị.
3. Xcode 26.3 được dùng thay vì 27.2 của upstream; build pass nhưng hành vi runtime trên iOS 26/27 chưa kiểm chứng.
4. IPA không ký — phải tự ký trước khi cài.
5. `LCAppDetailView` tính kích thước bundle trên background thread — chưa render trên thiết bị thật.

---

## 6. Sau khi phát hành

1. Tự ký IPA bằng certificate/provisioning của bạn, cài qua AltStore/SideStore.
2. Kiểm tra import IPA → ký → chạy app → dữ liệu container cũ.
3. Kiểm tra UI trên iPhone nhỏ ở Light/Dark (bao gồm màn hình App Details mới).
4. Nếu bật chế độ ký host app, dùng Secrets + keychain tạm (workflow đã dọn) và `codesign --verify` trước upload.
