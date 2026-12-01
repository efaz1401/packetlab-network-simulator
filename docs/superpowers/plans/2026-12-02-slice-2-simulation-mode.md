# Slice 2: Visual Simulation Mode, OSI PDU Inspector & Persistence Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver **v0.2.0** adding full Packet Tracer Simulation Mode (step forward/back, auto-play with animated envelopes, Simple PDU quick-ping, Event List with protocol filters, 3-tab OSI PDU Inspector + `Challenge Me` quiz), open `.apt.json` save/open/share, automatic background autosave/restore, and Android `PopScope` unsaved-changes protection.

**Architecture:** Extends `sim_core` modules to emit structured `OsiLayerStep`s and `FrameEvent`s into the `1_000`-event ring buffer, adds `AptJsonSerializer` (saving only `DeviceConfig`, layout, notes, scenarios), and adds `SimulationBar`, `PacketAnimationLayer`, `EventListDrawer`, `PduInspectorSheet`, and `LabStorageService` to the Flutter app.

**Tech Stack:** Flutter `3.44.9`, Dart `3.12.2`, `file_picker`, `share_plus`, `path_provider`, `fake_async`.

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md) & [Master Plan](2026-12-02-android-packet-tracer-beta-master.md)

## Global Constraints

- Follow every constraint in [Master Plan](2026-12-02-android-packet-tracer-beta-master.md).
- Hidden protocol filters MUST still execute in the simulation engine so ARP/STP never break when hidden from UI stepping.
- `.apt.json` schema v1: `"format": "android-packet-tracer"`, `"schemaVersion": 1`; never stores `DeviceRuntime` tables.

## Review Focus

1. **`historyLog` caps at 1,000 events and flags `bufferFull` without crashing.** *(Pinned by Task 1 `history_log_caps_at_1000_events_and_sets_buffer_full`)*
2. **Hidden protocol filters still execute in network while staying hidden from step UI.** *(Pinned by Task 1 `hidden_filter_protocol_still_executes_in_network`)*
3. **Simple PDU on an unconfigured device reports a clear message instead of crashing.** *(Pinned by Task 3 `simple_pdu_rejects_device_without_ip_gracefully`)*
4. **Switching from Simulation Mode back to Realtime mid-animation cancels tickers cleanly.** *(Pinned by Task 3 `switching_mode_mid_animation_resets_cleanly`)*
5. **Autosave on pause/restore and corrupt `.apt.json` import never lose the current lab.** *(Pinned by Task 6 `autosave_written_on_pause_and_offered_on_launch` & `corrupt_import_preserves_current_topology`)*

---

### Task 1: OSI Layer Step Recording, Simulation Stepping, Ring Buffer & Simple PDU Scenarios

**Files:**
- Modify: `packages/sim_core/lib/src/engine/simulation_engine.dart` (`stepForward`, `stepBackward`, `resetSimulation`, `sendSimplePdu`, `simplePdus`, `bufferFull`)
- Modify: `packages/sim_core/lib/src/modules/hub_module.dart`
- Modify: `packages/sim_core/lib/src/modules/switch_module.dart`
- Modify: `packages/sim_core/lib/src/modules/arp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/ipv4_module.dart`
- Modify: `packages/sim_core/lib/src/modules/icmp_module.dart`
- Test: `packages/sim_core/test/engine/simulation_mode_pdu_test.dart`

