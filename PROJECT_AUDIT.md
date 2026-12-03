# PROJECT_AUDIT.md — LiveContainer Custom Fork

> Tài liệu kiểm toán giai đoạn 1. Mọi phân tích dưới đây dựa trên mã nguồn thực tế,
> không suy đoán. Mọi tham chiếu `đường_dẫn:dòng` là của baseline upstream.

## 1. Nguồn gốc & trạng thái fork

| Mục | Giá trị |
|---|---|
| Upstream | https://github.com/khanhduytran0/LiveContainer |
| Baseline commit | `f7965ef83fe281f008de180c2ac4a90f093451f9` (2026-11-27, "Fix Launch App Intent open-url parameter handling") |
| Nhánh upstream đã fetch | `upstream/main` (git remote trong repo này) |
| License | **GNU Affero General Public License v3.0** (`LICENSE`) — giữ nguyên, kèm attribution |
| Tác giả/upstream | Duy Tran / LiveContainer contributors; ZSign bởi zhlynn (bản Feather/khcrysalis); SwiftUI bởi @hugeBlack (xem `README.md:199-213`) |
| Ngôn ngữ | Objective-C (core/loader), C, C++ (ZSign), Swift 5/6 (UI), shell/Python (CI) |
| Xcode tối thiểu | Xcode 16+ (pbxproj `objectVersion = 73`, `baseConfigurationReferenceAnchor`, Swift 6 target); CI upstream dùng **Xcode 27.2** |
| iOS hỗ trợ | iOS/iPadOS 15.0+ (extensions 16.0+); multitasking 16.0+ |
| SPM / CocoaPods | **Không dùng**. Dependency là OpenSSL 3.6.5000 xcframework tải về lúc build + submodules `litehook` (fishhook là entry cũ, không có gitlink) |

Fork này **không viết lạicore**. Các file cốt lõi được giữ nguyên byte-for-byte so với baseline; UI mới kết nối qua các seam đã tồn tại.

---

## 2. Kiến trúc hiện tại

### 2.1 Entry point & luồng khởi động

```
main.c:9 LiveContainerMainC
  → dlopen LiveContainerShared.framework → LiveContainerMain (LCBootstrap.m:749)
  → nếu có app được chọn: invokeAppMain() (LCBootstrap.m:332)  → guest app
  → nếu không: dlopen LiveContainerSwiftUI.framework → dlsym("main") (LCBootstrap.m:934-959)
       → @main LiveContainerSwiftUIApp (App/LiveContainerSwiftUIApp.swift:9)
       → WindowGroup(root: LCTabView) + env SharedModel & LCAppSortManager (:114-130)
```

`OTHER_LDFLAGS = -e _LiveContainerMainC` (`project.pbxproj:1599-1602,1647-1650`) là bắt buộc. Không đổi framework name `LiveContainerSwiftUI`, symbol `main`, hay bridging header.

### 2.2 Các target Xcode (10 targets, Debug/Release)

| Target | Product | Vai trò |
|---|---|---|
| `LiveContainer` | `LiveContainer.app` | Main executable (chỉ `main.c`), nhúng 7 framework/dylib + 3 appex |
| `LiveContainerShared` | framework | **Core**: LCBootstrap, LCMachOUtils, LCSharedUtils, utils, Tweaks/, LivePlugInSupport/ |
| `LiveContainerSwiftUI` | framework | Toàn bộ UI SwiftUI + Models + Utilities + MultitaskSupport (filesystem-synchronized) |
| `ZSign` | `ZSign.dylib` | Signing engine, build ad-hoc, **dlopen lúc runtime** |
| `TweakLoader` | `TweakLoader.dylib` | Inject CydiaSubstrate + tweak, nhúng vào mọi guest app |
| `TestJITLess` | `TestJITLess.dylib` | Fixture kiểm tra JIT-less signing |
| `LiveProcess` | appex | Host extension cho guest launch / multitask |
| `SideStoreSupport` | framework | Tích hợp SideStore |
| `LaunchAppExtension` | appex | App Intents ("Launch App", open URL) |
| `ShareExtension` | appex | "Open in LiveContainer" |

Bundle ID Release: `com.kdt.livecontainer` (+ `.LiveProcess/.ShareExtension/.LaunchAppExtension`), Debug có suffix `.<TEAM ID>`. Không đổi.

---

## 3. Các module quan trọng & luồng dữ liệu

