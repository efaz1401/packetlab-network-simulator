# 05 — SQA Verification & Release Sign-Off Report (`v1.1.0-beta+2`)

**Product:** Android Packet Tracer Beta (`com.aptbeta.packettracer`)  
**Release Version:** `1.1.0-beta+2` (`versionName='1.1.0-beta'`, `versionCode=2` universal)  
**Branch:** `feat/android-packet-tracer-beta`  
**Target SDKs:** `minSdkVersion=26` (Android 8.0), `targetSdkVersion=35` (Android 15), `compileSdkVersion=36`  
**Verification Target Device:** `emulator-5554` (`Medium_Phone_API_36.1`, ABI `x86_64`)

---

## 1. Release Build Configuration & R8 Optimization

- **Pubspec Version (`apps/android_packet_tracer/pubspec.yaml`):** Bumped from `1.0.0-beta+1` to `1.1.0-beta+2` (unused `cupertino_icons` dependency removed in `2accc3f`).
- **Gradle Release Shrinking (`apps/android_packet_tracer/android/app/build.gradle.kts`):**
  - Enabled `isMinifyEnabled = true` and `isShrinkResources = true`.
  - Applied `proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")`.
- **ProGuard / R8 Keep Rules (`apps/android_packet_tracer/android/app/proguard-rules.pro`):**
  - Preserved Flutter embedding/engine (`io.flutter.**`), `file_picker` (`com.mr.flutter.plugin.filepicker.**`), `share_plus` (`dev.fluttercommunity.plus.share.**`), and `path_provider_android` JNI bindings (`com.github.dart_lang.jni.**`, `com.github.dart_lang.jni_flutter.**`).
  - Added targeted `-dontwarn` rules strictly for the 11 unused `com.google.android.play.core.*` deferred-component references inside Flutter's embedding (`SplitCompatApplication`, `splitinstall.*`, `tasks.*`).
- **Asset & DEX Shrinking Metrics (Observed on `v1.1.0-beta+2`):**
  - `MaterialIcons-Regular.otf`: tree-shaken from `1,645,184` bytes to `10,468` bytes (`99.4%` reduction).
  - `classes.dex`: R8-shrunk to `1,074,116` bytes uncompressed (`452,657` bytes compressed) in a single DEX file.
  - `dexdump.exe` verified retention of `MainActivity`, `GeneratedPluginRegistrant`, `FilePickerPlugin`, `SharePlusPlugin`, `ShareFileProvider`, `JniPlugin`, and `JniFlutterPlugin`.

---

## 2. Release Artifacts, Sizes & SHA-256 Checksums

Built cleanly from `apps/android_packet_tracer` via:
- `flutter build apk --release --split-per-abi`
- `flutter build apk --release`

| Artifact (`apps/android_packet_tracer/build/app/outputs/flutter-apk/`) | Exact Size (Bytes) | Size (MiB / CLI) | Target Budget | SHA-256 |
|---|---:|---:|---|---|
| `app-arm64-v8a-release.apk` | `19,310,962` | `18.42 MiB` (`18.4MB`) | `<= 25 MB` **PASS** (`-65.2%` vs universal) | `8A0699151BB0ECA308349CAB8665699072C9634271CB071FD73A5700C2F3A762` |
| `app-armeabi-v7a-release.apk` | `16,805,508` | `16.03 MiB` (`16.0MB`) | Compact 32-bit ARM split **PASS** | `8A74A281FA8C9080306402F2E278EDC2037A1482EBC5F0F78590DDC21C6965CA` |
| `app-x86_64-release.apk` | `20,768,785` | `19.81 MiB` (`19.8MB`) | Emulator / x86_64 split **PASS** | `BE7F807476230E673FEE3F42390C5F85014EDA6F7EF8EC13E2420D567D5BABD4` |
| `app-release.apk` (universal, 3 ABIs) | `55,519,681` | `52.95 MiB` (`52.9MB`) | Universal sideload APK **PASS** | `660FF00D9E6335D093C6D7D14D292EC1335F90A3D98094037267BA98E9EA5155` |

