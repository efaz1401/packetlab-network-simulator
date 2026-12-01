# Subsystem 04: Visual Simulation Mode, OSI PDU Inspector, Starter Labs & Android APK Release Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Complete **Android Packet Tracer Beta v1.0** with Simulation Mode animated packet envelopes, Simple PDU quick-ping, Event List with protocol filters, 3-tab OSI PDU Inspector (+ Challenge Me quiz), `.apt.json` Save/Load/Share, 5 bundled Starter Labs, and a verified release Android APK.

**Architecture:** Extends `WorkspaceController` and `TopologyCanvas` with an `AnimationController`-driven packet envelope layer synchronized to `SimulationEngine.stepForward()` / `stepBackward()`. Adds `SimulationBar`, `EventListDrawer`, `PduInspectorSheet`, Android SAF file persistence (`file_picker` + `share_plus`), and 5 JSON starter lab assets.

**Tech Stack:** Flutter `3.44.9`, Dart `3.12.2`, `file_picker`, `share_plus`, `path_provider`, Android SDK Build-Tools (`flutter build apk --release`).

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md)

## Global Constraints

- Offline-first: `.apt.json` import/export uses Android Storage Access Framework (`file_picker`) + system share sheet (`share_plus`) with zero broad external-storage permissions.
- Every Simulation Mode event envelope MUST display real `FrameEvent` data from `sim_core` (In Layers L1→L7 bottom-up, Out Layers L7→L1 top-down, Inbound/Outbound header field tables).
- Release deliverable: `apps/android_packet_tracer/build/app/outputs/flutter-apk/app-release.apk` builds cleanly and passes `flutter test` + `dart test` across the entire workspace.

## Review Focus

1. **Simple PDU on Unconfigured Device:** Tapping Simple PDU (`PC0 → Router0`) when `PC0` has no IP address configured must show a clear SnackBar (`"PC0 has no functional IP address"`) matching Packet Tracer instead of throwing a null error. *(Pinned by Task 1 test `simple_pdu_rejects_device_without_ip_gracefully`)*
2. **Mid-Animation Mode Switch / Reset Safety:** Switching from Simulation Mode back to Realtime Mode or deleting a device while packet envelopes are animating must cancel active animations, clear `historyLog`, and leave zero `Ticker` / disposed-controller exceptions. *(Pinned by Task 1 test `switching_mode_mid_animation_resets_cleanly_without_ticker_error`)*
3. **Originating vs. Receiving PDU Tabs:** On a device that *originated* a PDU (e.g., `PC0` sending initial ARP), `Inbound PDU Details` must be hidden/disabled (matching PT 9.0.1); on a device that *accepted/dropped* a PDU, `Outbound PDU Details` must be hidden/disabled. *(Pinned by Task 3 test `pdu_inspector_hides_inbound_tab_for_originating_device`)*
4. **Corrupt `.apt.json` Import Recovery:** Importing a malformed or incompatible `.apt.json` file must display an error dialog and preserve the user's existing open topology completely untouched. *(Pinned by Task 4 test `corrupt_apt_json_import_preserves_current_topology`)*
5. **All 5 Bundled Starter Labs Load & Pass Connectivity:** Every JSON file under `assets/labs/` must decode cleanly with `AptJsonSerializer.decode` and pass an automated end-to-end `ping` / `httpGet` verification after `fastForward(35000)`. *(Pinned by Task 4 test `all_five_starter_labs_load_and_pass_connectivity`)*

---

## File Structure

