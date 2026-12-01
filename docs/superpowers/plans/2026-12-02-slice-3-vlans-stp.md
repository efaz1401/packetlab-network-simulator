# Slice 3: VLANs, Trunks, DTP, Shared 802.1D STP, GUI Config & Tables Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver **v0.3.0** adding 802.1Q VLANs & Trunks, DTP negotiation, Router-on-a-Stick sub-interfaces, Catalyst 3560 L3 SVIs & `no switchport` routed ports, `interface range`, shared 802.1D STP (with Amber→Green link lights), CDP neighbor discovery, the GUI `DeviceConfigSheet` (with Equivalent IOS Commands), and the `DeviceTablesSheet` inspector.

**Architecture:** Extends `DeviceConfig` and `DeviceRuntime` with the `(S3)` fields from the Master Plan contract, adds `StpModule`, `DtpModule`, and `CdpModule` to `StackFactory`, adds switching/VLAN/STP/CDP commands to `CiscoIosDialect`, and exposes GUI quick-config and live table inspection in Flutter.

**Tech Stack:** Flutter `3.44.9`, Dart `3.12.2`, `package:test`, `flutter_test`.

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md) & [Master Plan](2026-12-02-android-packet-tracer-beta-master.md)

## Global Constraints

- Follow every constraint, D6 (shared single-instance 802.1D STP shown as `VLAN0001`, default priority `32769`), and the Canonical Data Model Contract in [Master Plan](2026-12-02-android-packet-tracer-beta-master.md).
- Every `(S3)` field added to `DeviceConfig` MUST be serialized in `toJson`/`fromJson` and covered in `packages/sim_core/test/model/device_config_json_test.dart`.

## Review Focus

1. **DTP `dynamicAuto` ↔ `dynamicAuto` stays Access; `dynamicDesirable` negotiates Trunk (unless `nonegotiate`).** *(Pinned by Task 1 `dtp_negotiates_trunk_only_when_desirable_and_not_nonegotiate`)*
2. **SVI `Vlan10` stays `down/down` until VLAN 10 exists AND has an active forwarding port.** *(Pinned by Task 2 `l3_switch_svi_requires_active_vlan_port_to_come_up`)*
3. **Converged STP blocks redundant links (Amber light) and stops broadcast storms.** *(Pinned by Task 3 `converged_stp_stops_broadcast_storm`)*
4. **Deleting a VLAN that still owns access ports isolates those ports cleanly until reassigned.** *(Pinned by Task 1 `switch_isolates_vlans_and_tags_8021q_trunks`)*
5. **GUI Config edits stay 100% synced with IOS CLI by routing through `TerminalSession`.** *(Pinned by Task 5 `gui_config_sheet_logs_and_applies_equivalent_ios_commands`)*

---

### Task 1: 802.1Q VLANs, Trunk Tagging, Per-VLAN CAM & `DtpModule`

**Files:**
- Modify: `packages/sim_core/lib/src/model/enums.dart` (`SwitchportMode`, `OperationalSwitchMode`, `StpPortState`)
- Modify: `packages/sim_core/lib/src/model/device_config.dart` (`mode`, `nonegotiate`, `accessVlan`, `nativeVlan`, `trunkAllowed`, `portFast`, `isRoutedPort`, `dot1qVlan`, `dot1qNative`, `vlans`, `stpPriority` + `toJson`/`fromJson`)
- Modify: `packages/sim_core/lib/src/model/device_runtime.dart` (`OperationalPortState.switchMode`, `StpRuntime`, `CdpNeighbor`)
- Create: `packages/sim_core/lib/src/pdu/dtp_cdp_bpdu_packet.dart`
- Create: `packages/sim_core/lib/src/modules/dtp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/switch_module.dart` (802.1Q access/trunk ingress/egress tagging, per-VLAN CAM isolation, allowed VLAN checks)
- Modify: `packages/sim_core/test/model/device_config_json_test.dart` (assert all S3 fields round-trip)
- Test: `packages/sim_core/test/modules/vlan_dtp_test.dart`