**Interfaces:**
- Consumes: `SimulationEngine`, `FrameEvent`, `OsiLayerStep`, `OsiAction`, `SimplePduStatus`, `PduDeliveryStatus`.
- Produces:
  - `SimulationEngine.stepForward() -> List<FrameEvent>`, `stepBackward() -> int`, `resetSimulation()`, `sendSimplePdu(String srcId, String dstId) -> SimplePduStatus` (throws `StateError` if source/dest lacks IP).
  - Populated `inLayers` (L1→L7) and `outLayers` (L7→L1) with exact `OsiAction` on every `FrameEvent`.

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/engine/simulation_mode_pdu_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('simulation stepForward records ARP and ICMP OSI In/Out layers and updates SimplePduStatus', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '192.168.1.10/24')
      ..switch_('sw0')
      ..pc('pc1', ip: '192.168.1.11/24')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'pc1:FastEthernet0'))
      .build();
    lab.engine.mode = SimMode.simulation;
    final pdu = lab.engine.sendSimplePdu('pc0', 'pc1');
    expect(pdu.status, PduDeliveryStatus.inProgress);

    for (var i = 0; i < 20 && pdu.status == PduDeliveryStatus.inProgress; i++) {
      lab.engine.stepForward();
    }
    expect(pdu.status, PduDeliveryStatus.successful);
    final swEvent = lab.engine.historyLog.firstWhere((e) => e.atDeviceId == 'sw0');
    expect(swEvent.inLayers.map((l) => l.layerNumber), containsAllInOrder([1, 2]));
    expect(swEvent.outLayers.map((l) => l.layerNumber), containsAllInOrder([2, 1]));
    expect(swEvent.inboundFrame, isNotNull);
    expect(swEvent.outboundFrame, isNotNull);
  });

  test('hidden_filter_protocol_still_executes_in_network', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '192.168.1.10/24')
      ..pc('pc1', ip: '192.168.1.11/24')
      ..link('pc0:FastEthernet0', 'pc1:FastEthernet0'))
      .build();
    lab.engine
      ..mode = SimMode.simulation
      ..visibleFilters.remove(ProtocolType.arp);
    final pdu = lab.engine.sendSimplePdu('pc0', 'pc1');
    final returned = <FrameEvent>[];
    for (var i = 0; i < 10 && pdu.status == PduDeliveryStatus.inProgress; i++) {
      returned.addAll(lab.engine.stepForward());
    }
    expect(pdu.status, PduDeliveryStatus.successful);
    expect(returned.any((e) => e.protocol == ProtocolType.arp), isFalse);
    expect(lab.dev('pc0').runtime.arp.containsKey(Ipv4Address.parse('192.168.1.11')), isTrue);
  });

  test('history_log_caps_at_1000_events_and_sets_buffer_full', () {
    final lab = (LabBuilder()..pc('pc0', ip: '10.0.0.1/24')..pc('pc1', ip: '10.0.0.2/24')..link('pc0:FastEthernet0', 'pc1:FastEthernet0')).build();
    for (var i = 0; i < 1200; i++) {
      lab.engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc1');
    }
    expect(lab.engine.historyLog.length, 1000);
    expect(lab.engine.bufferFull, isTrue);
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/engine/simulation_mode_pdu_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement OSI step recording, `stepForward`/`stepBackward`/`resetSimulation`, ring buffer, and `sendSimplePdu`**
  Automatically call `resetSimulation()` on topology mutation or mode switch, matching Packet Tracer.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): record OSI layer steps, Simulation stepping, 1000-event ring buffer, and Simple PDU"
  ```

---

### Task 2: `.apt.json` v1 Topology Persistence (`AptJsonSerializer`)

**Files:**
- Create: `packages/sim_core/lib/src/persistence/apt_json_serializer.dart`
- Modify: `packages/sim_core/lib/sim_core.dart`
- Test: `packages/sim_core/test/persistence/apt_json_serializer_test.dart`

**Interfaces:**
- Consumes: `Topology`, `DeviceNode`, `DeviceConfig.toJson/fromJson`, `Link`, `CanvasNote`, `SimplePduStatus`.
- Produces:
  - `AptFormatException(String message)`
  - `SavedScenario(String name, List<({String srcId, String dstId, ProtocolType type, String colorHex})> pdus)`
  - `AptDocument(String title, Topology topology, List<SavedScenario> scenarios, {String? instructions})`
  - `AptJsonSerializer.encode(AptDocument doc) -> String`, `.decode(String raw, {required DeviceNode Function(Map<String, Object?>) deviceFactory}) -> AptDocument`.

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/persistence/apt_json_serializer_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('round-trips devices, startupConfig, deterministic MACs, links, notes, and scenarios without runtime tables', () {
    final lab = (LabBuilder()
      ..router('r0', ifaces: {'GigabitEthernet0/0': '192.168.1.1/24'})
      ..pc('pc0', ip: '192.168.1.10/24', gateway: '192.168.1.1')
      ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0'))
      .build();
    lab.dev('r0').saveStartup();
    lab.topology.notes.add(CanvasNote(id: 'n1', x: 50, y: 50, text: '192.168.1.0/24', colorHex: '#FFF59D'));
    final origMac = lab.dev('r0').macFor('GigabitEthernet0/0');

    final raw = AptJsonSerializer.encode(AptDocument(title: 'Lab 1', topology: lab.topology, scenarios: const []));
    expect(raw, contains('"format": "android-packet-tracer"'));
    expect(raw, contains('"schemaVersion": 1'));
    expect(raw, isNot(contains('"cam"')));

    final decoded = AptJsonSerializer.decode(raw, deviceFactory: LabBuilder.reconstructDevice);
    expect(decoded.topology.devices['r0']!.macFor('GigabitEthernet0/0'), origMac);
    expect(decoded.topology.devices['r0']!.startupConfig?.hostname, 'r0');
    expect(decoded.topology.notes.single.text, '192.168.1.0/24');
    expect(decoded.topology.links.length, 1);
  });

  test('rejects invalid JSON, foreign format, unsupported schemaVersion, and dangling links', () {
    expect(() => AptJsonSerializer.decode('{bad', deviceFactory: LabBuilder.reconstructDevice), throwsA(isA<AptFormatException>()));
    expect(() => AptJsonSerializer.decode('{"format":"pkt","schemaVersion":1}', deviceFactory: LabBuilder.reconstructDevice), throwsA(isA<AptFormatException>()));
    expect(() => AptJsonSerializer.decode('{"format":"android-packet-tracer","schemaVersion":99,"devices":[],"links":[]}', deviceFactory: LabBuilder.reconstructDevice), throwsA(isA<AptFormatException>()));
    expect(
      () => AptJsonSerializer.decode('{"format":"android-packet-tracer","schemaVersion":1,"devices":[],"links":[{"id":"l1","cable":"copperStraight","a":"missing:Fa0","b":"missing2:Fa0"}]}', deviceFactory: LabBuilder.reconstructDevice),
      throwsA(isA<AptFormatException>()),
    );
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/persistence/apt_json_serializer_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `AptJsonSerializer`**
  Validate `format`, `schemaVersion == 1`, non-empty device IDs, and link endpoint existence; call `topology.recomputeLinkStates()` immediately after decoding.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement .apt.json v1 AptJsonSerializer"
  ```

---

### Task 3: `SimulationBar`, Simple PDU Tool & Animated `PacketAnimationLayer`

**Files:**
- Create: `apps/android_packet_tracer/lib/simulation/packet_animation_layer.dart`
- Create: `apps/android_packet_tracer/lib/simulation/simulation_bar.dart`
- Modify: `apps/android_packet_tracer/lib/state/workspace_controller.dart` (`setMode`, `fastForward30s`, `powerCycleAll`, `triggerSimplePdu`, `stepForward`, `stepBackward`, `setAutoPlay`, `playbackSpeed`, `activeEnvelopes`)
- Modify: `apps/android_packet_tracer/lib/canvas/topology_canvas.dart` (overlay `PacketAnimationLayer`)
- Test: `apps/android_packet_tracer/test/simulation/simulation_controls_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `SimulationEngine`, `FrameEvent`, `SimplePduStatus`.
- Produces:
  - `ActiveEnvelope(FrameEvent event, Offset fromPos, Offset toPos, Color color)`
  - `PacketAnimationLayer({required List<ActiveEnvelope> envelopes, required double progress, required void Function(FrameEvent) onTapEnvelope})`
  - `SimulationBar({required WorkspaceController controller, required VoidCallback onOpenEvents})`

- [ ] **Step 1: Write failing tests in `apps/android_packet_tracer/test/simulation/simulation_controls_test.dart`**

```dart
import 'package:android_packet_tracer/simulation/simulation_bar.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('simple_pdu_rejects_device_without_ip_gracefully', () {
    final ctrl = WorkspaceController();
    final pc0 = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', const Offset(100, 100));
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(300, 100));
    expect(ctrl.triggerSimplePdu(pc0.id, r0.id), contains('no functional IP address'));
    ctrl.dispose();
  });

  testWidgets('switching_mode_mid_animation_resets_cleanly', (tester) async {
    final ctrl = WorkspaceController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SimulationBar(controller: ctrl, onOpenEvents: () {}))));
    await tester.tap(find.text('Simulation'));
    await tester.pumpAndSettle();
    ctrl.setAutoPlay(true);
    await tester.tap(find.text('Realtime'));
    await tester.pumpAndSettle();
    expect(ctrl.isAutoPlaying, isFalse);
    expect(ctrl.activeEnvelopes, isEmpty);
    expect(tester.takeException(), isNull);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/simulation/simulation_controls_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `PacketAnimationLayer`, `SimulationBar`, and controller hooks**
  Animate `ActiveEnvelope` widgets via `AnimationController` (400–1200 ms scaled by `playbackSpeed`); stop & reset controller cleanly on mode switch, reset, or dispose.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add SimulationBar, Simple PDU tool, and animated PacketAnimationLayer"
  ```

---

### Task 4: Filterable `EventListDrawer` & Scenario PDU Status Strip

**Files:**
- Create: `apps/android_packet_tracer/lib/simulation/event_list_drawer.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire Events drawer button)
- Test: `apps/android_packet_tracer/test/simulation/event_list_drawer_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `FrameEvent`, `ProtocolType`, `SimplePduStatus`.
- Produces: `EventListDrawer({required WorkspaceController controller, required void Function(FrameEvent) onInspectEvent})`.

- [ ] **Step 1: Write failing widget test in `apps/android_packet_tracer/test/simulation/event_list_drawer_test.dart`**

```dart
import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets('filter chips toggle engine.visibleFilters and display bufferFull banner', (tester) async {
    final ctrl = WorkspaceController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EventListDrawer(controller: ctrl, onInspectEvent: (_) {}))));
    await tester.tap(find.widgetWithText(FilterChip, 'ARP'));
    await tester.pumpAndSettle();
    expect(ctrl.engine.visibleFilters.contains(ProtocolType.arp), isFalse);
    await tester.tap(find.text('Show All'));
    await tester.pumpAndSettle();
    expect(ctrl.engine.visibleFilters.contains(ProtocolType.arp), isTrue);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/simulation/event_list_drawer_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `EventListDrawer`**
  Show scrollable Event List (`Vis.`, `Time(s)`, `Last`, `At`, `Type`), protocol `FilterChip` bar + `Show All`/`None`, `"Simulation Buffer Full"` badge when `engine.bufferFull == true`, and Simple PDU status strip (`In Progress` / `Successful` / `Failed`).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): implement filterable EventListDrawer and scenario PDU status strip"
  ```

---

### Task 5: 3-Tab OSI `PduInspectorSheet` & `Challenge Me` Quiz Mode

**Files:**
- Create: `apps/android_packet_tracer/lib/simulation/pdu_inspector_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (open `PduInspectorSheet` on envelope or event tap)
- Test: `apps/android_packet_tracer/test/simulation/pdu_inspector_sheet_test.dart`