*Baseline comparison:* Prior unshrunk `v1.0.0-beta+1` universal `app-release.apk` was `55,335,769` bytes (`52.8MB`). Universal APK size is dominated by the three embedded native ABI bundles (`libflutter.so`, `libapp.so`, `libdartjni.so` for `arm64-v8a`, `armeabi-v7a`, and `x86_64`); `--split-per-abi` reduces primary modern-device download size to `18.42 MiB`.

---

## 3. Binary Verification (`aapt2`, `apksigner`, Live R8 Emulator Check & REA Slot)

### 3.1 `aapt2` Permissions & Badging (`build-tools\37.0.0`)
- **`aapt2 dump permissions`** (verified on `app-release.apk`, `app-arm64-v8a-release.apk`, `app-armeabi-v7a-release.apk`, `app-x86_64-release.apk`):
  - Declared/requested permissions: `com.aptbeta.packettracer.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` only.
  - **`android.permission.INTERNET`: ZERO** across all 4 release APKs.
- **`aapt2 dump badging`** (`app-release.apk`):
  - `package: name='com.aptbeta.packettracer' versionCode='2' versionName='1.1.0-beta'`
  - `minSdkVersion:'26'`
  - `targetSdkVersion:'35'`
  - `application-label:'Android Packet Tracer Beta'`
  - `launchable-activity: name='com.aptbeta.android_packet_tracer.MainActivity'`
- **`aapt2 dump badging`** (`app-arm64-v8a-release.apk`):
  - `package: name='com.aptbeta.packettracer' versionCode='2002' versionName='1.1.0-beta'`
  - `native-code: 'arm64-v8a'`

### 3.2 `apksigner verify --verbose` (`build-tools\37.0.0`)
Verified on `app-release.apk`, `app-arm64-v8a-release.apk`, `app-armeabi-v7a-release.apk`, and `app-x86_64-release.apk`:
- `Verifies`
- `Verified using v1 scheme (JAR signing): false`
- `Verified using v2 scheme (APK Signature Scheme v2): true`
- `Number of signers: 1`

### 3.3 Live Emulator R8 Startup & `uiautomator dump` (`emulator-5554`)
- Verified on the `v1.1.0-beta+2` R8 baseline (`467a542`): installed and cold-launched R8-shrunk `app-release.apk` (`versionCode=2`, `TotalTime: 2005ms` / `2939ms`) and `app-x86_64-release.apk` (`TotalTime: 1974ms`).
- `adb shell dumpsys package com.aptbeta.packettracer` confirmed `versionCode=2`, `versionName=1.1.0-beta`, `minSdk=26`, `targetSdk=35`, and zero `INTERNET` permission.
- `adb shell uiautomator dump /sdcard/uidump_idle.xml` succeeded cleanly on the idle empty workspace (`Packet Tracer Beta`, `Start a Network Lab`, `Browse Starter Labs`), and tapping `Browse Starter Labs` opened the `Starter Labs` sheet cleanly.
- `adb logcat -d *:E` and filtered `logcat` audit confirmed `libflutter.so` and `libdartjni.so` loaded cleanly with **0 `FATAL EXCEPTION`**, **0 `ANR`**, **0 `FlutterError`**, **0 `ClassNotFoundException`/`NoClassDefFoundError`**, and **0 plugin registration errors**.

### 3.4 REA Static Security & Exposure Audit (`v1.1.0-beta+2`, `bbcd808` Rebuilt APKs)
Executed live against the rebuilt `bbcd808` release APKs via `rea.inspect_apk_signature` and `rea.audit_release_exposure` (static structural/exposure inspection; cryptographic signature verification is independently confirmed by `apksigner verify --verbose` in Section 3.2):