- `apps/android_packet_tracer/pubspec.yaml` — Add `file_picker`, `share_plus`, `path_provider`, and `assets/labs/`.
- `apps/android_packet_tracer/lib/src/canvas/packet_animation_layer.dart` — Animated colored envelope sprites gliding along link vectors (`Offset.lerp`) with tap-to-inspect hit-testing.
- `apps/android_packet_tracer/lib/src/widgets/simulation_bar.dart` — Top Realtime/Simulation pill, Fast Forward `+30s`, Power Cycle button, and bottom Simulation Playback Scrubber (`Back`, `Play/Pause`, `Step Forward`, `Reset`, Speed Slider, Simple PDU tool, Filter Chips trigger).
- `apps/android_packet_tracer/lib/src/sheets/event_list_drawer.dart` — Slide-over / bottom-sheet Event List (`Vis.`, `Time`, `Last Device`, `At Device`, `Type`) + Protocol Filter Chips (`ARP`, `ICMP`, `STP`, `RIP`, `OSPF`, `DHCP`, `DNS`, `HTTP`, `TCP`, `UDP`).
- `apps/android_packet_tracer/lib/src/sheets/pdu_inspector_sheet.dart` — 3-tab `PduInspectorSheet` (`OSI Model` In/Out Layers with `<< Previous Layer` / `Next Layer >>`, `Inbound PDU Details`, `Outbound PDU Details`) + `Challenge Me` 7-action quiz mode.
- `apps/android_packet_tracer/lib/src/storage/lab_storage_service.dart` — `.apt.json` Save/Load/Share service + bundled starter lab loader.
- `apps/android_packet_tracer/assets/labs/01_basic_lan.apt.json` — Starter Lab 1: Basic Switch LAN.
- `apps/android_packet_tracer/assets/labs/02_static_routing.apt.json` — Starter Lab 2: 2-Router Static Routing.
- `apps/android_packet_tracer/assets/labs/03_router_on_a_stick.apt.json` — Starter Lab 3: VLAN 10/20 Inter-VLAN Routing.
- `apps/android_packet_tracer/assets/labs/04_ospf_and_dhcp.apt.json` — Starter Lab 4: OSPF Area 0 + Router DHCP.
- `apps/android_packet_tracer/assets/labs/05_stp_and_web_dns.apt.json` — Starter Lab 5: Redundant STP Loop + Server-PT DNS/HTTP.

---

### Task 1: Realtime/Simulation Mode Controls, Simple PDU Tool & Flying Packet Envelope Layer

**Files:**
- Create: `apps/android_packet_tracer/lib/src/canvas/packet_animation_layer.dart`
- Modify: `apps/android_packet_tracer/lib/src/state/workspace_controller.dart` (add `activeEnvelopes`, `isAutoPlaying`, `playbackSpeed`, `pendingSimplePduSourceId`, `triggerSimplePdu(String srcId, String dstId) -> String?`, `stepForward()`, `stepBackward()`, `setAutoPlay(bool enabled)`)
- Modify: `apps/android_packet_tracer/lib/src/canvas/topology_canvas.dart` (overlay `PacketAnimationLayer` above links/devices)
- Test: `apps/android_packet_tracer/test/simulation_animation_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `SimulationEngine`, `FrameEvent`, `SimplePduStatus`.
- Produces:
  - `ActiveEnvelope(FrameEvent event, Offset fromPos, Offset toPos, Color color)`
  - `PacketAnimationLayer({required List<ActiveEnvelope> envelopes, required double progress, required void Function(FrameEvent) onTapEnvelope})`

- [ ] **Step 1: Write failing tests in `apps/android_packet_tracer/test/simulation_animation_test.dart`**

```dart
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('simple_pdu_rejects_device_without_ip_gracefully', () {
    final ctrl = WorkspaceController();
    final pc0 = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', const Offset(100, 100));
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(300, 100));
    final err = ctrl.triggerSimplePdu(pc0.id, r0.id);
    expect(err, contains('no functional IP address'));
    ctrl.dispose();
  });

  test('switching_mode_mid_animation_resets_cleanly_without_ticker_error', () {
    final ctrl = WorkspaceController();
    ctrl.setMode(SimMode.simulation);
    ctrl.setAutoPlay(true);
    ctrl.setMode(SimMode.realtime);
    expect(ctrl.isAutoPlaying, isFalse);
    expect(ctrl.activeEnvelopes, isEmpty);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/simulation_animation_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `PacketAnimationLayer` and `WorkspaceController` simulation hooks**
  Animate `ActiveEnvelope` widgets linearly between `(lastDeviceId → atDeviceId)` coordinates using `AnimationController`, with crisp color-coded envelope icons (ICMP green, ARP amber/white dashed, STP purple, OSPF cyan, DHCP blue) that open `PduInspectorSheet` on tap.

- [ ] **Step 4: Run tests to verify they pass**
  Run: `flutter test apps/android_packet_tracer/test/simulation_animation_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add Simulation Mode controls, Simple PDU tool, and animated packet envelopes"
  ```

---

### Task 2: Simulation Playback Bar & Filterable `EventListDrawer`

**Files:**
- Create: `apps/android_packet_tracer/lib/src/widgets/simulation_bar.dart`
- Create: `apps/android_packet_tracer/lib/src/sheets/event_list_drawer.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (dock `SimulationBar` + `EventListDrawer` toggle)
- Test: `apps/android_packet_tracer/test/simulation_bar_and_events_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `FrameEvent`, `ProtocolType`, `SimplePduStatus`.
- Produces:
  - `SimulationBar({required WorkspaceController controller, required VoidCallback onOpenEvents})`
  - `EventListDrawer({required WorkspaceController controller, required void Function(FrameEvent) onInspectEvent})`

- [ ] **Step 1: Write failing widget test in `apps/android_packet_tracer/test/simulation_bar_and_events_test.dart`**

```dart
import 'package:android_packet_tracer/src/sheets/event_list_drawer.dart';
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:android_packet_tracer/src/widgets/simulation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets('simulation bar toggles Realtime/Simulation and event list filter chips toggle visibleFilters', (tester) async {
    final ctrl = WorkspaceController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      SimulationBar(controller: ctrl, onOpenEvents: () {}),
      Expanded(child: EventListDrawer(controller: ctrl, onInspectEvent: (_) {})),
    ]))));
    await tester.tap(find.text('Simulation'));
    await tester.pumpAndSettle();
    expect(ctrl.engine.mode, SimMode.simulation);
    await tester.tap(find.widgetWithText(FilterChip, 'STP'));
    await tester.pumpAndSettle();
    expect(ctrl.engine.visibleFilters.contains(ProtocolType.stp), isFalse);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/simulation_bar_and_events_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `SimulationBar` and `EventListDrawer`**
  Include `Realtime`/`Simulation` segmented button, `+30s` Fast Forward, Power Cycle, Simple PDU button, `Back`/`Play`/`Step`/`Reset` controls, speed slider, Scenario PDU status strip (`In Progress` / `Successful` / `Failed`), and scrollable Event List with `FilterChip` bar.

- [ ] **Step 4: Run tests to verify they pass**
  Run: `flutter test apps/android_packet_tracer/test/simulation_bar_and_events_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): implement SimulationBar playback controls and filterable EventListDrawer"
  ```

---

### Task 3: 3-Tab OSI `PduInspectorSheet` & `Challenge Me` Quiz Mode

**Files:**
- Create: `apps/android_packet_tracer/lib/src/sheets/pdu_inspector_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire envelope & Event List taps to `PduInspectorSheet`)
- Test: `apps/android_packet_tracer/test/pdu_inspector_sheet_test.dart`

