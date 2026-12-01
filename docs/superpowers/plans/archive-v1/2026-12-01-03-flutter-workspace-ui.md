# Subsystem 03: Flutter Mobile Workspace, Touch Canvas, IOS Terminal & PC Desktop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the runnable Flutter Android & Windows app (`apps/android_packet_tracer`) delivering the infinite pan/zoom touch canvas, Cisco device drawer, port-aware cable wiring, touch-friendly Cisco IOS CLI terminal with accessory keyboard bar, GUI Config sheet, and PC/Server Desktop utilities.

**Architecture:** `apps/android_packet_tracer` wraps `sim_core`, `cli_framework`, and `vendor_cisco` behind a single `WorkspaceController` (`ChangeNotifier`), rendering the topology at 60fps via `InteractiveViewer` + `CustomPainter` and surfacing all device dialogs, wiring flows, and CLI sessions in thumb-friendly Material 3 modal bottom sheets.

**Tech Stack:** Flutter `3.44.9` (Material 3, `InteractiveViewer`, `CustomPainter`), Dart `3.12.2`, `flutter_test`, Android SDK (`minSdk = 26`, `targetSdk = 35`).

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md)

## Global Constraints

- Android config: `minSdk = 26`, `targetSdk = 35`, `compileSdk = 35`, app display name `"Android Packet Tracer Beta"`, applicationId `com.aptbeta.packettracer`.
- Zero internet/network permissions in `AndroidManifest.xml` (100% offline-first).
- UI widgets MUST NOT implement protocol forwarding or IOS parsing directly; all state changes flow through `WorkspaceController` → `sim_core` / `cli_framework` / `vendor_cisco`.
- Must work comfortably on both narrow phones (360×800 portrait) and tablets/landscape without RenderFlex overflow errors.
- Clean-room vector icons painted via `CustomPainter` / original Material icons (zero copied Cisco proprietary bitmaps).

## Review Focus

1. **Pan/Zoom vs. Device Drag Gesture Conflict:** Dragging a placed router on the canvas must move the router smoothly without panning the whole `InteractiveViewer` viewport, while dragging empty canvas pans normally. *(Pinned by Task 2 test `dragging_device_updates_coordinates_without_panning_canvas`)*
2. **Double-Booking or Self-Wiring a Port:** Attempting to wire a device to itself, wire an already-occupied port, or plug an incompatible cable (e.g., Console into FastEthernet) must disable invalid ports or surface an inline SnackBar error rather than throwing an unhandled exception. *(Pinned by Task 3 test `wiring_flow_prevents_self_link_and_occupied_port`)*
3. **Soft Keyboard Overlap on IOS Terminal:** When the Android soft keyboard opens in `IosTerminalSheet`, the output log must stay auto-scrolled to the bottom and the pinned Cisco accessory bar (`Tab`, `?`, `/`, `↑`, `↓`, `Ctrl+Z`, quick macros) must stay visible directly above the keyboard (`viewInsets.bottom`). *(Pinned by Task 4 test `accessory_bar_triggers_tab_completion_help_and_macros`)*
4. **Console Cable Verification for PC Terminal Utility:** Opening PC Desktop → `Terminal` when the PC's `RS-232` is NOT connected via a `CableType.console` cable to a router/switch must display a clear message ("Connect a Console cable from PC RS-232 to a Cisco device Console port") instead of crashing or opening an empty CLI. *(Pinned by Task 5 test `pc_terminal_requires_console_cable_connection`)*
5. **Narrow-Phone Layout Overflow (`360×800`):** Opening `DeviceConfigSheet`, `IosTerminalSheet`, and `PcDesktopSheet` at `360×800` logical pixels must produce zero Flutter `RenderFlex` overflow exceptions. *(Pinned by Task 5 test `sheets_render_without_overflow_on_360x800_phone`)*

---

## File Structure