- **`app-arm64-v8a-release.apk`** (`19,310,962` bytes, SHA-256 `8a0699151bb0eca308349cab8665699072c9634271cb071fd73a5700c2f3a762`):
  - `rea.inspect_apk_signature`: `ev_856a9916bf7f910275cd6793a1de70d47ca0e1dbd1ba53691238c773d3420fd0` (summary view `ev_69ed3f116c7a74784389c4aec37e0bd78f7d23ad121416e6fe04268d26253bc0`) — V2 `present: true`, `signers: 1`, `self_consistent: true`, `v1_only: false`, certificate SHA-256 `31f86be43652613b78f77b755f1cee9e50785968fd6fc183cabd1d9d7fe43100`.
  - `rea.audit_release_exposure`: `ev_118aea5c626a6f6a8993d80e59162cf921c8c30252dc52b0e010cdea5235554c` — `exposed: 0`, `highest_exposed_severity: null`, `no_exposure_observed_in_assessed_checks: true` (`not_observed: 2`, `not_applicable: 7`, `unknown: 3`, `not_assessed: 3`).
- **`app-release.apk` (universal)** (`55,519,681` bytes, SHA-256 `660ff00d9e6335d093c6d7d14d292ec1335f90a3d98094037267ba98e9ea5155`):
  - `rea.inspect_apk_signature`: `ev_58e80a5f4ac99aca28e62e6beb3982a819ffbbc6e6c311033e14feb07a8ef98a` (summary view `ev_510a008b469930b0eef48e81961b9a3085772ac85935bb974ae680f0141b5d0a`) — V2 `present: true`, `signers: 1`, `self_consistent: true`, `v1_only: false`, certificate SHA-256 `31f86be43652613b78f77b755f1cee9e50785968fd6fc183cabd1d9d7fe43100`.
  - `rea.audit_release_exposure`: `ev_eadbf7fe2bbd20faa3ef5288d99ee749a27e9087f254d3a37121818ae4847e25` — `exposed: 0`, `highest_exposed_severity: null`, `no_exposure_observed_in_assessed_checks: true` (`not_observed: 2`, `not_applicable: 7`, `unknown: 3`, `not_assessed: 3`).

---

## 4. Automated Test Inventory & Verification Results

### 4.1 Full Workspace Static Analysis & Automated Test Suite (`dart run tool/check.dart`)
Executed after all Final Fix Wave changes (`exit code 0`):

| Package / App | Analyzer Result | Tests Passing | Scope Covered |
|---|---|---:|---|
| `packages/sim_core` | `No issues found!` | **56 / 56** | Discrete-event engine, topology/link lights, Ethernet/802.1Q/DTP/STP/CDP, ARP/IPv4/ICMP, DHCP/Relay, DNS/TCP/HTTP (including Complex PDU `srcPort`/`dstPort`/`pduTagId` & path normalization), ACLs, Static NAT/PAT, `review_regressions_test.dart`, and `test/sqa/persistence_fuzzer_sqa_test.dart` (66+ malformed `.apt.json` payloads including Complex PDU optional field validation, 60 seeded `Random(2026)` JSON mutations, 24 `DeviceConfig.fromJson` negative maps, Complex PDU scenario round-trip, and legacy `v1.0.0-beta` schema fidelity) |
| `packages/cli_framework` | `No issues found!` | **4 / 4** | `CommandTree` shortest-prefix matching, ambiguity & `^` caret alignment, `?`/`Tab`, 2,000-line scrollback cap, `pasteLines`, whitespace/tab `helpFor`/`complete` safety |
| `packages/vendor_cisco` | `No issues found!` | **39 / 39** | 7 device templates, Cisco IOS core/switching/VLAN/trunk/RoAS, RIPv2, OSPF, AD failover, DHCP/DNS/Telnet, ACLs, Static NAT/PAT, Port Security/DHCP Relay/Output Pipes, SSHv2/Complex PDU (including HTTP Complex PDU port/tag/path normalization), and `test/sqa/cli_fuzzer_sqa_test.dart` (500+ adversarial IOS commands across all modes, 200+ `tabComplete`/`contextHelp` calls, auth fuzzing, 140+ `HostCliSession` fuzz inputs) |
| `apps/android_packet_tracer` | `No issues found!` (`5.2s`) | **75 / 75** | Canvas/wiring, PC Desktop/Web Browser/Telnet-SSH, Config/Tables sheets, Simulation controls/Events/PDU Inspector, Storage/Autosave (Complex PDU full-field, custom-IP & legacy scenario persistence, `saveWithPicker`), Starter Labs 01–07 end-to-end verification, Layout/Perf hardening (`Version 1.1.0-beta` About dialog), plus SQA suites below |
| **Workspace Total** | **0 issues** | **174 / 174** | **`==> ALL CHECKS PASSED`** |

