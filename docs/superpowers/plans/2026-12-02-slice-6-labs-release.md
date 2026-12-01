# Slice 6: Starter Labs, Mobile Hardening & Signed Release APK Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver **Android Packet Tracer Beta `1.0.0-beta`** with 5 reproducibly generated & verified starter labs with in-app instructions, phone/landscape layout & stress hardening, a clean-room About dialog, properly configured local Android release signing, a verified release APK, and a 5-minute course presentation demo script.

**Architecture:** Adds a Dart generator (`tool/generate_labs.dart`) that constructs all 5 bundled `.apt.json` labs via real Cisco IOS CLI scripts so they are guaranteed valid, adds `StarterLabsSheet` + `AboutDialog`, hardens narrow-phone (`360×800`) and landscape layouts, configures `.gitignore`d keystore signing in `build.gradle.kts`, and produces `app-release.apk`.

**Tech Stack:** Flutter `3.44.9`, Dart `3.12.2`, Android Gradle Kotlin DSL, `keytool`.

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md) & [Master Plan](2026-12-02-android-packet-tracer-beta-master.md)

## Global Constraints

- Keystore files (`*.jks`, `android/key.properties`) MUST be listed in `.gitignore` and never committed.
- Zero `INTERNET` permission in `apps/android_packet_tracer/android/app/src/main/AndroidManifest.xml`.
- Clean-room educational disclaimer clearly visible in About dialog.

## Review Focus

1. **Every bundled starter lab decodes cleanly and passes end-to-end connectivity.** *(Pinned by Task 1 `all_five_starter_labs_load_and_pass_connectivity`)*
2. **Zero RenderFlex overflow on narrow `360×800` portrait and `800×360` landscape phones.** *(Pinned by Task 2 `all_major_sheets_render_without_overflow_in_portrait_and_landscape`)*
3. **20-device topology runs 100 realtime ticks within 250 ms without OOM or UI hitch.** *(Pinned by Task 2 `twenty_device_topology_ticks_under_250ms`)*
4. **Release APK strips debug flags, contains zero `INTERNET` permission, and installs cleanly.** *(Pinned by Task 3 verification step using `apkanalyzer` / `aapt2` + `adb install`)*
5. **Keystore secrets never leak into git status.** *(Pinned by Task 3 `git status` & `.gitignore` check)*

---

### Task 1: `tool/generate_labs.dart` & 5 Verified Bundled Starter Labs with Instructions

**Files:**
- Create: `tool/generate_labs.dart`
- Create: `apps/android_packet_tracer/assets/labs/01_basic_lan.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/02_static_routing.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/03_router_on_a_stick.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/04_ospf_and_dhcp.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/05_stp_and_web_dns.apt.json`
- Create: `apps/android_packet_tracer/lib/labs/starter_labs_sheet.dart`
- Modify: `apps/android_packet_tracer/pubspec.yaml` (register `assets/labs/`)
- Modify: `apps/android_packet_tracer/lib/main.dart` (add Starter Labs menu & in-app Instructions banner)
- Test: `apps/android_packet_tracer/test/labs/starter_labs_test.dart`

**Interfaces:**
- Consumes: `CiscoLab`, `AptJsonSerializer`, `AptDocument(instructions)`, `WorkspaceController`, `LabStorageService`.
- Produces: 5 verified `.apt.json` starter labs + `StarterLabsSheet` UI picker + collapsible lab instructions card.

- [ ] **Step 1: Write `tool/generate_labs.dart` and generate all 5 `.apt.json` lab assets**
  Each lab includes canvas subnet notes (`CanvasNote`), `wr`-saved Cisco `startupConfig`, and concise step-by-step `instructions`:
  1. `01_basic_lan.apt.json` (2 PCs + Catalyst 2960 Switch)
  2. `02_static_routing.apt.json` (2 PCs + 2×Cisco 1941 over Serial DCE/DTE + static routes)
  3. `03_router_on_a_stick.apt.json` (VLAN 10 & 20 + Catalyst 2960 trunk + Cisco 1941 sub-interfaces)
  4. `04_ospf_and_dhcp.apt.json` (2×Cisco 1941 OSPF Area 0 + Router DHCP pool + PCs)
  5. `05_stp_and_web_dns.apt.json` (2×Catalyst 2960 redundant STP loop + PC + Server-PT DNS/HTTP)
  Run: `dart run tool/generate_labs.dart`