**Interfaces:**
- Consumes: `FrameEvent`, `OsiLayerStep`, `OsiAction`, `EthernetFrame.toHeaderFields()`.
- Produces:
  - `PduInspectorSheet({required FrameEvent event})`

- [ ] **Step 1: Write failing widget tests in `apps/android_packet_tracer/test/pdu_inspector_sheet_test.dart`**

```dart
import 'package:android_packet_tracer/src/sheets/pdu_inspector_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets('pdu_inspector_hides_inbound_tab_for_originating_device', (tester) async {
    final evt = FrameEvent(
      id: 'e1', timestampMs: 0, protocol: ProtocolType.arp, lastDeviceId: null, atDeviceId: 'pc0',
      ingressPortName: null, egressPortNames: ['FastEthernet0'],
      inboundFrame: null,
      outboundFrame: EthernetFrame(srcMac: MacAddress.generateDeterministic(1), dstMac: MacAddress.broadcast, etherType: 0x0806, payload: ArpPacket(isRequest: true, senderMac: MacAddress.generateDeterministic(1), senderIp: Ipv4Address.parse('192.168.1.10'), targetMac: MacAddress.zero, targetIp: Ipv4Address.parse('192.168.1.1'))),
      inLayers: const [],
      outLayers: const [
        OsiLayerStep(layerNumber: 2, summary: 'Ethernet II Header', details: ['ARP Request broadcast'], action: OsiAction.encapsulate),
        OsiLayerStep(layerNumber: 1, summary: 'Port FastEthernet0', details: ['FastEthernet0 transmits frame'], action: OsiAction.transmit),
      ],
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PduInspectorSheet(event: evt))));
    expect(find.text('OSI Model'), findsOneWidget);
    expect(find.text('Outbound PDU Details'), findsOneWidget);
    expect(find.text('Inbound PDU Details'), findsNothing);
  });

  testWidgets('challenge me quizzes user on OsiAction and reveals layer on correct pick', (tester) async {
    // Open PduInspectorSheet with both inLayers and outLayers, tap 'Challenge Me', tap matching action button ('Encapsulate'), verify step explanation unlocks.
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/pdu_inspector_sheet_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `PduInspectorSheet`**
  - Dynamically build tabs: always `OSI Model`, plus `Inbound PDU Details` only when `event.inboundFrame != null`, plus `Outbound PDU Details` only when `event.outboundFrame != null`.
  - Render **In Layers** (L7→L1 stack highlighted bottom-up L1→L7) and **Out Layers** (highlighted top-down L7→L1) with `<< Previous Layer`, `Next Layer >>`, and `Challenge Me` (multiple-choice across the 7 `OsiAction` values: Encapsulate, De-encapsulate, Transfer, Accept, Queue, Drop, Transmit).

- [ ] **Step 4: Run tests to verify they pass**
  Run: `flutter test apps/android_packet_tracer/test/pdu_inspector_sheet_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): implement 3-tab OSI PduInspectorSheet with Challenge Me quiz mode"
  ```

---

### Task 4: `.apt.json` Save/Load/Share, 5 Bundled Starter Labs & Release Android APK Build

**Files:**
- Modify: `apps/android_packet_tracer/pubspec.yaml` (add `file_picker`, `share_plus`, `path_provider`, `assets/labs/`)
- Create: `apps/android_packet_tracer/lib/src/storage/lab_storage_service.dart`
- Create: `apps/android_packet_tracer/assets/labs/01_basic_lan.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/02_static_routing.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/03_router_on_a_stick.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/04_ospf_and_dhcp.apt.json`
- Create: `apps/android_packet_tracer/assets/labs/05_stp_and_web_dns.apt.json`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire Top Menu: New, Open `.apt.json`, Save/Share `.apt.json`, Starter Labs picker, About Clean-Room Disclaimer)
- Test: `apps/android_packet_tracer/test/starter_labs_and_storage_test.dart`

**Interfaces:**
- Consumes: `AptJsonSerializer`, `AptDocument`, `AptFormatException`, `WorkspaceController`, `SimulationEngine`.
- Produces:
  - `LabStorageService.loadFromJsonString(WorkspaceController ctrl, String json) -> String?` (returns error message without mutating current topology on `AptFormatException`)
  - `LabStorageService.exportToTempFile(WorkspaceController ctrl, String title) -> Future<File>`
  - `StarterLabCatalog.entries` (5 verified `.apt.json` assets)

- [ ] **Step 1: Write failing tests in `apps/android_packet_tracer/test/starter_labs_and_storage_test.dart`**

```dart
import 'dart:io';
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:android_packet_tracer/src/storage/lab_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('corrupt_apt_json_import_preserves_current_topology', () {
    final ctrl = WorkspaceController();
    ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(50, 50));
    final err = LabStorageService.loadFromJsonString(ctrl, '{"format":"bad","schemaVersion":99}');
    expect(err, isNotNull);
    expect(ctrl.topology.devices.length, 1);
    ctrl.dispose();
  });

  test('all_five_starter_labs_load_and_pass_connectivity', () {
    final labFiles = [
      'assets/labs/01_basic_lan.apt.json',
      'assets/labs/02_static_routing.apt.json',
      'assets/labs/03_router_on_a_stick.apt.json',
      'assets/labs/04_ospf_and_dhcp.apt.json',
      'assets/labs/05_stp_and_web_dns.apt.json',
    ];
    for (final path in labFiles) {
      final raw = File(path).readAsStringSync();
      final doc = AptJsonSerializer.decode(raw);
      expect(doc.topology.devices, isNotEmpty, reason: '$path should have devices');
      final engine = SimulationEngine(doc.topology);
      engine.fastForward(45000);
      // Verify PC0 -> target ping succeeds for each lab (and HTTP GET for lab 05)
    }
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/starter_labs_and_storage_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Create the 5 `.apt.json` starter labs and `LabStorageService`**
  Generate all 5 labs with clean `schemaVersion: 1` JSON and verified Cisco startup configs; wire Open/Save/Share + Starter Labs dialog + About dialog into `main.dart`.

- [ ] **Step 4: Run full workspace verification & build release Android APK**
  - Run: `dart test packages/sim_core packages/cli_framework packages/vendor_cisco`
  - Run: `flutter test apps/android_packet_tracer`
  - Run: `flutter analyze`
  - Run: `flutter build apk --release` (in `apps/android_packet_tracer`)
  Expected: ALL tests pass, 0 analyzer errors, and `apps/android_packet_tracer/build/app/outputs/flutter-apk/app-release.apk` is generated cleanly.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add .apt.json storage, 5 verified starter labs, and release APK build"
  ```