### 3.1 IPA Import
- UI: `Views/AppList/LCAppListView.swift:221-223` (toolbar) → `:298-302` (`betterFileImporter`, `ViewExtensions.swift:86-131`) → `:574-584` `startInstallApp` → `:586-588` `decompress()` → `Utilities/unarchive.m:29-111` (libarchive) → `:612-626` tìm `*.app`, `LCAppInfo(bundlePath:)` → `:630-631` đích `Documents/Applications/<bundle-id>.app` (hoặc app-group cho shared) → `:687-689` move + set `relativeBundlePath` → `:700-711` `patchExecAndSignIfNeed` → `:723-729` copy config, `installationDate` → `:743-751` đăng ký vào `SharedModel.apps` + URL schemes.
- Entry khác: URL/`itms-services` (`:758-946`), Share Extension (`livecontainer://install?url=…`), `InstallAppNotification` (`Shared.swift:303-305`).

### 3.2 Signing / Certificate / Provisioning / Entitlements
- API công khai duy nhất: `ZSign/zsigner.h:10-18` (`+signWithAppPath:…`, `+signMachOPathArr:…`, `+adhocSignMachOAtPath:…`, `+getTeamIdWithCert:…`, `+checkCert:…`). Load bằng `dlopen("@executable_path/Frameworks/ZSign.dylib")` tại `LCUtils.m:95-113`, gọi qua `NSClassFromString(@"ZSigner")` — **không link compile-time**, thay đổi signature là crash runtime.
- Facade Swift/ObjC: `LCUtils.h:29-38` / `LCUtils.m:131-185,261-294,296-450`.
- Orchestration: `LCAppInfo.m:296-417` `patchExecAndSignIfNeed` → `LCAppModel.swift:417-472` `signApp` → `LCUtilsExtensions.swift:13-89` `signTweaks`.
- Chứng chỉ: P12 bytes lưu trong app-group UserDefaults `LCCertificateData` / `LCCertificatePassword` / `LCCertificateUpdateDate` (`LCSettingsView.swift:552-639`, `LCUtils.m:26-38`); fallback keychain SideStore `com.kdt.livecontainer` account `signingCertificate*` (`LCSettingsView.swift:588-639`).
- **Provisioning profile KHÔNG được áp dụng khi ký guest app**: mọi signing dùng `ZSignAsset::InitSimple(p12, pass, prov=nil, entitlements="")` (`ZSign/zsign.mm:189-285`, `ZSign/openssl.cpp:762-895`). `ZSignAsset::Init` với `strProvFile/strEntitleFile` (`openssl.cpp:596`) là code CLI upstream, **không bao giờ được gọi** từ app. Guest app vốn rely vào cert của host.
- **Entitlements**: luồng ký thường **không emit** entitlement/DER slot (`signing.cpp:236-238`, `:253-255`); chỉ luồng export IPA (multi-LC) đọc entitlements của chính host, sửa team-id/app-group/application-identifier (`LCUtils.m:349-404`) rồi `adhocSignMachOAtPath` (`zsign.mm:287`). Không được "cải thiện" luồng thường bằng cách thêm entitlements — sẽ vô hiệu hóa mọi chữ ký hiện có.
- Entitlements build-time: `entitlements.xml`, `entitlements.catalyst.xml`, `*.entitlements` của các appex (128 keychain access groups, app groups, `get-task-allow`).

### 3.3 Bundle ID
- Nguồn: `Info.plist` của guest (`CFBundleIdentifier`, đọc `LCAppInfo.m:77-136`); override tuỳ chọn `doUseLCBundleId`, lưu `LCOrignalBundleIdentifier` (`LCAppInfo.m:607-626`). Host lấy từ `xcconfigs/Global.xcconfig:8-16`.

### 3.4 Cài đặt & dữ liệu trên disk
- `LCPath` (`Shared.swift:14-53`): `Documents/Applications`, `Documents/Data/Application`, `Documents/Data/AppGroup`, `Documents/Tweaks`, và các biến thể app-group `<group>/LiveContainer/...`.
- Mỗi app: `<app>.app/Info.plist` + `<app>.app/LCAppInfo.plist` (binary plist; ~45 keys, xem `LCAppInfo.m:13-868`). **Không có registry trung ương** — "đã cài" = thư mục `*.app` chứa `LCAppInfo.plist` (`LiveContainerSwiftUIApp.swift:20-63`).
- Container: `<Data>/<folderName>/LCContainerInfo.plist` (`LCContainer.swift:42-67,134-157`); lock `containerLock.plist` (`LCSharedUtils.m:213-293`).
- Migration cũ: `LCDataUUID` → `LCContainers` (`LCContainer.swift:192-200`), patch revision hiện tại = 7 (`LCAppInfo.m:311-363`).