### 4.2 Dedicated SQA Suites Inventory (Loops 1–4)
- **Layout Geometry SQA (`apps/android_packet_tracer/test/sqa/layout_geometry_sqa_test.dart`, 16 tests):** Zero FAB/SimulationBar/ActionPill/ScenarioDock/SnackBar overlaps in portrait (`360×800`) and landscape (`800×360`), `44dp` landscape `AppBar`, `1.4×` text scaling, status-bar safe-area checks, onboarding CTA, dirty-lab guards (`New Lab`, `Starter Labs`, and `Open .apt.json`), `_saveLabDialog` SAF `saveWithPicker` integration & cancel behavior, `WorkspaceListSheet`, theme toggle, `Telnet / SSH Client` + RS-232 dialog, and `58dp` `EventListDrawer` Time column gap.
- **Accessibility, Font-Scaling & Dark-Mode SQA (`apps/android_packet_tracer/test/sqa/a11y_and_scaling_sqa_test.dart`, 4 matrix/semantics tests):** Verifies all 12 major screens and all 5 `PcDesktopSheet` subviews across `1.0×`, `1.3×`, `1.5×`, and `2.0×` font scaling × Light/Dark × Portrait/Landscape with 0 overflows, plus `labeledTapTargetGuideline`, `textContrastGuideline`, `androidTapTargetGuideline`, and `>= 48dp` tap targets.
- **Performance & Ring-Buffer SQA (`apps/android_packet_tracer/test/sqa/performance_budget_sqa_test.dart`, 3 tests):** Idle empty workspace `<= 1` Scaffold build over `1,000ms` (`0` controller notifications, `0.0s` clock); 50-device multi-protocol OSPF + STP + ICMP ping stress benchmark under `< 500ms`; `1,600`-event burst capped cleanly at `1,000`-event ring buffer (`bufferFull == true`, FIFO retention).
- **Fuzzing & Negative-Input SQA (`cli_fuzzer_sqa_test.dart` + `persistence_fuzzer_sqa_test.dart`):** Deterministic `Random(2026)` IOS/Host CLI fuzzing + `.apt.json` malformed/mutation fuzzing + `v1.0.0-beta` legacy schema backward compatibility.

### 4.3 Real Android Emulator E2E, Airplane Mode & Monkey Soak (Task 4.3, `2accc3f`)
Executed on `emulator-5554` (`Medium_Phone_API_36.1`) against `apps/android_packet_tracer/integration_test/app_e2e_test.dart`:
- **Online Emulator E2E:** `flutter test integration_test/app_e2e_test.dart -d emulator-5554` → **`00:29 +1: All tests passed!`** (cold onboarding, Lab 05 auto-fit + `+30s` STP `Altn BLK` + Web Browser `HTTP 200`, Simulation `Simple PDU` + `Events` + `PduInspectorSheet` `Challenge Me`, Lab 06 NAT/PAT & Extended ACL CLI, Lab 07 Port Security & `show ip ssh`, dirty `New Lab` Cancel/Discard reset).
- **Offline Airplane Mode E2E:** `adb shell cmd connectivity airplane-mode enable` → `flutter test integration_test/app_e2e_test.dart -d emulator-5554` → **`00:34 +1: All tests passed!`** (`airplane-mode` restored to `disabled` afterward).
- **`adb monkey` Stability Soak (1,000 Events):** `adb shell monkey -p com.aptbeta.packettracer -s 42 --throttle 40 --pct-syskeys 0 -v 1000` → `Events injected: 1000`, `Dropped: keys=0 pointers=0 trackballs=0 flips=0 rotations=0`, `// Monkey finished` (Exit code `0`), **0 `FATAL EXCEPTION`**, **0 `ANR`**, **0 `FlutterError`/`Unhandled Exception`** in `logcat -d *:E`.