- [ ] **Step 2: Write failing test in `apps/android_packet_tracer/test/labs/starter_labs_test.dart`**

```dart
import 'dart:io';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('all_five_starter_labs_load_and_pass_connectivity', () {
    final checks = <(String, String, String)>[
      ('assets/labs/01_basic_lan.apt.json', 'pc0', '192.168.1.11'),
      ('assets/labs/02_static_routing.apt.json', 'pc0', '10.0.2.10'),
      ('assets/labs/03_router_on_a_stick.apt.json', 'pc1', '10.0.20.10'),
      ('assets/labs/04_ospf_and_dhcp.apt.json', 'pc0', '192.168.20.10'),
      ('assets/labs/05_stp_and_web_dns.apt.json', 'pc0', '192.168.5.5'),
    ];
    final storage = LabStorageService(Directory.systemTemp);
    for (final (path, srcId, dstIp) in checks) {
      final ctrl = WorkspaceController();
      final err = storage.loadFromJsonString(ctrl, File(path).readAsStringSync());
      expect(err, isNull, reason: path);
      ctrl.engine.fastForward(45000);
      if (path.contains('04_ospf_and_dhcp')) {
        final dhcp = ctrl.engine.startDhcpRenew('pc0', 'FastEthernet0');
        ctrl.engine.runUntil(() => dhcp.isDone);
      }
      final ping = ctrl.engine.startPing(srcId, Ipv4Address.parse(dstIp), count: 4);
      ctrl.engine.runUntil(() => ping.isDone);
      expect(ping.result.received, greaterThanOrEqualTo(3), reason: '$path ping $srcId -> $dstIp failed');
      if (path.contains('05_stp_and_web_dns')) {
        final http = ctrl.engine.startHttpGet('pc0', 'http://web.lab.local/index.html');
        ctrl.engine.runUntil(() => http.isDone);
        expect(http.response?.statusCode, 200);
      }
      ctrl.dispose();
    }
  });
}
```

- [ ] **Step 3: Implement `StarterLabsSheet` and lab instructions banner, then run test**
  Run: `cd apps/android_packet_tracer; flutter test test/labs/starter_labs_test.dart`
  Expected: PASS (all 5 labs verified end-to-end!).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  ```bash
  git add tool/generate_labs.dart apps/android_packet_tracer
  git commit -m "feat(app): generate 5 verified starter labs with in-app instructions"
  ```

---

### Task 2: Portrait/Landscape Layout Hardening, 20-Device Stress Test & About Dialog