### 3.5 Mach-O Loader / JIT
- Patch guest: `__PAGEZERO` → `vmaddr 0xFFFFC000`, `MH_EXECUTE`→`MH_DYLIB`, inject `TweakLoader.dylib` (`LCMachOUtils.m:133,198-209`; README `:150-182`).
- Launch: `LCBootstrap.m:332-737` — JIT wait (`:337-351`), resolve bundle/container, symlink HOME/tmp/Inbox, hooks (`DyldHooksInit` `:609-610`), `dlopen_nolock`, tìm `LC_MAIN`, nhảy entry (`:718-736`).
- JIT detection: `checkJITEnabled()` là **static** trong `LCBootstrap.m:85-102` (csops `CS_DEBUGGED`), **không exposed** ra UI. UI chỉ biết cấu hình `uiIsJITNeeded` (`LCAppInfo.m:462-468`, force YES cho 32-bit), `LCIgnoreJITOnLaunch`, và kết quả `askForJIT` thực tế bị bỏ qua. **Không có JIT state realtime, không có launch log** — chỉ có `lastLaunched`, `installationDate` trong `LCAppInfo.plist`.

### 3.6 Container & Storage
- `LCContainer.swift` (fields, paths, `LCContainerInfo.plist`), `LCStorageManagementModel.swift:41-155` (đọc size breakdown, read-only).
- Thao tác mutating nằm ở `LCContainerView.swift:237-312` (rename, open folder, remove, unbind, keychain, delete data) và `LCDataManagementView.swift` (dọn dẹp/move). **Không có backup/restore guest data API** trong upstream.

### 3.7 UI hiện tại
- `LCTabView.swift:25-51`: 4 tab Sources / Apps / Tweaks / Settings (mỗi tab tự NavigationView). Deep link qua `SharedModel.selectedTab/deepLink` (`:117-146`). Error/crash sheet `:52-96`. 6 tác vụ `.task` lúc launch `:97-104` phải giữ.
- `LCAppListView.swift`: ScrollView + LazyVStack các `LCAppBanner` UIKit (88pt), search debounce 0.2s, sort manager, toolbar install/sort, context menu, JIT modal, web view. **Không phải List/Grid SwiftUI thuần**.
- Localization: `Resources/Localizable.xcstrings` (339 keys), dùng `.loc` → `NSLocalizedString` (`Shared.swift:165-180`). Thêm key mới an toàn.
- Style: color assets `AccentColor`, `AppBannerBG` (any/dark), `ViewExtensions.swift` modifiers; đã có dark mode hệ thống; có `.glassEffect` iOS 26 ở `LCWebView.swift:361-373`.

---

## 4. Tệp tuyệt đối không được chỉnh sửa (PROTECTED CORE)

Danh sách này được dùng làm baseline hash (xem `CORE_BASELINE.sha256`). Chỉ chỉnh sửa khi có phê duyệt riêng, kèm giải thích phạm vi + plan test.

**Signing (cao nhất):** toàn bộ `ZSign/**` — `signing.cpp/.h`, `zsign.mm`, `zsigner.h`, `macho.cpp/.h`, `archo.cpp/.h`, `openssl.cpp/.h`, `Utils.*`, `common/**`.

**Bridge/Orchestration:** `LiveContainerSwiftUI/Utilities/LCUtils.h/.m`, `LCUtilsExtensions.swift`, `LiveContainerSwiftUI/Models/LCAppInfo.h/.m`, `LCAppModel.swift`, `LiveContainer/LCMachOUtils.h/.m`, `LCSharedUtils.h/.m`, `LCBootstrap.m`, `main.c`, `utils.h/.m`, `dyld_bypass_validation.*`, `LiveContainer/Tweaks/**`.

**Loader/tweak/process:** `TweakLoader/**`, `LiveProcess/**`, `LaunchAppExtension/**`, `SideStoreSupport/**`, `litehook/**`, `TestJITLess/**`.

**Persistence schema:** `LiveContainerSwiftUI/Models/LCContainer.swift`, `Utilities/unarchive.m`, `Utilities/Shared.swift` (LCPath + SharedModel).

**Build/entitlement:** `entitlements.xml`, `entitlements.catalyst.xml`, mọi `*.entitlements`, `LiveContainer.xcodeproj/project.pbxproj`, `xcconfigs/**`, `LiveContainer/Info.plist`.

**UI wiring chạm core (chỉ đổi `body`, giữ methods/protocol):**
`Views/AppList/LCAppListView.swift` (install/sign/deeplink), `LCAppBanner/**`, `Views/LCTweaksView.swift` (ký tweak), `Views/LCTabView.swift` (error/team checks), `Views/Settings/LCSettingsView.swift` (cert import/export), `Views/Settings/LCJITLessDiagnoseView.swift`, `Views/AppList/AppSettings/LCAppSettingsView.swift` (force resign), `Views/LCTabView.swift`, `App/AppDelegate.swift`, `App/LiveContainerSwiftUIApp.swift`, `Utilities/ViewExtensions.swift` (UIKit bridges), `MultitaskSupport/**`.