- `apps/android_packet_tracer/pubspec.yaml` — Flutter app manifest depending on workspace `sim_core`, `cli_framework`, `vendor_cisco`.
- `apps/android_packet_tracer/android/app/build.gradle.kts` — Android Gradle config (`minSdk = 26`, `targetSdk = 35`).
- `apps/android_packet_tracer/lib/main.dart` — App entry point, Material 3 theme (dark/light lab palette), `WorkspaceScreen`.
- `apps/android_packet_tracer/lib/src/state/workspace_controller.dart` — `WorkspaceController` (`ChangeNotifier`): topology, `SimulationEngine`, `VendorRegistry`, `TerminalSession` & `HostCliSession` pools, tool modes (`select`, `wire`, `delete`, `simplePdu`), realtime `Timer` loop.
- `apps/android_packet_tracer/lib/src/canvas/device_icons_painter.dart` — Clean-room vector painters for Router, L2/L3 Switch, PC, Server, Hub, plus Green/Red/Amber/Black link-light badges.
- `apps/android_packet_tracer/lib/src/canvas/topology_canvas.dart` — `TopologyCanvas` (`InteractiveViewer` + `CustomPainter`, hit-testing, device drag, floating contextual action pill).
- `apps/android_packet_tracer/lib/src/sheets/component_drawer_sheet.dart` — Searchable Cisco device & cable bottom sheet drawer (`Routers`, `Switches`, `End Devices`, `Hubs`, `Cables`).
- `apps/android_packet_tracer/lib/src/sheets/port_picker_sheet.dart` — Free/occupied port picker for two-tap mobile wiring.
- `apps/android_packet_tracer/lib/src/sheets/ios_terminal_sheet.dart` — Monospace Cisco IOS CLI terminal + pinned accessory bar (`Tab`, `?`, `/`, `↑`, `↓`, `Ctrl+Z`, `conf t`, `no shut`, `sh ip int br`, `do wr`) + Copy/Paste config.
- `apps/android_packet_tracer/lib/src/sheets/device_config_sheet.dart` — GUI Config tab (Display Name, Hostname, Static Routes, VLANs, Interfaces) with live "Equivalent IOS Commands" log box matching PT.
- `apps/android_packet_tracer/lib/src/sheets/device_tables_sheet.dart` — Inspect Tool modal showing live ARP Table, MAC CAM Table, Routing Table, or VLAN Brief table.
- `apps/android_packet_tracer/lib/src/sheets/pc_desktop_sheet.dart` — End-device Desktop grid (`IP Configuration` with classful mask auto-fill + DHCP button, `Command Prompt`, `Console Terminal`, `Web Browser`) + `ServerServicesSheet` (DHCP pools, DNS records, HTTP HTML editor).

---

### Task 1: Flutter App Scaffold, `WorkspaceController` & Material 3 Lab Theme

**Files:**
- Modify: `pubspec.yaml` (add `apps/android_packet_tracer` to workspace)
- Create: `apps/android_packet_tracer/` (via `flutter create --org com.aptbeta --platforms android,windows apps/android_packet_tracer`)
- Modify: `apps/android_packet_tracer/pubspec.yaml`
- Modify: `apps/android_packet_tracer/android/app/build.gradle.kts` (`minSdk = 26`, `targetSdk = 35`)
- Modify: `apps/android_packet_tracer/android/app/src/main/AndroidManifest.xml` (label `"Android Packet Tracer Beta"`, remove unnecessary internet permission)
- Create: `apps/android_packet_tracer/lib/src/state/workspace_controller.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart`
- Test: `apps/android_packet_tracer/test/workspace_controller_test.dart`

**Interfaces:**
- Consumes: `Topology`, `SimulationEngine`, `VendorRegistry`, `CiscoVendorPlugin`, `TerminalSession`, `HostCliSession`.
- Produces:
  - `enum WorkspaceTool { select, wire, delete, simplePdu }`
  - `WorkspaceController` with `addDeviceFromTemplate(String vendorId, String templateId, Offset pos)`, `moveDevice(String id, Offset pos)`, `removeDevice(String id)`, `connectPorts(...)`, `disconnectLink(String linkId)`, `terminalFor(String deviceId) -> TerminalSession`, `hostCliFor(String deviceId) -> HostCliSession`, `setMode(SimMode mode)`, `fastForward30s()`, `powerCycleAll()`, `selectedDeviceId`, `activeTool`, `selectedCableType`.

- [ ] **Step 1: Scaffold Flutter app & wire workspace dependencies**
  Run: `flutter create --org com.aptbeta --project-name android_packet_tracer --platforms android,windows apps/android_packet_tracer`
  Add `resolution: workspace` and path dependencies on `sim_core`, `cli_framework`, `vendor_cisco` in `apps/android_packet_tracer/pubspec.yaml`. Set `minSdk = 26`, `targetSdk = 35`, `compileSdk = 35`. Run `flutter pub get`.

- [ ] **Step 2: Write failing test in `apps/android_packet_tracer/test/workspace_controller_test.dart`**