**Interfaces:**
- Consumes: `FrameEvent`, `OsiLayerStep`, `OsiAction`, `LinkFrame`, `PduPayload.toHeaderFields()`.
- Produces: `PduInspectorSheet({required FrameEvent event})`.

- [ ] **Step 1: Write failing widget tests in `apps/android_packet_tracer/test/simulation/pdu_inspector_sheet_test.dart`**

```dart
import 'package:android_packet_tracer/simulation/pdu_inspector_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  final sampleFrame = EthernetFrame(
    srcMac: MacAddress.forPort('pc0', 'FastEthernet0'),
    dstMac: MacAddress.broadcast,
    etherType: 0x0806,
    payload: ArpPacket(isRequest: true, senderMac: MacAddress.forPort('pc0', 'FastEthernet0'), senderIp: Ipv4Address.parse('192.168.1.10'), targetMac: MacAddress.zero, targetIp: Ipv4Address.parse('192.168.1.1')),
  );

  testWidgets('hides Inbound tab for originating device and unlocks Challenge Me on right action', (tester) async {
    final evt = FrameEvent(
      id: 'e1', timestampMs: 0, protocol: ProtocolType.arp, lastDeviceId: null, atDeviceId: 'pc0',
      ingressPortName: null, egressPortNames: const ['FastEthernet0'],
      inboundFrame: null, outboundFrame: sampleFrame,
      inLayers: const [],
      outLayers: const [
        OsiLayerStep(layerNumber: 2, summary: 'Ethernet II Header', details: ['ARP Request broadcast'], action: OsiAction.encapsulate),
        OsiLayerStep(layerNumber: 1, summary: 'Port FastEthernet0', details: ['Transmits frame'], action: OsiAction.transmit),
      ],
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PduInspectorSheet(event: evt))));
    expect(find.text('OSI Model'), findsOneWidget);
    expect(find.text('Outbound PDU'), findsOneWidget);
    expect(find.text('Inbound PDU'), findsNothing);

    await tester.tap(find.text('Challenge Me'));
    await tester.pumpAndSettle();
    expect(find.text('ARP Request broadcast'), findsNothing); // hidden until answered
    await tester.tap(find.text('Encapsulate'));
    await tester.pumpAndSettle();
    expect(find.text('ARP Request broadcast'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/simulation/pdu_inspector_sheet_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `PduInspectorSheet`**
  Render dynamic tabs (`OSI Model`, conditional `Inbound PDU`, conditional `Outbound PDU`), In Layers (bottom-up L1→L7) + Out Layers (top-down L7→L1) with `<< Prev Layer` / `Next Layer >>`, header field key-value cards, and `Challenge Me` across all 7 `OsiAction` choices.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): implement 3-tab OSI PduInspectorSheet with Challenge Me quiz"
  ```

