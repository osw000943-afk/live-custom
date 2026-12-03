# TEST_REPORT.md — LiveContainer Custom Fork

Trạng thái tính đến commit hiện tại. Phân loại theo đúng yêu cầu: **đã kiểm thử**, **build nhưng chưa test thiết bị**, **không thể kiểm thử**, **chưa triển khai**. Không tự nhận đã chạy trên iPhone khi chưa từng chạy.

---

## 1. Đã kiểm thử thành công (trong môi trường này)

| Hạng mục | Phương pháp | Kết quả |
|---|---|---|
| Audit upstream | Clone `f7965ef`, đọc README/LICENSE/pbxproj/xcconfig, 4 agent phân tích signing / loader / UI / CI, đối chiếu trực tiếp file nguồn | Pass |
| Toàn vẹn core sau mọi thay đổi | `sha256sum -c CORE_BASELINE.sha256` (120 file PROTECTED) | **Pass — 120/120 khớp baseline** |
| Cú pháp tất cả file Swift mới/sửa | Đếm cân bằng ngoặc `{ }` sau loại bỏ string/comment (14 file) | Pass (delta = 0 cho mọi file) |
| Cấu trúc JSON dự án | `json.load` cho `Localizable.xcstrings`, `apps.json`, `apps_nightly.json`, `apps_ss_lc.json` | Pass |
| Cấu trúc workflow CI | `yaml.safe_load('.github/workflows/build.yml')` | Pass — 2 job `build`, `release`; 3 trigger |
| API tồn tại | Đối chiếu các API được gọi (`LCUtils.validateCertificate…`, `LCUtils.certificateData`, `LCP12CertHelper`, `getExecutableEntitlementXML`, `checkCodeSignature`, `LCContainer`, `LCAppStorageItem`, `extract`, `iconIsDarkIcon`) với header/định nghĩa trong repo | Pass |
| Phạm vi thay đổi | So sánh diff với clone upstream: chỉ `LCTabView.swift`, `LCAppListView.swift`, `README.md`, `.github/workflows/build.yml` bị sửa; phần còn lại là file mới | Pass |

**Lưu ý:** các kiểm tra tĩnh ở trên **không phải** biên dịch và không chứng minh ứng dụng chạy được.

---

## 2. Đã build nhưng chưa kiểm thử trên thiết bị

**Không có.** Môi trường phát triển là Linux, không có `xcodebuild`, không có Xcode, không có simulator, không có thiết bị iOS. Do đó **không có IPA artifact nào được tạo ra ở đây** và không có dòng nào ở mục này.

---

## 3. Chưa thể kiểm thử do thiếu môi trường / thiết bị

| Hạng mục | Lý do |
|---|---|
| Compile toàn bộ project (`xcodebuild archive`) | Không có macOS/Xcode trong môi trường này |
| GitHub Actions workflow end-to-end | Chưa push nhánh/tag để chạy runner; chưa có secrets ký host app |
| Import IPA thật → patch → sign → cài đặt | Cần thiết bị iOS + certificate/provisioning hợp lệ |
| Luồng ký IPA (ZSign, OCSP, certificate) | Cần certificate thật và mạng từ thiết bị; core được giữ nguyên nên kỳ vọng hành vi như upstream, nhưng **chưa xác nhận** |
| Khởi chạy guest app, JIT, multitask | Cần JIT enabler + thiết bị; `checkJITEnabled()` là static trong loader, không exposed |
| Tương thích dữ liệu container cũ | Cần cài đặt cũ trên thiết bị để kiểm tra migration `LCDataUUID` → `LCContainers` |
| UI iPhone màn hình nhỏ, Dark/Light Mode | Cần simulator/thiết bị để render và kiểm tra layout |
| IPA Workshop trên IPA thật | Chạy được về mặt code nhưng chưa có file IPA mẫu để chạy trên thiết bị |
| Backup/Restore trên dữ liệu thật | Chưa chạy; restore chỉ đổi UI settings sau khi verify SHA-256 |

---

## 4. Tính năng chưa triển khai (không đánh dấu hoàn thành)

| Tính năng | Trạng thái |
|---|---|
| Backup/Restore **dữ liệu guest app** | Không triển khai. Chỉ backup metadata/settings; không sao chép container. Lý do: upstream không có API export an toàn và yêu cầu migration riêng. |
| Remote AI provider (API bên ngoài) | Chỉ có `LCAIProvider` protocol + provider heuristics on-device. Không nhúng endpoint/key; provider từ xa chưa viết. |
| JIT realtime / CPU / RAM / crash log history | Hiển thị "Not available on iOS". Không tạo số liệu giả. |
| Lịch sử khởi chạy đầy đủ | Chỉ dùng `lastLaunched` / `installationDate` có sẵn; upstream không lưu log. |
| Sửa binary / đổi chữ ký trong IPA Workshop | Không làm — công cụ chỉ đọc. |
| Localization cho chuỗi UI mới | Chưa thêm key `.xcstrings` cho label mới (hiện tiếng Anh). Không ảnh hưởng chuỗi của upstream. |
| Thay thế signing engine / loader | Không làm và sẽ không làm trong fork này. |

---

## 5. Rủi ro đã biết trước khi build thật

1. UI mới nằm trong target `LiveContainerSwiftUI` (filesystem-synchronized) nên tự động được biên dịch; tuy nhiên **chưa có build nào xác nhận**. Nếu có lỗi compile, khả năng cao nằm ở các API ObjC→Swift bridge (nullability/throws) trong `LCSigningDiagnosticsView.swift`.
2. `LCAppListView` và `LCTabView` giữ `legacyBody` (code cũ) cạnh `modernBody` — an toàn khi rollback nhưng làm tăng dung lượng source; không ảnh hưởng runtime vì `body` đã trỏ tới `modernBody`.
3. Tool hub trình bày Tweaks/Sources/JIT Diagnostics trong `sheet` thay vì tab; deep link `.sources`/`.tweaks` được ánh xạ sang tab Tools rồi mở sheet tương ứng. Cần kiểm tra trên thiết bị.
4. Workflow dùng `macos-15` + Xcode 16.4 (tương thích `objectVersion 73`); upstream dùng runner `xcode-27` + Xcode 27.2. Nếu repo yêu cầu SDK iOS 26+, phải đổi `xcode-version` — **chưa đánh giá** trên runner thật.
5. Chế độ unsigned dùng `ldid -S""` như upstream; chữ ký cuối cùng do AltStore/SideStore áp lúc cài. Đây là ký **host app**, khác với việc ký IPA bên trong LiveContainer.

---

## 6. Khuyến nghị trước khi phát hành

1. Chạy workflow trên GitHub (push `main`), đọc build log và artifact, sửa lỗi compile nếu có.
2. Cài IPA artifact bằng AltStore/SideStore, kiểm tra import IPA → ký → chạy app → container cũ.
3. Kiểm tra UI trên iPhone nhỏ ở cả Light/Dark và xoay màn hình.
4. Chỉ tạo tag `vX.Y.Z` khi các bước 1–3 pass; release sẽ tự động đính IPA + changelog + build report.
5. Nếu bật ký host app bằng secrets, dùng keychain tạm (workflow đã có bước dọn) và xác minh `codesign --verify` trước khi upload.