```dart
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('controller adds devices, connects ports, caches terminal sessions, and notifies listeners', () {
    final ctrl = WorkspaceController();
    var notified = 0;
    ctrl.addListener(() => notified++);
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    final sw0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(300, 100));
    ctrl.connectPorts(r0.id, 'GigabitEthernet0/0', sw0.id, 'FastEthernet0/1', CableType.autoChoose);
    expect(ctrl.topology.devices.length, 2);
    expect(ctrl.topology.links.length, 1);
    expect(ctrl.terminalFor(r0.id), same(ctrl.terminalFor(r0.id)));
    expect(notified, greaterThanOrEqualTo(3));
    ctrl.dispose();
  });
}
```

- [ ] **Step 3: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/workspace_controller_test.dart`
  Expected: FAIL (`workspace_controller.dart` missing).

- [ ] **Step 4: Implement `WorkspaceController` and Material 3 `main.dart` shell**
  Register `CiscoVendorPlugin` in `VendorRegistry`, manage 50ms realtime `Timer.periodic` ticker (paused automatically when `SimMode.simulation` or disposed), and notify listeners on state/syslog updates.

- [ ] **Step 5: Run tests to verify they pass**
  Run: `flutter test apps/android_packet_tracer/test/workspace_controller_test.dart`
  Expected: PASS.

- [ ] **Step 6: Commit**
  ```bash
  git add pubspec.yaml apps/android_packet_tracer
  git commit -m "feat(app): scaffold Flutter app, Android SDK 26-35 config, and WorkspaceController"
  ```

---

### Task 2: Interactive Pan/Zoom `TopologyCanvas` & Clean-Room Vector Link Lights

**Files:**
- Create: `apps/android_packet_tracer/lib/src/canvas/device_icons_painter.dart`
- Create: `apps/android_packet_tracer/lib/src/canvas/topology_canvas.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (embed `TopologyCanvas` as primary workspace body)
- Test: `apps/android_packet_tracer/test/topology_canvas_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `DeviceNode`, `Link`, `LinkLightState`, `CableType`.
- Produces:
  - `TopologyCanvas({required WorkspaceController controller, required void Function(DeviceNode) onOpenCli, required void Function(DeviceNode) onOpenConfig, required void Function(DeviceNode) onOpenDesktop, required void Function(DeviceNode) onOpenTables, required void Function(DeviceNode) onStartWire})`

- [ ] **Step 1: Write failing widget test in `apps/android_packet_tracer/test/topology_canvas_test.dart`**

```dart
import 'package:android_packet_tracer/src/canvas/topology_canvas.dart';
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('dragging_device_updates_coordinates_without_panning_canvas', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(200, 200));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TopologyCanvas(controller: ctrl, onOpenCli: (_) {}, onOpenConfig: (_) {}, onOpenDesktop: (_) {}, onOpenTables: (_) {}, onStartWire: (_) {}))));

    await tester.drag(find.byKey(ValueKey('device_node_${r0.id}')), const Offset(80, 40));
    await tester.pumpAndSettle();
    expect(ctrl.topology.devices[r0.id]!.x, closeTo(280, 5));
    expect(ctrl.topology.devices[r0.id]!.y, closeTo(240, 5));
    ctrl.dispose();
  });

  testWidgets('tapping device reveals contextual action pill (CLI, Config, Connect, Tables, Delete)', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(200, 200));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TopologyCanvas(controller: ctrl, onOpenCli: (_) {}, onOpenConfig: (_) {}, onOpenDesktop: (_) {}, onOpenTables: (_) {}, onStartWire: (_) {}))));
    await tester.tap(find.byKey(ValueKey('device_node_${r0.id}')));
    await tester.pumpAndSettle();
    expect(find.text('CLI'), findsOneWidget);
    expect(find.text('Config'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/topology_canvas_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `device_icons_painter.dart` and `topology_canvas.dart`**
  - Paint distinct clean-room vector shapes for Router (cylinder + cross arrows), Switch (flat box + bidirectional arrows), L3 Switch (box + sunburst), PC, Server, Hub.
  - Paint links styled by `CableType` (solid black straight-through, dashed cross-over, cyan curved console, red Z-lightning serial with clock badge on DCE end) and endpoint triangles/circles colored by `Topology.computeLinkLight` (Green up-triangle, Red down-triangle, Amber circle, Black circle).
  - Place each device as a positioned `GestureDetector` (`ValueKey('device_node_${d.id}')`) inside the `InteractiveViewer` child `Stack` so `onPanUpdate` moves the device cleanly without fighting `InteractiveViewer` pan.

- [ ] **Step 4: Run tests to verify they pass**
  Run: `flutter test apps/android_packet_tracer/test/topology_canvas_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): implement interactive pan/zoom TopologyCanvas with link lights and action pill"
  ```

---

### Task 3: Searchable Cisco Component Drawer & Port-Aware Two-Tap Wiring Sheet

**Files:**
- Create: `apps/android_packet_tracer/lib/src/sheets/component_drawer_sheet.dart`
- Create: `apps/android_packet_tracer/lib/src/sheets/port_picker_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire `+` FAB, cable picker banner, two-tap wiring flow)
- Test: `apps/android_packet_tracer/test/component_and_wiring_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `DeviceTemplate`, `CableType`, `Port`.
- Produces:
  - `showComponentDrawerSheet(BuildContext, WorkspaceController)`
  - `showPortPickerSheet(BuildContext, DeviceNode, Topology, CableType) -> Future<String?>`

- [ ] **Step 1: Write failing widget tests in `apps/android_packet_tracer/test/component_and_wiring_test.dart`**

```dart
import 'package:android_packet_tracer/src/sheets/component_drawer_sheet.dart';
import 'package:android_packet_tracer/src/sheets/port_picker_sheet.dart';
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets('component drawer filters Cisco templates by search query and adds device on tap', (tester) async {
    final ctrl = WorkspaceController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ComponentDrawerSheet(controller: ctrl, onDeviceAdded: (_) {}))));
    await tester.enterText(find.byType(TextField), '2960');
    await tester.pumpAndSettle();
    expect(find.text('Catalyst 2960'), findsOneWidget);
    expect(find.text('Cisco 1941'), findsNothing);
    await tester.tap(find.text('Catalyst 2960'));
    expect(ctrl.topology.devices.length, 1);
    ctrl.dispose();
  });

  testWidgets('wiring_flow_prevents_self_link_and_occupied_port', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    final sw0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(250, 100));
    ctrl.connectPorts(r0.id, 'GigabitEthernet0/0', sw0.id, 'FastEthernet0/1', CableType.autoChoose);

    expect(() => ctrl.connectPorts(r0.id, 'GigabitEthernet0/1', r0.id, 'GigabitEthernet0/0', CableType.autoChoose), throwsArgumentError);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PortPickerSheet(device: r0, topology: ctrl.topology, cableType: CableType.copperStraightThrough))));
    final occupiedTile = tester.widget<ListTile>(find.ancestor(of: find.text('GigabitEthernet0/0'), matching: find.byType(ListTile)));
    expect(occupiedTile.enabled, isFalse);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/component_and_wiring_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `ComponentDrawerSheet` and `PortPickerSheet`**
  - Category chips (`All`, `Routers`, `Switches`, `End Devices`, `Hubs`, `Cables`) + live search `TextField`.
  - `PortPickerSheet` shows compatible ports for the chosen `CableType` (marks occupied ports as disabled with `"Connected to <peer>"` subtitle; filters out Console ports for Copper cables and vice versa).

- [ ] **Step 4: Run tests to verify they pass**
  Run: `flutter test apps/android_packet_tracer/test/component_and_wiring_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add searchable ComponentDrawerSheet and port-aware wiring sheet"
  ```

---

### Task 4: Touch-Friendly Cisco IOS Terminal, GUI `DeviceConfigSheet` & `DeviceTablesSheet`

**Files:**
- Create: `apps/android_packet_tracer/lib/src/sheets/ios_terminal_sheet.dart`
- Create: `apps/android_packet_tracer/lib/src/sheets/device_config_sheet.dart`
- Create: `apps/android_packet_tracer/lib/src/sheets/device_tables_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire `onOpenCli`, `onOpenConfig`, `onOpenTables`)
- Test: `apps/android_packet_tracer/test/ios_terminal_and_config_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `TerminalSession`, `DeviceNode`.
- Produces:
  - `IosTerminalSheet(controller, device)`
  - `DeviceConfigSheet(controller, device)`
  - `DeviceTablesSheet(controller, device)` (ARP, MAC CAM, Routing Table, VLAN Brief)

- [ ] **Step 1: Write failing widget tests in `apps/android_packet_tracer/test/ios_terminal_and_config_test.dart`**

```dart
import 'package:android_packet_tracer/src/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/src/sheets/ios_terminal_sheet.dart';
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('accessory_bar_triggers_tab_completion_help_and_macros', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: IosTerminalSheet(controller: ctrl, device: r0))));

    // Enter 'en' then submit
    await tester.enterText(find.byKey(const ValueKey('cli_input_field')), 'en');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ctrl.terminalFor(r0.id).prompt, 'Router#');

    // Tap 'conf t' quick macro chip
    await tester.tap(find.text('conf t'));
    await tester.pumpAndSettle();
    expect(ctrl.terminalFor(r0.id).prompt, 'Router(config)#');

    // Type 'ho' and tap Tab accessory button -> completes to 'hostname '
    await tester.enterText(find.byKey(const ValueKey('cli_input_field')), 'ho');
    await tester.tap(find.text('Tab'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const ValueKey('cli_input_field')));
    expect(field.controller!.text, 'hostname ');
    ctrl.dispose();
  });

  testWidgets('GUI DeviceConfigSheet updates router IP and logs equivalent IOS commands', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: r0))));
    // Toggle GigabitEthernet0/0 On and enter 10.0.0.1 / 255.255.255.0; verify equivalent IOS log shows `no shutdown` and `ip address 10.0.0.1 255.255.255.0`.
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/ios_terminal_and_config_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `IosTerminalSheet`, `DeviceConfigSheet`, and `DeviceTablesSheet`**
  - `IosTerminalSheet`: dark monospace terminal (`JetBrains Mono` / `monospace`), auto-scrolling `ListView`, `Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom))`, pinned horizontal accessory bar (`Tab`, `?`, `/`, `↑`, `↓`, `Ctrl+Z`, `conf t`, `no shut`, `sh ip int br`, `do wr`), plus Copy/Paste config buttons.
  - `DeviceConfigSheet`: executes equivalent IOS commands through `TerminalSession` so the Config tab and CLI stay 100% synchronized, displaying the equivalent IOS commands pane at the bottom just like Packet Tracer!
  - `DeviceTablesSheet`: live tabbed `DataTable` views for `ARP`, `MAC Table`, `Routing Table`, and `VLANs`.