---

### Task 6: `.apt.json` Save/Open/Share, Autosave/Restore, `PopScope` & Slice 2 APK Gate

**Files:**
- Modify: `apps/android_packet_tracer/pubspec.yaml` (add `file_picker`, `share_plus`, `path_provider`)
- Create: `apps/android_packet_tracer/lib/storage/lab_storage_service.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire `WidgetsBindingObserver` pause autosave + 60 s timer + launch restore dialog + `PopScope` unsaved Back prompt + Open/Save/Share menu)
- Test: `apps/android_packet_tracer/test/storage/lab_storage_and_autosave_test.dart`

**Interfaces:**
- Consumes: `AptJsonSerializer`, `AptDocument`, `AptFormatException`, `WorkspaceController`, `VendorRegistry`.
- Produces:
  - `LabStorageService(Directory appDir)` with `writeAutosave(WorkspaceController)`, `hasAutosave()`, `readAutosave()`, `clearAutosave()`, `loadFromJsonString(WorkspaceController, String) -> String?`, `exportToFile(WorkspaceController, String title)`.

- [ ] **Step 1: Add packages (`flutter pub get`) and write failing tests in `lab_storage_and_autosave_test.dart`**

```dart
import 'dart:io';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('autosave_written_on_pause_and_offered_on_launch', () async {
    final tmp = await Directory.systemTemp.createTemp('apt_autosave_');
    addTearDown(() => tmp.delete(recursive: true));
    final storage = LabStorageService(tmp);
    final ctrl = WorkspaceController();
    ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(120, 140));
    await storage.writeAutosave(ctrl);
    expect(await storage.hasAutosave(), isTrue);

    final ctrl2 = WorkspaceController();
    final raw = await storage.readAutosave();
    final err = storage.loadFromJsonString(ctrl2, raw!);
    expect(err, isNull);
    expect(ctrl2.topology.devices.length, 1);
    ctrl.dispose();
    ctrl2.dispose();
  });

  test('corrupt_import_preserves_current_topology', () async {
    final tmp = await Directory.systemTemp.createTemp('apt_corrupt_');
    addTearDown(() => tmp.delete(recursive: true));
    final storage = LabStorageService(tmp);
    final ctrl = WorkspaceController();
    ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(50, 50));
    final err = storage.loadFromJsonString(ctrl, '{"format":"bad","schemaVersion":99}');
    expect(err, isNotNull);
    expect(ctrl.topology.devices.length, 1);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/storage/lab_storage_and_autosave_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `LabStorageService`, lifecycle autosave, launch restore prompt, and `PopScope`**
  Reconstruct devices cleanly via `VendorRegistry.byId(vendorId).instantiate(...)` then assign decoded `config` and `startupConfig`.

- [ ] **Step 4: Slice 2 Definition of Done Gate**
  - Run: `.\tool\check.ps1` → Expected: EXIT 0.
  - Run: `cd apps/android_packet_tracer; flutter build apk --debug` → Expected: APK builds cleanly.
  - Phone smoke test: step ARP+ICMP in Simulation Mode, inspect OSI PDU + Challenge Me, save & share `.apt.json`, background app and confirm autosave restores cleanly.
  - Bump version to `0.2.0`, commit, and tag `slice-2`.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add .apt.json storage, autosave/restore, PopScope, and Slice 2 release 0.2.0"
  git tag slice-2
  ```