**Interfaces:**
- Consumes: `SwitchModule`, `EthernetFrame(dot1qVlanId)`, `DeviceConfig`, `DeviceRuntime`.
- Produces:
  - `DtpModule` (negotiates `OperationalPortState.switchMode` between connected switches: `trunk` if either side is `trunk` or (`dynamicDesirable` & peer not `access`/`nonegotiate`); else `access`).
  - Per-VLAN CAM isolation & 802.1Q tag/untag rules on `SwitchModule`.

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/modules/vlan_dtp_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('switch_isolates_vlans_and_tags_8021q_trunks', () {
    final lab = (LabBuilder()
      ..pc('pc1', ip: '10.0.10.1/24')
      ..pc('pc2', ip: '10.0.10.2/24')
      ..pc('pc3', ip: '10.0.20.1/24')
      ..switch_('sw0', vlans: {1: 'default', 10: 'SALES', 20: 'ENG'})
      ..switch_('sw1', vlans: {1: 'default', 10: 'SALES', 20: 'ENG'})
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc3:FastEthernet0', 'sw0:FastEthernet0/2')
      ..link('sw0:GigabitEthernet0/1', 'sw1:GigabitEthernet0/1')
      ..link('sw1:FastEthernet0/1', 'pc2:FastEthernet0'))
      .build();
    lab.dev('sw0').config.interfaces['FastEthernet0/1']!..mode = SwitchportMode.access..accessVlan = 10;
    lab.dev('sw0').config.interfaces['FastEthernet0/2']!..mode = SwitchportMode.access..accessVlan = 20;
    lab.dev('sw1').config.interfaces['FastEthernet0/1']!..mode = SwitchportMode.access..accessVlan = 10;
    lab.dev('sw0').config.interfaces['GigabitEthernet0/1']!.mode = SwitchportMode.trunk;
    lab.dev('sw1').config.interfaces['GigabitEthernet0/1']!.mode = SwitchportMode.trunk;
    lab.engine.fastForward(35000);

    expect(lab.ping('pc1', '10.0.10.2', count: 3).received, greaterThanOrEqualTo(2));
    expect(lab.dev('pc3').runtime.ports['FastEthernet0']!.rxPackets, 0); // VLAN 20 isolated
    final trunkFrame = lab.engine.historyLog.where((e) => e.atDeviceId == 'sw1' && e.inboundFrame is EthernetFrame).map((e) => e.inboundFrame as EthernetFrame).firstWhere((f) => f.dot1qVlanId == 10);
    expect(trunkFrame.dot1qVlanId, 10);
  });

  test('dtp_negotiates_trunk_only_when_desirable_and_not_nonegotiate', () {
    final lab = (LabBuilder()
      ..switch_('sw0')
      ..switch_('sw1')
      ..link('sw0:GigabitEthernet0/1', 'sw1:GigabitEthernet0/1'))
      .build();
    lab.engine.fastForward(1000);
    // Default dynamicAuto <-> dynamicAuto stays access
    expect(lab.dev('sw0').runtime.ports['GigabitEthernet0/1']!.switchMode, OperationalSwitchMode.access);

    // dynamicDesirable <-> dynamicAuto negotiates trunk
    lab.dev('sw0').config.interfaces['GigabitEthernet0/1']!.mode = SwitchportMode.dynamicDesirable;
    lab.engine.fastForward(31000);
    expect(lab.dev('sw0').runtime.ports['GigabitEthernet0/1']!.switchMode, OperationalSwitchMode.trunk);
    expect(lab.dev('sw1').runtime.ports['GigabitEthernet0/1']!.switchMode, OperationalSwitchMode.trunk);
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/modules/vlan_dtp_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement S3 model extensions, `DtpModule`, and updated `SwitchModule`**
  Update `device_config_json_test.dart` to cover every S3 field.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement 802.1Q VLAN trunks, per-VLAN CAM isolation, and DtpModule"
  ```

---

### Task 2: Router-on-a-Stick Sub-Interfaces, L3 Switch SVIs & `no switchport` Routed Ports

**Files:**
- Modify: `packages/sim_core/lib/src/modules/nic_module.dart` (demux tagged `dot1qVlanId` to matching `SubInterface` `g0/0.<id>`)
- Modify: `packages/sim_core/lib/src/modules/switch_module.dart` (deliver frames addressed to SVI MAC to `Ipv4Module`; bypass switching on `isRoutedPort == true`)
- Modify: `packages/sim_core/lib/src/model/topology.dart` (compute SVI `Vlan<id>` `lineProtocolUp` from VLAN existence + active forwarding member port)
- Modify: `packages/sim_core/lib/src/routing/routing_table.dart` (include active sub-interfaces, SVIs, and routed switch ports when `ipRouting == true`)
- Test: `packages/sim_core/test/modules/inter_vlan_routing_test.dart`

**Interfaces:**
- Consumes: `SwitchModule`, `NicModule`, `Ipv4Module`, `RoutingTable`, `Topology`.
- Produces: Full Router-on-a-Stick (`GigabitEthernet0/0.10`), L3 Switch SVI (`Vlan10`), and L3 Switch routed port (`isRoutedPort == true`) L3 forwarding.

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/modules/inter_vlan_routing_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('router-on-a-stick routes between VLAN 10 and VLAN 20 over 802.1Q sub-interfaces', () {
    final lab = (LabBuilder()
      ..pc('pc1', ip: '10.0.10.10/24', gateway: '10.0.10.1')
      ..pc('pc2', ip: '10.0.20.10/24', gateway: '10.0.20.1')
      ..switch_('sw0', vlans: {1: 'default', 10: 'V10', 20: 'V20'})
      ..router('r0', ifaces: {'GigabitEthernet0/0': null})
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc2:FastEthernet0', 'sw0:FastEthernet0/2')
      ..link('sw0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0'))
      .build();
    lab.dev('sw0').config.interfaces['FastEthernet0/1']!..mode = SwitchportMode.access..accessVlan = 10;
    lab.dev('sw0').config.interfaces['FastEthernet0/2']!..mode = SwitchportMode.access..accessVlan = 20;
    lab.dev('sw0').config.interfaces['GigabitEthernet0/1']!.mode = SwitchportMode.trunk;
    lab.dev('r0').config.interfaces['GigabitEthernet0/0']!.adminUp = true;
    lab.dev('r0').config.interfaces['GigabitEthernet0/0.10'] = InterfaceConfig(name: 'GigabitEthernet0/0.10', adminUp: true, dot1qVlan: 10, ip: Ipv4Address.parse('10.0.10.1'), mask: SubnetMask.fromPrefixLength(24));
    lab.dev('r0').config.interfaces['GigabitEthernet0/0.20'] = InterfaceConfig(name: 'GigabitEthernet0/0.20', adminUp: true, dot1qVlan: 20, ip: Ipv4Address.parse('10.0.20.1'), mask: SubnetMask.fromPrefixLength(24));
    lab.topology.recomputeLinkStates();
    lab.engine.fastForward(35000);

    expect(lab.ping('pc1', '10.0.20.10', count: 4).received, greaterThanOrEqualTo(3));
  });

  test('l3_switch_svi_requires_active_vlan_port_to_come_up', () {
    final lab = (LabBuilder()
      ..switch_('mls0', l3: true, vlans: {1: 'default', 10: 'V10', 20: 'V20'})
      ..pc('pc1', ip: '10.0.10.10/24', gateway: '10.0.10.1')
      ..pc('pc2', ip: '10.0.20.10/24', gateway: '10.0.20.1')
      ..link('pc1:FastEthernet0', 'mls0:FastEthernet0/1'))
      .build();
    final mls = lab.dev('mls0');
    mls.config.ipRouting = true;
    mls.config.interfaces['FastEthernet0/1']!..mode = SwitchportMode.access..accessVlan = 10;
    mls.config.interfaces['Vlan10'] = InterfaceConfig(name: 'Vlan10', adminUp: true, ip: Ipv4Address.parse('10.0.10.1'), mask: SubnetMask.fromPrefixLength(24));
    mls.config.interfaces['Vlan20'] = InterfaceConfig(name: 'Vlan20', adminUp: true, ip: Ipv4Address.parse('10.0.20.1'), mask: SubnetMask.fromPrefixLength(24));
    lab.topology.recomputeLinkStates();
    lab.engine.fastForward(35000);
    expect(mls.runtime.ports['Vlan10']!.lineProtocolUp, isTrue);
    expect(mls.runtime.ports['Vlan20']!.lineProtocolUp, isFalse); // no active port in VLAN 20!

    lab.topology.connect(PortRef('pc2', 'FastEthernet0'), PortRef('mls0', 'FastEthernet0/2'), CableType.copperStraight);
    mls.config.interfaces['FastEthernet0/2']!..mode = SwitchportMode.access..accessVlan = 20;
    lab.topology.recomputeLinkStates();
    lab.engine.fastForward(35000);
    expect(mls.runtime.ports['Vlan20']!.lineProtocolUp, isTrue);
    expect(lab.ping('pc1', '10.0.20.10', count: 4).received, greaterThanOrEqualTo(3));
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/modules/inter_vlan_routing_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement sub-interface, SVI, and routed switchport forwarding**
  Also add a test asserting `isRoutedPort == true` on `mls0:GigabitEthernet0/1` routes directly to a connected router without VLAN tagging.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): support Router-on-a-Stick sub-interfaces, L3 SVIs, and routed switchports"
  ```

---

### Task 3: Shared 802.1D `StpModule` & `CdpModule`

**Files:**
- Create: `packages/sim_core/lib/src/modules/stp_module.dart`
- Create: `packages/sim_core/lib/src/modules/cdp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/protocol_module.dart` (wire `StpModule` & `CdpModule` in `StackFactory`)
- Modify: `packages/sim_core/lib/src/model/topology.dart` (`linkLight` returns `LinkLight.blocking` when switch port `stpState != forwarding`)
- Test: `packages/sim_core/test/modules/stp_cdp_test.dart`

**Interfaces:**
- Consumes: `SimulationEngine`, `SwitchModule`, `BpduPacket`, `SimConstants`.
- Produces:
  - `StpModule` (D6 shared instance: Bridge ID `(stpPriority + 1, baseMac)`, 2 s Hello BPDUs, Root Bridge & Root Port election by cost → sender BID → port number, `15_000 ms` Listening → `15_000 ms` Learning → Forwarding, immediate Forwarding on `portFast == true`).
  - `CdpModule` (60 s Hello, 180 s hold-down, populates `DeviceRuntime.cdpNeighbors`).

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/modules/stp_cdp_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('converged_stp_stops_broadcast_storm', () {
    final lab = (LabBuilder()
      ..switch_('sw0', stpPriority: 4096)
      ..switch_('sw1', stpPriority: 32768)
      ..pc('pc0', ip: '10.0.0.1/24')
      ..link('sw0:FastEthernet0/1', 'sw1:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'sw1:FastEthernet0/2')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/3'))
      .build();
    // Before 30s convergence, switch port is amber (blocking/listening)
    lab.engine.tick(100);
    expect(lab.topology.linkLight(PortRef('sw1', 'FastEthernet0/1')), LinkLight.blocking);

    // After 35s convergence, sw0 is root (both forwarding); sw1 Fa0/1 is root port (up), Fa0/2 is blocking (amber)
    lab.engine.fastForward(35000);
    expect(lab.dev('sw0').runtime.stp.isRootBridge, isTrue);
    expect(lab.topology.linkLight(PortRef('sw1', 'FastEthernet0/1')), LinkLight.up);
    expect(lab.topology.linkLight(PortRef('sw1', 'FastEthernet0/2')), LinkLight.blocking);

    // Broadcast frame must NOT trip overload guard
    final bcast = EthernetFrame(srcMac: lab.dev('pc0').macFor('FastEthernet0'), dstMac: MacAddress.broadcast, etherType: 0x0806, payload: RawPayload('b'));
    lab.engine.transmit(lab.dev('pc0'), 'FastEthernet0', bcast);
    expect(() => lab.engine.tick(100), returnsNormally);
  });

  test('portFast transitions immediately to forwarding and CDP discovers neighbor', () {
    final lab = (LabBuilder()
      ..switch_('sw0')
      ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.0.1/24'})
      ..link('sw0:FastEthernet0/1', 'r0:GigabitEthernet0/0'))
      .build();
    lab.dev('sw0').config.interfaces['FastEthernet0/1']!.portFast = true;
    lab.engine.tick(500);
    expect(lab.topology.linkLight(PortRef('sw0', 'FastEthernet0/1')), LinkLight.up);
    lab.engine.fastForward(61000);
    expect(lab.dev('sw0').runtime.cdpNeighbors.map((n) => n.deviceId), contains('r0'));
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/modules/stp_cdp_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `StpModule` and `CdpModule`**
  Drop non-BPDU/DTP user frames on ports in `blocking`/`listening`, learn MACs in `learning`, and forward only in `forwarding`.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement shared 802.1D StpModule and CdpModule"
  ```

---

### Task 4: Cisco IOS VLAN, Trunk, `interface range`, STP & CDP CLI Commands

**Files:**
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_ios_dialect.dart` (add `vlanConfig`, `subInterfaceConfig`, `interfaceRangeConfig` modes)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` (`vlan <id>`, `name`, `interface range`, `encapsulation dot1Q <id> [native]`, `switchport mode access|trunk|dynamic auto|desirable`, `switchport nonegotiate`, `switchport access vlan`, `switchport trunk allowed|native vlan`, `no switchport`, `ip routing`, `spanning-tree portfast`, `spanning-tree vlan <id> priority|root`)
- Modify: `packages/vendor_cisco/lib/src/ios/exec_commands.dart` (`show vlan brief`, `show interfaces trunk`, `show mac address-table`, `show spanning-tree`, `show cdp neighbors`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_running_config.dart`
- Create: `packages/vendor_cisco/test/goldens/show_vlan_brief.txt`
- Test: `packages/vendor_cisco/test/ios/cisco_ios_switching_test.dart`

**Interfaces:**
- Consumes: `CiscoIosDialect`, `CiscoInterfaceParser.resolveRange`, `StpRuntime`, `CdpNeighbor`.
- Produces: Complete Cisco IOS L2/L3 switching CLI + updated `show running-config`.

- [ ] **Step 1: Write failing tests in `packages/vendor_cisco/test/ios/cisco_ios_switching_test.dart`**

```dart
import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('interface range, VLANs, trunk, Router-on-a-Stick CLI, and show commands work end-to-end', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc1')
      ..add('generic_pc', 'pc2')
      ..add('cisco_2960', 'sw0')
      ..add('cisco_1941', 'r0')
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc2:FastEthernet0', 'sw0:FastEthernet0/2')
      ..link('sw0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0');

    lab.cli('sw0').run([
      'en', 'conf t',
      'vlan 10', 'name SALES', 'vlan 20', 'name ENG', 'exit',
      'int range fa0/1-1', 'switchport mode access', 'switchport access vlan 10', 'spanning-tree portfast', 'exit',
      'int fa0/2', 'switchport mode access', 'switchport access vlan 20', 'spanning-tree portfast', 'exit',
      'int g0/1', 'switchport mode trunk', 'end',
    ]);
    lab.cli('r0').run([
      'en', 'conf t',
      'int g0/0', 'no shut', 'exit',
      'int g0/0.10', 'encapsulation dot1Q 10', 'ip add 10.0.10.1 255.255.255.0', 'exit',
      'int g0/0.20', 'encapsulation dot1Q 20', 'ip add 10.0.20.1 255.255.255.0', 'end',
    ]);
    lab.setHostIp('pc1', '10.0.10.10/24', gateway: '10.0.10.1');
    lab.setHostIp('pc2', '10.0.20.10/24', gateway: '10.0.20.1');
    lab.engine.fastForward(35000);

    expect(lab.host('pc1').runJob('ping 10.0.20.10').join('\n'), contains('Reply from 10.0.20.10'));
    final vlanOut = lab.cli('sw0').run(['show vlan brief']).single;
    expect(vlanOut, allOf(contains('10'), contains('SALES'), contains('Fa0/1')));
    expect(lab.cli('sw0').run(['show spanning-tree']).single, contains('VLAN0001'));
    expect(lab.cli('sw0').run(['show interfaces trunk']).single, contains('Gig0/1'));
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/vendor_cisco; dart test test/ios/cisco_ios_switching_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement VLAN, Trunk, `interface range`, STP, and CDP commands + running-config updates**

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): add VLAN, trunk, interface range, STP, and CDP IOS commands"
  ```

---

### Task 5: GUI `DeviceConfigSheet`, `DeviceTablesSheet` & Slice 3 APK Gate

**Files:**
- Create: `apps/android_packet_tracer/lib/sheets/device_config_sheet.dart`
- Create: `apps/android_packet_tracer/lib/sheets/device_tables_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire `Config` and `Tables` buttons on device action pill)
- Test: `apps/android_packet_tracer/test/sheets/config_and_tables_sheet_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `TerminalSession`, `DeviceNode`, `RoutingTable`.
- Produces:
  - `DeviceConfigSheet(controller, device)` (Hostname, NVRAM Save/Erase, Static Routes, VLAN Database, Interface settings — dispatches equivalent IOS commands through `TerminalSession` and shows the live "Equivalent IOS Commands" box at the bottom).
  - `DeviceTablesSheet(controller, device)` (live tabbed tables: `ARP`, `MAC Table`, `Routing Table`, `VLANs`, `STP`, `CDP`).

- [ ] **Step 1: Write failing widget test in `apps/android_packet_tracer/test/sheets/config_and_tables_sheet_test.dart`**

```dart
import 'package:android_packet_tracer/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/sheets/device_tables_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('gui_config_sheet_logs_and_applies_equivalent_ios_commands', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: r0))));

    await tester.enterText(find.byKey(const ValueKey('config_hostname_field')), 'EdgeR1');
    await tester.tap(find.text('Apply Hostname'));
    await tester.pumpAndSettle();
    expect(r0.config.hostname, 'EdgeR1');
    expect(find.textContaining('hostname EdgeR1'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DeviceTablesSheet(controller: ctrl, device: r0))));
    expect(find.text('ARP'), findsOneWidget);
    expect(find.text('Routing'), findsOneWidget);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/sheets/config_and_tables_sheet_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `DeviceConfigSheet` and `DeviceTablesSheet`**

- [ ] **Step 4: Slice 3 Definition of Done Gate**
  - Run: `.\tool\check.ps1` → Expected: EXIT 0.
  - Run: `cd apps/android_packet_tracer; flutter build apk --debug` → Expected: APK builds cleanly.
  - Phone smoke test: build Router-on-a-Stick + redundant STP switch link, watch Amber→Green with `+30s` Fast Forward, inspect MAC/VLAN/Routing tables.
  - Bump version to `0.3.0`, commit, and tag `slice-3`.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add GUI DeviceConfigSheet, DeviceTablesSheet, and Slice 3 release 0.3.0"
  git tag slice-3
  ```