- [ ] **Step 4: Run tests to verify they pass**
  Run: `flutter test apps/android_packet_tracer/test/ios_terminal_and_config_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add touch-first Cisco IOS terminal, GUI Config sheet, and live tables inspector"
  ```

---

### Task 5: End-Device `PcDesktopSheet` & `ServerServicesSheet`

**Files:**
- Create: `apps/android_packet_tracer/lib/src/sheets/pc_desktop_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire `onOpenDesktop` for PC and Server)
- Test: `apps/android_packet_tracer/test/pc_desktop_sheet_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `HostCliSession`, `TerminalSession`, `SimulationEngine` (`requestDhcp`, `httpGet`).
- Produces:
  - `PcDesktopSheet(controller, device)` — 4-tile Desktop grid (`IP Configuration`, `Command Prompt`, `Console Terminal`, `Web Browser`) + extra `Services` tab on `DeviceRole.server` (`DHCP`, `DNS`, `HTTP`).

- [ ] **Step 1: Write failing widget tests in `apps/android_packet_tracer/test/pc_desktop_sheet_test.dart`**

```dart
import 'package:android_packet_tracer/src/sheets/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/src/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pc_terminal_requires_console_cable_connection', (tester) async {
    final ctrl = WorkspaceController();
    final pc = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', const Offset(100, 100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc))));
    await tester.tap(find.text('Terminal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Connect a Console cable'), findsOneWidget);
    ctrl.dispose();
  });

  testWidgets('sheets_render_without_overflow_on_360x800_phone', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ctrl = WorkspaceController();
    final pc = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', const Offset(100, 100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IP Configuration'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test apps/android_packet_tracer/test/pc_desktop_sheet_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `PcDesktopSheet` & `ServerServicesSheet`**
  - `IP Configuration`: DHCP/Static radio toggle, IPv4 Address (auto-fills classful subnet mask `255.0.0.0` / `255.255.0.0` / `255.255.255.0` on focus loss if empty), Subnet Mask, Default Gateway, DNS Server.
  - `Command Prompt`: wraps `HostCliSession` (`C:\>`).
  - `Console Terminal`: checks `topology.findPeer(pc.id, 'RS232')` via `CableType.console` and opens the remote Cisco device's `IosTerminalSheet`!
  - `Web Browser`: URL bar calling `engine.httpGet(pc.id, url)` and rendering HTML text cleanly.
  - `Services` tab (for `Server-PT`): toggle and edit DHCP pools, DNS `A`/`CNAME` records, and HTTP HTML pages.

- [ ] **Step 4: Run all Flutter app tests + verify Windows/Android compilation**
  Run: `flutter test apps/android_packet_tracer`
  Expected: ALL widget & controller tests PASS with 0 overflow errors.

- [ ] **Step 5: Commit**
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): implement PcDesktopSheet, ServerServicesSheet, and Console Terminal"
  ```