---

## 5. Điểm mở rộng an toàn (seam cho UI mới)

1. `SharedModel` (`Shared.swift:55-103`) — source of truth `apps/hiddenApps/arm32EmuApps/selectedTab/deepLink/…`; inject qua `.environmentObject` như hiện tại.
2. `LCAppSortManager` — thay đổi picker UI, giữ singleton.
3. `LCAppModel` — đọc `ui*` computed/binding (không assign từ read-only view), gọi `runApp()`, `forceResign()`, `toggleHidden()`.
4. Helper alert hiện có: `AlertHelper/YesNoHelper/InputHelper` (`Shared.swift:110-152`), `.downloadAlert`, `.textFieldAlert`.
5. Có thể **thêm file SwiftUI mới** (được target filesystem-synchronized tự động nhận) làm shell/list/detail/settings mới; giữ lại file cũ làm adapter nếu cần gọi API core. Không cần sửa pbxproj khi chỉ thêm file vào `LiveContainerSwiftUI/`.
6. Localization: thêm key `en` trong `Resources/Localizable.xcstrings` (`extractionState: "manual"`).
7. Tính năng mới nên là **service read-only** đọc trực tiếp file plist/ Info.plist (IPA workshop, diagnostics) — không gọi sửa ZSign.

---

## 6. Rủi ro khi đổi UI/cấu trúc

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| Đổi `ZSigner` ABI (dlopen runtime) | Critical | Không đụng `ZSign/**`, `LCUtils.m` |
| Thêm entitlements/profile vào signing thường | Critical | Giữ `InitSimple` không entitlements; chỉ diagnostics read-only |
| Đổi bundle id / app group / team suffix | Critical | Không đụng `xcconfigs/**`, entitlements, pbxproj |
| Mất env `SharedModel`/`SceneDelegate`/sort manager | High | Root view mới phải inject đúng như `LiveContainerSwiftUIApp.swift:118-119` |
| Mất 6 check trong `LCTabView.task` | High | Giữ nguyên (error, crash, team-id, bundle id, get-task-allow, bookmark) |
| Mất installer/deeplink/notification handling | High | Giữ methods của `LCAppListView`, chỉ đổi `body` |
| Đụng `LCAppInfo.plist`/`LCContainerInfo.plist` schema | High | Đọc-only; mọi ghi đi qua setter cũ |
| Hiển thị số liệu JIT/RAM/CPU không có API | Medium | Hiển thị "không khả dụng" nếu không đo được (theo yêu cầu) |
| UI nặng trên main thread (icon, IPA metadata) | Medium | DispatchQueue.background + cache; giữ list cũ lazy |
| Build CI thiếu OpenSSL/submodule | Medium | `prepare_dependencies.sh` + checkout `submodules: recursive` |

---

## 7. Cách build dự án gốc (upstream)

```bash
# 1. Dependencies
sh .github/prepare_dependencies.sh
# → tải OpenSSL 3.6.5000 xcframework vào Dependencies/OpenSSL.xcframework

# 2. Submodules
git submodule update --init --recursive   # litehook

# 3. Xcode (local, signing thường)
# Mở LiveContainer.xcodeproj, sửa DEVELOPMENT_TEAM[config=Debug] trong xcconfigs/Global.xcconfig,
# chọn scheme LiveContainer, device generic iOS, Build/Archive.

# 4. CI shape (upstream .github/workflows/build.yml)
xcodebuild archive -archivePath archive -scheme LiveContainer \
  -project LiveContainer.xcodeproj -sdk iphoneos -arch arm64 -configuration Release
sh .github/build_github.sh     # dylibify SideStore, ldid ad-hoc sign, zip 2 IPA
```

Version phát hành lấy từ `LiveContainer/Info.plist` (`CFBundleShortVersionString`/`CFBundleVersion` = **3.8.14**), **không phải** `MARKETING_VERSION` (3.3.55, stale). CI upstream dùng runner `xcode-27` + Xcode 27.2, ad-hoc signing (`ldid`), không secrets.

---

## 8. Kết luận Giai đoạn 1

- Đã hiểu luồng import → patch/sign → launch → container; đã map API contract và dữ liệu on-disk.
- Chưa sửa file core nào. Chưa đại tu UI. Chưa thêm tính năng.
- Giai đoạn 2 sẽ: (a) lưu hash baseline các file PROTECTED, (b) xác nhận repo build được shape đúng, (c) chỉ sau đó mới thêm UI/service layer mới.