**Files:**
- Create: `apps/android_packet_tracer/lib/app/about_dialog.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire About menu item + ensure portrait/landscape adaptive chrome)
- Test: `apps/android_packet_tracer/test/hardening/layout_and_perf_test.dart`

**Interfaces:**
- Consumes: All sheets from Slices 1–4, `WorkspaceController`, `SimulationEngine`.
- Produces: Clean-room `showAptAboutDialog(BuildContext)` + verified overflow-free responsive UI and 20-device performance benchmark.

- [ ] **Step 1: Write failing tests in `apps/android_packet_tracer/test/hardening/layout_and_perf_test.dart`**

```dart
import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/simulation/simulation_bar.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/terminal/ios_terminal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets('all_major_sheets_render_without_overflow_in_portrait_and_landscape', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    final pc0 = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', const Offset(250, 100));
    addTearDown(ctrl.dispose);

    for (final size in const [Size(360, 800), Size(800, 360)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      for (final widget in <Widget>[
        SimulationBar(controller: ctrl, onOpenEvents: () {}),
        IosTerminalSheet(controller: ctrl, device: r0),
        DeviceConfigSheet(controller: ctrl, device: r0),
        PcDesktopSheet(controller: ctrl, device: pc0),
        EventListDrawer(controller: ctrl, onInspectEvent: (_) {}),
      ]) {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: widget)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${widget.runtimeType} overflowed at $size');
      }
    }
    tester.view.resetPhysicalSize();
  });

  test('twenty_device_topology_ticks_under_250ms', () {
    final ctrl = WorkspaceController();
    final sw = ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(200, 200));
    for (var i = 0; i < 19; i++) {
      final pc = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', Offset(50.0 * i, 350));
      ctrl.connectPorts(PortRef(pc.id, 'FastEthernet0'), PortRef(sw.id, 'FastEthernet0/${i + 1}'), CableType.copperStraight);
    }
    final swWatch = Stopwatch()..start();
    for (var t = 0; t < 100; t++) {
      ctrl.engine.tick(50);
    }
    swWatch.stop();
    expect(swWatch.elapsedMilliseconds, lessThan(250));
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run tests, fix any layout overflow discovered, and implement `about_dialog.dart`**
  Include clear clean-room educational notice ("Independent clean-room educational network simulator; not affiliated with Cisco Systems, Inc.").
  Run: `cd apps/android_packet_tracer; flutter test test/hardening/layout_and_perf_test.dart`
  Expected: PASS.

- [ ] **Step 3: Run `.\tool\check.ps1` & commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): harden portrait/landscape layouts, stress test 20 nodes, and add About dialog"
  ```

---

### Task 3: Release Keystore Signing, Signed Release APK Build & 5-Minute Course Demo Script

**Files:**
- Create: `.gitignore` (ensure `*.jks`, `*.keystore`, `apps/android_packet_tracer/android/key.properties`, `build/` are ignored)
- Modify: `apps/android_packet_tracer/android/app/build.gradle.kts` (read optional `android/key.properties` for release `signingConfigs`, falling back cleanly if absent on CI)
- Modify: `apps/android_packet_tracer/pubspec.yaml` (bump version to `1.0.0-beta+1`)
- Create: `docs/DEMO_SCRIPT.md` (5-minute live classroom presentation guide)

**Interfaces:**
- Consumes: Complete workspace across all 6 slices.
- Produces: Signed `apps/android_packet_tracer/build/app/outputs/flutter-apk/app-release.apk` and `docs/DEMO_SCRIPT.md`.

- [ ] **Step 1: Configure `.gitignore` and local release keystore**
  Generate a local demo upload keystore outside version control (`keytool -genkey -v -keystore apps/android_packet_tracer/android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias aptbeta`) and create `apps/android_packet_tracer/android/key.properties`. Verify `git status` does NOT show `.jks` or `key.properties`.

- [ ] **Step 2: Wire `signingConfigs` in `build.gradle.kts` and write `docs/DEMO_SCRIPT.md`**
  Include a tight 5-minute walkthrough: (1) Live build + Red/Amber→Green lights, (2) Mobile IOS CLI with accessory bar & multi-line paste, (3) Simulation Mode animated ARP/ICMP + OSI PDU Inspector + Challenge Me, (4) Load Starter Lab 03/04 + `.apt.json` share + multi-vendor architecture pitch.

- [ ] **Step 3: Run Final Verification Gate & Build Signed Release APK**
  - Run: `.\tool\check.ps1` → Expected: EXIT 0 (0 analyzer issues, 100% tests pass across `sim_core`, `cli_framework`, `vendor_cisco`, `android_packet_tracer`).
  - Run: `cd apps/android_packet_tracer; flutter build apk --release` → Expected: `build/app/outputs/flutter-apk/app-release.apk` generated cleanly.
  - Verify zero `INTERNET` permission in `apps/android_packet_tracer/android/app/src/main/AndroidManifest.xml`.
  - Verify `git status` shows no keystore secrets tracked.

- [ ] **Step 4: Commit & tag `v1.0.0-beta`**
  ```bash
  git add .gitignore apps/android_packet_tracer/android/app/build.gradle.kts apps/android_packet_tracer/pubspec.yaml docs/DEMO_SCRIPT.md
  git commit -m "chore(release): configure release signing, demo script, and tag v1.0.0-beta"
  git tag v1.0.0-beta
  ```