---

## 5. Closed-Loop Visual Verification Summary (Loops 1–4)

- **Loop 1 Closed-Loop Visual Gate (`3674a84`, `Medium_Phone_API_36.1`):** **PASSED** — `12/12` major screens visually verified on emulator; `adb shell uiautomator dump` idle-state PASS confirming 20Hz idle rebuild elimination; `0` P0/P1 defects (1 minor `EventListDrawer` Time column spacing note fixed in Loop 4 Task 4.1).
- **Loop 2 Closed-Loop Visual Gate (`1b991a3`, `Medium_Phone_API_36.1`):** **PASSED** — verified host STP/CDP/DTP suppression (`Events (2)` only between `SW0-Root <-> SW1`, 0 envelopes on `PC0`/`Web-DNS`) and live DNS + HTTP `200 OK` rendering in Lab 05.
- **Loop 3 Closed-Loop Visual Gate (`dbb92fa`, `Medium_Phone_API_36.1`):** **PASSED** — verified all 7 Starter Labs, Lab 06 NAT/PAT + ACLs, Scenario PDU Dock, Complex PDU Creator, Lab 07 Port Security + SSH, and PC Desktop `Telnet / SSH Client` with `0` P0/P1 defects.
- **Loop 4 Verification (`2accc3f` + `v1.1.0-beta+2` R8):** Online + Airplane Mode Android E2E pass, 1,000-event Monkey soak pass, and R8-shrunk release APK cold launch + `uiautomator dump` pass on `emulator-5554` (`0` crashes/errors).

---

## 6. Clean-Room & Offline Compliance Checklist

- [x] **Zero `INTERNET` Permission:** Absent from `apps/android_packet_tracer/android/app/src/main/AndroidManifest.xml` and verified absent from all 4 release APKs via `aapt2 dump permissions`.
- [x] **Zero Network / Telemetry Dependencies:** `sim_core`, `cli_framework`, and `vendor_cisco` depend only on `collection` and local workspace packages; `android_packet_tracer` uses only local plugins (`file_picker`, `share_plus`, `path_provider`).
- [x] **100% Offline Simulation Proof:** Full Android E2E suite passes under `adb shell cmd connectivity airplane-mode enable`.
- [x] **Clean-Room Educational Notice & Version Metadata:** Present in `apps/android_packet_tracer/lib/app/about_dialog.dart` (`Version 1.1.0-beta`, `Independent clean-room educational network simulator; not affiliated with Cisco Systems, Inc.`, updated protocol summary including `IEEE 802.3/LLC/SNAP`, `IPv4 ACLs`, `Static NAT & PAT`, `Port Security`, `DHCP Relay`, and `SSHv2`).
- [x] **Signing & Artifact Hygiene:** `.gitignore` excludes `**/android/key.properties`, `**/*.jks`, `**/*.keystore`, and `build/`; no keystores or build binaries are tracked in git.

---

## 7. Release Sign-Off Status

- **Automated, Visual & R8 Build Checks:** **PASS** (`174/174` tests, `0` analyzer issues, Loops 1–3 visual emulator gates passed, Online + Airplane Mode Android E2E passed, 1,000-event Monkey soak passed with 0 crashes/ANRs, `18.42 MiB` `arm64-v8a` APK, valid V2 signature, zero `INTERNET` permission, R8 startup & `uiautomator dump` verified on baseline `467a542`, live REA signature & release-exposure checks passed with `0` exposures on rebuilt `bbcd808` APKs).
- **Status:** **SIGNED OFF — READY FOR BRANCH INTEGRATION (`v1.1.0-beta+2`)** pending user selection in `finishing-a-development-branch`.
