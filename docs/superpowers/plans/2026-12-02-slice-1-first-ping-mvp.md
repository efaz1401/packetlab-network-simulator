# Slice 1: First Ping MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver a runnable **v0.1.0 Android APK** where a student places Cisco 1941/2911 routers, Catalyst 2960 switches, Hubs, and PCs on a touch canvas, wires Ethernet/Serial/Console cables, configures routers in a touch-first Cisco IOS CLI, and runs real `ping` and `tracert` across two routers with static routes.

**Architecture:** Builds the complete vertical spine across all 4 workspace packages (`sim_core`, `cli_framework`, `vendor_cisco`, `apps/android_packet_tracer`): deterministic discrete-event engine + `DeviceStack` (`HubModule`, `SwitchModule`, `NicModule`, `ArpModule`, `Ipv4Module`, `IcmpModule`), vendor-neutral `CommandTree` + `CliJob` async streaming + `VendorPlugin`, Cisco IOS core dialect + `HostCliSession`, and Flutter touch canvas + mobile IOS terminal + PC Desktop.

**Tech Stack:** Flutter `3.44.9`, Dart `3.12.2`, `package:test`, `flutter_test`, `collection`, Android SDK (`minSdk = 26`, `targetSdk = 35`).

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md) & [Master Plan](2026-12-02-android-packet-tracer-beta-master.md)

## Global Constraints

- Follow every constraint and the canonical Data Model Contract in [Master Plan](2026-12-02-android-packet-tracer-beta-master.md).
- Quote all filesystem paths in PowerShell/scripts because the workspace root contains a space (`packet tracer`).
- Every test command runs from its package directory; `.\tool\check.ps1` runs from repo root.

## Review Focus

1. **Hub broadcast loop must trip overload guard without freezing.** *(Pinned by Task 3 `hub_loop_trips_overload_guard`)*
2. **Serial WAN links route IPv4 via `HdlcFrame` without ARP and require DCE `clockRate`.** *(Pinned by Task 5 `serial_wan_link_routes_ipv4_without_arp`)*
3. **Cold ARP first ping produces `.!!!!` on routers and buffers/resolves cleanly on hosts.** *(Pinned by Task 5 `cold_arp_router_drops_first_echo_host_buffers`)*
4. **Overlapping subnets on two router interfaces are rejected cleanly.** *(Pinned by Task 5 `rejects_overlapping_subnets_on_router_interfaces`)*
5. **Multi-vendor isolation proven with a mock second vendor.** *(Pinned by Task 7 `second_vendor_router_pings_cisco_router_through_sim_core`)*

---

### Task 1: Toolchain Check, Dart Pub Workspace, `tool/check.ps1` & Network Value Types

**Files:**
- Create: `pubspec.yaml`
- Create: `analysis_options.yaml`
- Create: `tool/check.ps1`
- Create: `packages/sim_core/pubspec.yaml`
- Create: `packages/sim_core/lib/sim_core.dart`
- Create: `packages/sim_core/lib/src/net/network_types.dart`
- Test: `packages/sim_core/test/net/network_types_test.dart`

**Interfaces:**
- Consumes: Dart `^3.12.0`, `collection: ^1.19.0`, `test: ^1.25.0`.
- Produces:
  - `Ipv4Address(int raw)` — `.parse(String)`, `.toString()`, `.isBroadcast`, `.isMulticast`, `.isLoopback`, `.isApipa`, `operator &`, `operator |`
  - `SubnetMask(int raw)` — `.parse(String)`, `.fromPrefixLength(int)`, `.prefixLength`, `.wildcardMask`, `.networkOf(Ipv4Address)`, `.broadcastOf(Ipv4Address)`, `.contains(Ipv4Address net, Ipv4Address ip)`, `.overlaps(Ipv4Address ipA, SubnetMask maskA, Ipv4Address ipB, SubnetMask maskB)`
  - `MacAddress(List<int> bytes)` — `.parse(String)`, `.toCiscoString()`, `.isBroadcast`, `.isMulticast`, `MacAddress.broadcast`, `MacAddress.zero`, `MacAddress.forPort(String deviceId, String portName)`

- [ ] **Step 1: Verify local Flutter/Android SDK readiness**
  Run: `flutter doctor -v`
  Confirm Flutter `3.44.9`, Dart `3.12.2`, and Android SDK at `C:\Users\MSI\AppData\Local\Android\Sdk` (note any missing Android licenses to accept via `flutter doctor --android-licenses`).

- [ ] **Step 2: Create root `pubspec.yaml`, `analysis_options.yaml`, `tool/check.ps1`, and `packages/sim_core/pubspec.yaml`**
  - Root `pubspec.yaml`: `workspace: [packages/sim_core]` (extended as packages are added), `sdk: '^3.12.0'`.
  - `tool/check.ps1`: quotes `$PSScriptRoot`, runs `dart analyze` + `dart test` in each package under `packages/` and `flutter analyze` + `flutter test` in `apps/android_packet_tracer` (when present), exiting non-zero on first failure.
  - Run: `dart pub get` from repo root.

- [ ] **Step 3: Write failing tests in `packages/sim_core/test/net/network_types_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

void main() {
  test('ipv4 and subnet mask compute network, broadcast, containment, and overlap', () {
    final ip = Ipv4Address.parse('192.168.10.42');
    final mask = SubnetMask.parse('255.255.255.0');
    expect(mask.prefixLength, 24);
    expect(mask.networkOf(ip).toString(), '192.168.10.0');
    expect(mask.broadcastOf(ip).toString(), '192.168.10.255');
    expect(mask.contains(Ipv4Address.parse('192.168.10.0'), ip), isTrue);
    expect(SubnetMask.overlaps(ip, mask, Ipv4Address.parse('192.168.10.99'), SubnetMask.fromPrefixLength(25)), isTrue);
    expect(SubnetMask.overlaps(ip, mask, Ipv4Address.parse('192.168.11.1'), mask), isFalse);
    expect(() => SubnetMask.parse('255.0.255.0'), throwsFormatException);
  });

  test('mac address formats Cisco dotted-hex and derives deterministically per port', () {
    final mac = MacAddress.parse('00:30:a3:7a:e3:53');
    expect(mac.toCiscoString(), '0030.A37A.E353');
    expect(MacAddress.forPort('r0', 'GigabitEthernet0/0'), MacAddress.forPort('r0', 'GigabitEthernet0/0'));
    expect(MacAddress.forPort('r0', 'GigabitEthernet0/0'), isNot(MacAddress.forPort('r0', 'GigabitEthernet0/1')));
    expect(MacAddress.broadcast.isBroadcast, isTrue);
    expect(MacAddress.zero.toCiscoString(), '0000.0000.0000');
  });
}
```

- [ ] **Step 4: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/net/network_types_test.dart`
  Expected: FAIL (`sim_core.dart` missing).

- [ ] **Step 5: Implement `network_types.dart` and export from `packages/sim_core/lib/sim_core.dart`**
  Use FNV-1a 64-bit hash for `MacAddress.forPort` setting locally-administered unicast bit (`byte0 = (hash & 0xFE) | 0x02`) so MACs are stable across reloads and never multicast.

- [ ] **Step 6: Verify tests pass & commit**
  Run: `.\tool\check.ps1`
  Expected: EXIT 0, 2/2 tests PASS.
  ```bash
  git init
  git add pubspec.yaml analysis_options.yaml tool/check.ps1 packages/sim_core
  git commit -m "feat(sim_core): scaffold workspace, check script, and network value types"
  ```

---

### Task 2: `DeviceConfig`, `DeviceRuntime`, `DeviceNode`, `Topology`, `Link` & `LabBuilder`

**Files:**
- Create: `packages/sim_core/lib/src/model/enums.dart`
- Create: `packages/sim_core/lib/src/model/device_config.dart`
- Create: `packages/sim_core/lib/src/model/device_runtime.dart`
- Create: `packages/sim_core/lib/src/model/device_node.dart`
- Create: `packages/sim_core/lib/src/model/link.dart`
- Create: `packages/sim_core/lib/src/model/topology.dart`
- Modify: `packages/sim_core/lib/sim_core.dart`
- Create: `packages/sim_core/test/support/lab_builder.dart`
- Test: `packages/sim_core/test/model/device_config_json_test.dart`
- Test: `packages/sim_core/test/model/topology_test.dart`

**Interfaces:**
- Consumes: `Ipv4Address`, `SubnetMask`, `MacAddress` from Task 1.
- Produces:
  - Exact enums & classes from the Master Plan Canonical Data Model Contract (Slice 1 fields: `DeviceRole`, `PortMedia`, `CableType`, `LinkLight`, `ProtocolType`, `OsiAction`, `SimMode`, `PduDeliveryStatus`, `PortSpec`, `PortRef`, `InterfaceConfig`, `HostIpConfig`, `StaticRoute`, `LineConfig`, `CanvasNote`, `DeviceConfig`, `OperationalPortState`, `DeviceRuntime`, `DeviceNode`, `Link`, `Topology`).
  - `Topology.addDevice`, `removeDevice`, `connect(PortRef a, PortRef b, CableType cable) -> Link`, `disconnect(String linkId)`, `findPeer(PortRef ref)`, `recomputeLinkStates()`, `linkLight(PortRef ref) -> LinkLight`, `notes: List<CanvasNote>`.
  - `LabBuilder` test fixture (`pc`, `hub`, `switch_`, `router`, `route`, `link`, `build()`).

- [ ] **Step 1: Write failing tests in `device_config_json_test.dart` and `topology_test.dart`**

```dart
// packages/sim_core/test/model/device_config_json_test.dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

void main() {
  test('DeviceConfig copy and JSON round-trip preserve all fields', () {
    final cfg = DeviceConfig(
      hostname: 'R1',
      enableSecret: 'cisco',
      bannerMotd: 'Authorized Only',
      ipRouting: true,
      interfaces: {
        'GigabitEthernet0/0': InterfaceConfig(
          name: 'GigabitEthernet0/0',
          adminUp: true,
          ip: Ipv4Address.parse('192.168.1.1'),
          mask: SubnetMask.fromPrefixLength(24),
          description: 'LAN',
        ),
        'Serial0/0/0': InterfaceConfig(name: 'Serial0/0/0', adminUp: true, clockRate: 64000),
      },
      staticRoutes: [StaticRoute(network: Ipv4Address.parse('10.0.2.0'), mask: SubnetMask.fromPrefixLength(24), nextHop: Ipv4Address.parse('10.0.12.2'))],
      lines: {'con 0': LineConfig(password: 'class', login: true)},
    );
    final decoded = DeviceConfig.fromJson(cfg.toJson());
    expect(decoded.hostname, 'R1');
    expect(decoded.enableSecret, 'cisco');
    expect(decoded.interfaces['GigabitEthernet0/0']!.ip.toString(), '192.168.1.1');
    expect(decoded.interfaces['Serial0/0/0']!.clockRate, 64000);
    expect(decoded.staticRoutes.single.nextHop.toString(), '10.0.12.2');
    expect(decoded.lines['con 0']!.login, isTrue);
    final clone = cfg.copy()..hostname = 'R2';
    expect(cfg.hostname, 'R1');
    expect(clone.hostname, 'R2');
  });
}
```

```dart
// packages/sim_core/test/model/topology_test.dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('auto-choose picks straight vs cross-over, enforces single link per port, and computes link lights', () {
    final lab = LabBuilder()
      ..router('r0', ifaces: {})
      ..switch_('sw0')
      ..switch_('sw1')
      ..link('r0:GigabitEthernet0/0', 'sw0:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'sw1:FastEthernet0/1');
    final topo = lab.build().topology;
    final links = topo.links.values.toList();
    expect(links[0].cable, CableType.copperStraight);
    expect(links[1].cable, CableType.copperCross);
    expect(topo.linkLight(PortRef('r0', 'GigabitEthernet0/0')), LinkLight.down);
    topo.devices['r0']!.config.interfaces['GigabitEthernet0/0']!.adminUp = true;
    topo.recomputeLinkStates();
    expect(topo.linkLight(PortRef('r0', 'GigabitEthernet0/0')), LinkLight.up);
    expect(() => topo.connect(PortRef('r0', 'GigabitEthernet0/0'), PortRef('sw1', 'FastEthernet0/2'), CableType.autoChoose), throwsStateError);
  });

  test('serial DCE requires clockRate for lineProtocolUp', () {
    final lab = LabBuilder()
      ..router('r0', ifaces: {'Serial0/0/0': '10.0.12.1/30'})
      ..router('r1', ifaces: {'Serial0/0/0': '10.0.12.2/30'})
      ..link('r0:Serial0/0/0', 'r1:Serial0/0/0', cable: CableType.serialDce);
    final topo = lab.build().topology;
    expect(topo.linkLight(PortRef('r0', 'Serial0/0/0')), LinkLight.down);
    topo.devices['r0']!.config.interfaces['Serial0/0/0']!.clockRate = 64000;
    topo.recomputeLinkStates();
    expect(topo.linkLight(PortRef('r0', 'Serial0/0/0')), LinkLight.up);
    expect(topo.linkLight(PortRef('r1', 'Serial0/0/0')), LinkLight.up);
  });
}
```

- [ ] **Step 2: Run tests to verify failure**
  Run: `cd packages/sim_core; dart test test/model/`
  Expected: FAIL.

- [ ] **Step 3: Implement model classes, `Topology.recomputeLinkStates()`, and `LabBuilder`**
  - Keep `HostIpConfig` free of duplicate `ip`/`mask` (IP/mask live strictly in `interfaces['FastEthernet0']`).
  - `DeviceNode.reload()` replaces `config = (startupConfig ?? factoryConfig).copy()` and calls `runtime.clear()`.
  - `Topology.recomputeLinkStates()` populates `DeviceRuntime.ports[name].carrierUp` and `lineProtocolUp` (checking both peers powered on, `adminUp`, media match, and `clockRate != null` on `link.dce`).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement DeviceConfig/Runtime split, Topology, Link, and LabBuilder"
  ```

---

### Task 3: Discrete-Event `SimulationEngine`, `LinkFrame`, `DeviceStack` & `HubModule`

**Files:**
- Create: `packages/sim_core/lib/src/engine/sim_constants.dart`
- Create: `packages/sim_core/lib/src/pdu/link_frame.dart`
- Create: `packages/sim_core/lib/src/engine/frame_event.dart`
- Create: `packages/sim_core/lib/src/modules/protocol_module.dart`
- Create: `packages/sim_core/lib/src/modules/hub_module.dart`
- Create: `packages/sim_core/lib/src/engine/simulation_engine.dart`
- Modify: `packages/sim_core/lib/sim_core.dart`
- Test: `packages/sim_core/test/engine/simulation_engine_test.dart`

**Interfaces:**
- Consumes: `Topology`, `DeviceNode`, `PortRef`, `Link`, `MacAddress`, `ProtocolType`, `OsiAction`, `SimMode`.
- Produces:
  - `SimConstants` (exact PT 9.0.1 timer ms constants + `maxEventsPerStep = 5000`, `maxHistoryEvents = 1000`).
  - `sealed class LinkFrame` with `EthernetFrame(srcMac, dstMac, etherType, payload, {dot1qVlanId})` and `HdlcFrame(etherType, payload)`; `sealed class PduPayload` with `toHeaderFields() -> Map<String, String>`.
  - `SimulationOverloadException`, `OsiLayerStep`, `FrameEvent`, `SyslogMessage`.
  - `abstract interface class ProtocolModule`, `DeviceStack`, `StackFactory`, `HubModule`.
  - `SimulationEngine(Topology topology, {int seed = 42})` with `clockMs`, `mode`, `constantDelay`, `visibleFilters`, `historyLog`, `bufferFull`, `cursorIndex`, `syslogStream`, `schedule(int delayMs, void Function() fn)`, `scheduleTimer(...)`, `cancelTimer(...)`, `tick(int deltaMs)`, `fastForward([int deltaMs = 30000])`, `runUntil(bool Function() cond, {int maxMs = 60000})`, `transmit(DeviceNode sender, String portName, LinkFrame frame, ...)`, `powerCycleAll()`.

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/engine/simulation_engine_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('priority queue orders events deterministically and fastForward advances 30s', () {
    final engine = SimulationEngine(Topology());
    final seen = <String>[];
    engine.schedule(2000, () => seen.add('b'));
    engine.schedule(500, () => seen.add('a'));
    engine.schedule(35000, () => seen.add('c'));
    engine.fastForward(30000);
    expect(engine.clockMs, 30000);
    expect(seen, ['a', 'b']);
  });

  test('hub floods frame to all other up ports except ingress', () {
    final lab = (LabBuilder()
      ..hub('h0')
      ..pc('pc0', ip: '10.0.0.1/24')
      ..pc('pc1', ip: '10.0.0.2/24')
      ..link('pc0:FastEthernet0', 'h0:FastEthernet0')
      ..link('pc1:FastEthernet0', 'h0:FastEthernet1'))
      .build();
    final frame = EthernetFrame(srcMac: lab.dev('pc0').macFor('FastEthernet0'), dstMac: MacAddress.broadcast, etherType: 0x0806, payload: RawPayload('test'));
    lab.engine.transmit(lab.dev('pc0'), 'FastEthernet0', frame);
    lab.engine.tick(10);
    expect(lab.dev('pc1').runtime.ports['FastEthernet0']!.rxPackets, 1);
    expect(lab.dev('pc0').runtime.ports['FastEthernet0']!.rxPackets, 0);
  });

  test('hub_loop_trips_overload_guard', () {
    final lab = (LabBuilder()
      ..hub('h0')
      ..hub('h1')
      ..link('h0:FastEthernet0', 'h1:FastEthernet0')
      ..link('h0:FastEthernet1', 'h1:FastEthernet1'))
      .build();
    final frame = EthernetFrame(srcMac: MacAddress.forPort('h0', 'FastEthernet0'), dstMac: MacAddress.broadcast, etherType: 0x0806, payload: RawPayload('loop'));
    lab.engine.transmit(lab.dev('h0'), 'FastEthernet0', frame);
    expect(() => lab.engine.tick(1000), throwsA(isA<SimulationOverloadException>()));
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/engine/simulation_engine_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `SimConstants`, `LinkFrame`, `FrameEvent`, `DeviceStack`, `HubModule`, and `SimulationEngine`**
  Enforce `maxEventsPerStep = 5000` (throwing `SimulationOverloadException` and clearing the runaway batch) and `maxHistoryEvents = 1000` ring buffer (`bufferFull = true` on eviction).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement discrete-event SimulationEngine, LinkFrame, DeviceStack, and HubModule"
  ```

---

### Task 4: `SwitchModule` (CAM Learning/Aging), `NicModule` & `ArpModule`

**Files:**
- Create: `packages/sim_core/lib/src/pdu/arp_packet.dart`
- Create: `packages/sim_core/lib/src/modules/switch_module.dart`
- Create: `packages/sim_core/lib/src/modules/nic_module.dart`
- Create: `packages/sim_core/lib/src/modules/arp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/protocol_module.dart` (register in `StackFactory`)
- Modify: `packages/sim_core/lib/sim_core.dart`
- Test: `packages/sim_core/test/modules/switch_arp_test.dart`

**Interfaces:**
- Consumes: `SimulationEngine`, `DeviceStack`, `EthernetFrame`, `HdlcFrame`, `SimConstants`.
- Produces:
  - `ArpPacket(isRequest, senderMac, senderIp, targetMac, targetIp)`
  - `CamEntry(mac, vlanId, portName, learnedAtMs, isStatic)`, `ArpEntry(ip, mac, ifaceName, expiresAtMs)`, `PendingArp(...)`
  - `SwitchModule` (VLAN 1 CAM learning, 300 s aging, unknown-unicast/broadcast flood, known-unicast forward)
  - `NicModule` (checks destination MAC/broadcast/local, demuxes `0x0806` → `ArpModule`, `0x0800` → `Ipv4Module`; passes `HdlcFrame` `0x0800` straight to `Ipv4Module`)
  - `ArpModule.resolveAndSend(DeviceNode dev, String iface, Ipv4Address nextHop, Ipv4Packet pkt, SimulationEngine engine)`

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/modules/switch_arp_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('switch learns MAC, floods unknown unicast, then unicasts reply and ages out after 300s', () {
    final lab = (LabBuilder()
      ..switch_('sw0')
      ..pc('pc0', ip: '192.168.1.10/24')
      ..pc('pc1', ip: '192.168.1.11/24')
      ..pc('pc2', ip: '192.168.1.12/24')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/2')
      ..link('pc2:FastEthernet0', 'sw0:FastEthernet0/3'))
      .build();
    final m0 = lab.dev('pc0').macFor('FastEthernet0');
    final m1 = lab.dev('pc1').macFor('FastEthernet0');
    lab.engine.transmit(lab.dev('pc0'), 'FastEthernet0', EthernetFrame(srcMac: m0, dstMac: m1, etherType: 0x0800, payload: RawPayload('1')));
    lab.engine.tick(10);
    expect(lab.dev('sw0').runtime.cam[(1, m0)]?.portName, 'FastEthernet0/1');
    expect(lab.dev('pc2').runtime.ports['FastEthernet0']!.rxPackets, 1); // flooded

    // Reply from pc1 -> pc0 should be unicast (pc2 rx stays 1)
    lab.engine.transmit(lab.dev('pc1'), 'FastEthernet0', EthernetFrame(srcMac: m1, dstMac: m0, etherType: 0x0800, payload: RawPayload('2')));
    lab.engine.tick(10);
    expect(lab.dev('pc0').runtime.ports['FastEthernet0']!.rxPackets, 1);
    expect(lab.dev('pc2').runtime.ports['FastEthernet0']!.rxPackets, 1);

    // Aging after 300_000 ms
    lab.engine.fastForward(301000);
    expect(lab.dev('sw0').runtime.cam, isEmpty);
  });

  test('arp resolves MAC via broadcast request and unicast reply, expiring pending queue after 2s', () {
    final lab = (LabBuilder()
      ..switch_('sw0')
      ..pc('pc0', ip: '192.168.1.10/24')
      ..pc('pc1', ip: '192.168.1.11/24')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/2'))
      .build();
    final dummyIp = Ipv4Packet(srcIp: Ipv4Address.parse('192.168.1.10'), dstIp: Ipv4Address.parse('192.168.1.11'), ttl: 128, protocol: 1, payload: RawPayload('p'));
    lab.engine.stackFor('pc0').arp!.resolveAndSend(lab.dev('pc0'), 'FastEthernet0', Ipv4Address.parse('192.168.1.11'), dummyIp, lab.engine);
    lab.engine.tick(50);
    expect(lab.dev('pc0').runtime.arp[Ipv4Address.parse('192.168.1.11')]?.mac, lab.dev('pc1').macFor('FastEthernet0'));

    // Unreachable IP pending queue cleans up after 2s timeout
    final badIp = Ipv4Packet(srcIp: Ipv4Address.parse('192.168.1.10'), dstIp: Ipv4Address.parse('192.168.1.99'), ttl: 128, protocol: 1, payload: RawPayload('p'));
    lab.engine.stackFor('pc0').arp!.resolveAndSend(lab.dev('pc0'), 'FastEthernet0', Ipv4Address.parse('192.168.1.99'), badIp, lab.engine);
    lab.engine.tick(2500);
    expect(lab.dev('pc0').runtime.pendingArp, isEmpty);
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/modules/switch_arp_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `ArpPacket`, `SwitchModule`, `NicModule`, and `ArpModule`**
  - On ARP miss: PC/Server buffers the waiting packet (`pendingArp`, dropped after `2_000 ms` if unanswered); Router (`role == router || role == l3Switch`) sends ARP Request and **drops** the triggering packet (matching real Cisco IOS `.!!!!` first-ping behavior!).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement SwitchModule, NicModule, and ArpModule"
  ```

---

### Task 5: `Ipv4Module`, `RoutingTable`, `IcmpModule`, `PingJob` & `TracerouteJob`

**Files:**
- Create: `packages/sim_core/lib/src/pdu/ipv4_icmp_packet.dart`
- Create: `packages/sim_core/lib/src/routing/routing_table.dart`
- Create: `packages/sim_core/lib/src/modules/ipv4_module.dart`
- Create: `packages/sim_core/lib/src/modules/icmp_module.dart`
- Create: `packages/sim_core/lib/src/jobs/ping_traceroute_jobs.dart`
- Modify: `packages/sim_core/lib/src/modules/protocol_module.dart` (register `Ipv4Module`, `IcmpModule`)
- Modify: `packages/sim_core/lib/src/engine/simulation_engine.dart` (`startPing`, `startTraceroute`)
- Modify: `packages/sim_core/lib/sim_core.dart`
- Test: `packages/sim_core/test/modules/ipv4_icmp_routing_test.dart`

**Interfaces:**
- Consumes: `SimulationEngine`, `NicModule`, `ArpModule`, `EthernetFrame`, `HdlcFrame`, `StaticRoute`, `SubnetMask`.
- Produces:
  - `Ipv4Packet`, `IcmpPacket` (types: `8` Echo Request, `0` Echo Reply, `3` Dest Unreachable, `11` TTL Exceeded).
  - `RouteSource { connected, staticRoute, rip, ospf }`, `RouteEntry`, `RoutingTable.buildFor(DeviceNode, Topology)`, `RoutingTable.lookup(Ipv4Address dst)` (LPM → AD → metric, recursive next-hop resolution with depth cap `8`).
  - `RoutingTable.validateNoOverlap(DeviceNode dev, String ifaceName, Ipv4Address ip, SubnetMask mask) -> String?` (returns conflicting interface name if overlapping).
  - `PingJob` & `TracerouteJob` (implementing `SimJob`: stream progress events over virtual time, cancellable).

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/modules/ipv4_icmp_routing_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('cold_arp_router_drops_first_echo_host_buffers', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '192.168.1.10/24', gateway: '192.168.1.1')
      ..switch_('sw0')
      ..router('r0', ifaces: {'GigabitEthernet0/0': '192.168.1.1/24', 'GigabitEthernet0/1': '192.168.2.1/24'})
      ..pc('pc1', ip: '192.168.2.10/24', gateway: '192.168.2.1')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'pc1:FastEthernet0'))
      .build();

    // Cold ARP on r0->pc1 drops echo #1; echoes #2..#4 succeed!
    final pcRes = lab.ping('pc0', '192.168.2.10', count: 4);
    expect(pcRes.received, 3);
    expect(pcRes.lost, 1);

    // Second ping has warm ARP -> 4/4
    final warmRes = lab.ping('pc0', '192.168.2.10', count: 4);
    expect(warmRes.received, 4);

    // Router cold ping to fresh pc2 yields .!!!! (1 drop, 4 replies)
    final rLab = (LabBuilder()
      ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.0.1/24'})
      ..pc('pc2', ip: '10.0.0.2/24', gateway: '10.0.0.1')
      ..link('r0:GigabitEthernet0/0', 'pc2:FastEthernet0'))
      .build();
    final rRes = rLab.ping('r0', '10.0.0.2', count: 5);
    expect(rRes.pattern, '.!!!!');
  });

  test('serial_wan_link_routes_ipv4_without_arp', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '10.0.1.10/24', gateway: '10.0.1.1')
      ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.1.1/24', 'Serial0/0/0': '10.0.12.1/30'}, clockRates: {'Serial0/0/0': 64000})
      ..router('r1', ifaces: {'Serial0/0/0': '10.0.12.2/30', 'GigabitEthernet0/0': '10.0.2.1/24'})
      ..pc('pc1', ip: '10.0.2.10/24', gateway: '10.0.2.1')
      ..route('r0', '10.0.2.0/24', via: '10.0.12.2')
      ..route('r1', '10.0.1.0/24', via: '10.0.12.1')
      ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0')
      ..link('r0:Serial0/0/0', 'r1:Serial0/0/0', cable: CableType.serialDce)
      ..link('r1:GigabitEthernet0/0', 'pc1:FastEthernet0'))
      .build();
    final ping = lab.ping('pc0', '10.0.2.10', count: 4);
    expect(ping.received, greaterThanOrEqualTo(3));
    expect(lab.dev('r0').runtime.arp.containsKey(Ipv4Address.parse('10.0.12.2')), isFalse); // No ARP on Serial!
    final trace = lab.traceroute('pc0', '10.0.2.10');
    expect(trace.hops.map((h) => h.responderIp.toString()).toList(), ['10.0.1.1', '10.0.12.2', '10.0.2.10']);
  });

  test('routing loop terminates cleanly with ICMP TTL Exceeded', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '10.0.1.10/24', gateway: '10.0.1.1')
      ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.1.1/24', 'GigabitEthernet0/1': '10.0.12.1/30'})
      ..router('r1', ifaces: {'GigabitEthernet0/0': '10.0.12.2/30'})
      ..route('r0', '10.99.0.0/24', via: '10.0.12.2')
      ..route('r1', '10.99.0.0/24', via: '10.0.12.1')
      ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'r1:GigabitEthernet0/0'))
      .build();
    final res = lab.ping('pc0', '10.99.0.5', count: 2);
    expect(res.received, 0);
    expect(res.ttlExceededCount, greaterThan(0));
  });

  test('rejects_overlapping_subnets_on_router_interfaces', () {
    final lab = (LabBuilder()..router('r0', ifaces: {'GigabitEthernet0/0': '192.168.1.1/24'})).build();
    final conflict = RoutingTable.validateNoOverlap(lab.dev('r0'), 'GigabitEthernet0/1', Ipv4Address.parse('192.168.1.2'), SubnetMask.fromPrefixLength(24));
    expect(conflict, 'GigabitEthernet0/0');
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/modules/ipv4_icmp_routing_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `Ipv4Module`, `RoutingTable`, `IcmpModule`, `PingJob`, and `TracerouteJob`**
  - When egress port has `PortMedia.serial`, wrap directly in `HdlcFrame(etherType: 0x0800, payload: ipv4)` and call `engine.transmit` (no ARP!).
  - Support `StaticRoute` with `nextHop`, `exitInterface`, or both, resolving recursive next-hops up to depth 8.
  - Decrement TTL on forwarded packets (TTL 0 → emit ICMP Type 11 Code 0); no route → emit ICMP Type 3 Code 1.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement IPv4 LPM routing, Serial HDLC forwarding, ICMP, PingJob, and TracerouteJob"
  ```

---

### Task 6: `packages/cli_framework` — `CommandTree`, `CliJob`, `TerminalSession` & `VendorPlugin`

**Files:**
- Modify: `pubspec.yaml` (add `packages/cli_framework` to workspace)
- Create: `packages/cli_framework/pubspec.yaml`
- Create: `packages/cli_framework/lib/cli_framework.dart`
- Create: `packages/cli_framework/lib/src/arg_types.dart`
- Create: `packages/cli_framework/lib/src/command_tree.dart`
- Create: `packages/cli_framework/lib/src/cli_job.dart`
- Create: `packages/cli_framework/lib/src/terminal_session.dart`
- Create: `packages/cli_framework/lib/src/vendor_plugin.dart`
- Test: `packages/cli_framework/test/command_tree_and_session_test.dart`

**Interfaces:**
- Consumes: `sim_core` (`DeviceNode`, `Topology`, `SimulationEngine`, `Ipv4Address`, `SubnetMask`).
- Produces:
  - `CommandTree`, `CommandNode`, `MatchStatus { exact, ambiguous, invalid, incomplete }`, `CommandMatchResult` (with `formatInvalidCaret(String input, {required int promptLength})`), `TabCompleteResult`, `CliHelpItem`.
  - `CliJob` (streams lines from async engine jobs; `cancel()` on `Ctrl+C`).
  - `TerminalSession` with `prompt`, `outputLines` (capped at `2000`), `isJobRunning`, `executeLine(String)`, `pasteLines(String multiline)`, `tabComplete(String)`, `contextHelp(String)`, `ctrlZ()`, `ctrlC()`, `historyUp()`, `historyDown()`, `onChanged` stream.
  - `DeviceTemplate`, `CliDialect`, `VendorPlugin`, `VendorRegistry`.

- [ ] **Step 1: Add `packages/cli_framework` to workspace, run `dart pub get`, and write failing tests**

```dart
import 'package:cli_framework/cli_framework.dart';
import 'package:test/test.dart';

void main() {
  test('matches shortest prefix, flags ambiguity, aligns ^ caret, and provides Tab/? help', () {
    final tree = CommandTree([
      CommandNode.keyword('show', help: 'Show system info', children: [
        CommandNode.keyword('ip', help: 'IP status', children: [
          CommandNode.keyword('interface', help: 'Interface IP', children: [
            CommandNode.keyword('brief', help: 'Brief summary', handler: (_, __) => 'BRIEF'),
          ]),
        ]),
        CommandNode.keyword('interfaces', help: 'All interfaces', handler: (_, __) => 'ALL'),
      ]),
    ]);
    expect(tree.match(['sh', 'ip', 'int', 'br']).status, MatchStatus.exact);
    expect(tree.complete('sh ip int br').completedText, 'show ip interface brief ');
    expect(tree.helpFor('sh ').map((h) => h.token), containsAll(['ip', 'interfaces']));

    final ambig = tree.match(['sh', 'i']);
    expect(ambig.status, MatchStatus.ambiguous);
    expect(ambig.errorMessage('sh i'), '% Ambiguous command: "sh i"');

    final inv = tree.match(['sh', 'zebra']);
    expect(inv.status, MatchStatus.invalid);
    final caretOut = inv.formatInvalidCaret('sh zebra', promptLength: 7); // 'Router#' + 'sh ' = 10 spaces
    expect(caretOut.split('\n').first.indexOf('^'), 10);
    expect(caretOut, contains("% Invalid input detected at '^' marker."));
  });

  test('scrollback_capped_at_2000_lines', () {
    final session = TerminalSession.forTesting();
    for (var i = 0; i < 2500; i++) {
      session.appendOutput('line $i');
    }
    expect(session.outputLines.length, 2000);
    expect(session.outputLines.last, 'line 2499');
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/cli_framework; dart test`
  Expected: FAIL.

- [ ] **Step 3: Implement `cli_framework` classes**
  Support `TerminalSession.pasteLines(String text)` (splits `\r?\n`, ignores blank lines, feeds each line sequentially, stops cleanly if an interactive password prompt or async `CliJob` starts).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add pubspec.yaml packages/cli_framework
  git commit -m "feat(cli_framework): implement CommandTree, async CliJob, TerminalSession, and VendorPlugin"
  ```

---

### Task 7: `packages/vendor_cisco` Catalog, Interface Parser, Config Renderer & Multi-Vendor Proof Test

**Files:**
- Modify: `pubspec.yaml` (add `packages/vendor_cisco` to workspace)
- Create: `packages/vendor_cisco/pubspec.yaml`
- Create: `packages/vendor_cisco/lib/vendor_cisco.dart`
- Create: `packages/vendor_cisco/lib/src/catalog/cisco_catalog.dart`
- Create: `packages/vendor_cisco/lib/src/ios/cisco_interface_parser.dart`
- Create: `packages/vendor_cisco/lib/src/ios/cisco_running_config.dart`
- Test: `packages/vendor_cisco/test/catalog/cisco_catalog_and_multivendor_test.dart`

**Interfaces:**
- Consumes: `sim_core`, `cli_framework` (`VendorPlugin`, `VendorRegistry`, `DeviceTemplate`).
- Produces:
  - `CiscoVendorPlugin` (`vendorId: 'cisco'`, 7 templates: `cisco_1941` [2×GE + 2×Serial pre-installed + Console0], `cisco_2911` [3×GE + 2×Serial + Console0], `cisco_2960` [24×FE + 2×GE + Console0], `cisco_3560` [L3, 24×FE + 2×GE + Console0], `generic_pc` [FastEthernet0 + RS232], `generic_server` [FastEthernet0], `generic_hub` [FastEthernet0..5]).
  - `CiscoInterfaceParser.resolve(DeviceNode, String raw)` & `.resolveRange(DeviceNode, String rangeExpr) -> List<String>`.
  - `CiscoRunningConfigRenderer.render(DeviceNode) -> String`.

- [ ] **Step 1: Add `packages/vendor_cisco` to workspace, run `dart pub get`, and write failing tests**

```dart
import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';
import 'package:test/test.dart';

void main() {
  test('Cisco catalog instantiates 7 templates with deterministic MACs and pre-installed Serial ports', () {
    final cisco = CiscoVendorPlugin();
    expect(cisco.deviceTemplates.length, 7);
    final r0 = cisco.instantiate('cisco_1941', id: 'r0', displayName: 'Router0', x: 0, y: 0);
    expect(r0.ports.map((p) => p.name), ['GigabitEthernet0/0', 'GigabitEthernet0/1', 'Serial0/0/0', 'Serial0/0/1', 'Console0']);
    expect(r0.config.interfaces['GigabitEthernet0/0']!.adminUp, isFalse);
    expect(CiscoInterfaceParser.resolve(r0, 'g0/0'), 'GigabitEthernet0/0');
    expect(CiscoInterfaceParser.resolve(r0, 's0/0/0'), 'Serial0/0/0');
    expect(CiscoInterfaceParser.resolve(r0, 'g0/9'), isNull);
  });

  test('second_vendor_router_pings_cisco_router_through_sim_core', () {
    // Register CiscoVendorPlugin AND a minimal inline FakeMicroOsPlugin (`set ip <if> <ip>/<prefix>`)
    // Connect Cisco 1941 (10.0.0.1/24) to FakeMicroOs router (10.0.0.2/24), configure each via its own VendorPlugin, and ping across sim_core.
    final cisco = CiscoVendorPlugin();
    final micro = FakeMicroOsPlugin();
    final topo = Topology();
    final rCisco = cisco.instantiate('cisco_1941', id: 'r0', displayName: 'CiscoR0', x: 0, y: 0);
    final rMicro = micro.instantiate('micro_r1', id: 'm0', displayName: 'MicroR0', x: 100, y: 0);
    topo..addDevice(rCisco)..addDevice(rMicro);
    topo.connect(PortRef('r0', 'GigabitEthernet0/0'), PortRef('m0', 'eth0'), CableType.autoChoose);
    rCisco.config.interfaces['GigabitEthernet0/0']!
      ..ip = Ipv4Address.parse('10.0.0.1')
      ..mask = SubnetMask.fromPrefixLength(24)
      ..adminUp = true;
    rMicro.config.interfaces['eth0']!
      ..ip = Ipv4Address.parse('10.0.0.2')
      ..mask = SubnetMask.fromPrefixLength(24)
      ..adminUp = true;
    topo.recomputeLinkStates();
    final engine = SimulationEngine(topo);
    final job = engine.startPing('m0', Ipv4Address.parse('10.0.0.1'), count: 4);
    engine.runUntil(() => job.isDone);
    expect(job.result.received, greaterThanOrEqualTo(3));
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/vendor_cisco; dart test test/catalog/`
  Expected: FAIL.

- [ ] **Step 3: Implement `CiscoVendorPlugin`, `CiscoInterfaceParser`, and `CiscoRunningConfigRenderer`**
  Ensure `CiscoRunningConfigRenderer` renders clean, authentic Cisco IOS `show running-config` output directly from `DeviceConfig` (including obfuscated Type 7 passwords when `passwordEncryption == true`).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add pubspec.yaml packages/vendor_cisco
  git commit -m "feat(vendor_cisco): add Cisco catalog, interface parser, running-config renderer, and multi-vendor test"
  ```

---

### Task 8: `CiscoIosDialect` Core Modes, Passwords, Static Goldens & `CiscoLab` Fixture

**Files:**
- Create: `packages/vendor_cisco/lib/src/ios/cisco_ios_dialect.dart`
- Create: `packages/vendor_cisco/lib/src/ios/exec_commands.dart`
- Create: `packages/vendor_cisco/lib/src/ios/config_commands.dart`
- Modify: `packages/vendor_cisco/lib/src/catalog/cisco_catalog.dart` (wire `createCliDialect`)
- Create: `packages/vendor_cisco/test/support/cisco_lab.dart`
- Create: `packages/vendor_cisco/test/goldens/show_ip_int_brief.txt`
- Create: `packages/vendor_cisco/test/goldens/show_ip_route.txt`
- Test: `packages/vendor_cisco/test/ios/cisco_ios_core_test.dart`

**Interfaces:**
- Consumes: `CommandTree`, `TerminalSession`, `CiscoInterfaceParser`, `CiscoRunningConfigRenderer`, `SimulationEngine`, `RoutingTable`.
- Produces:
  - `CiscoIosDialect` modes: `userExec` (`>`), `privExec` (`#`), `globalConfig` (`(config)#`), `interfaceConfig` (`(config-if)#`), `lineConfig` (`(config-line)#`), plus interactive `Password:` auth state for `enable secret`/`enable password` and `line con 0` `login`.
  - Commands: `enable`, `disable`, `configure terminal`, `exit`, `end`, `hostname`, `enable secret`, `enable password`, `service password-encryption`, `banner motd`, `no ip domain-lookup`, `interface <if>`, `ip address <ip> <mask>`, `no ip address`, `shutdown`, `no shutdown`, `description`, `clock rate`, `ip route`, `no ip route`, `ip default-gateway`, `line con 0`, `line vty 0 4`, `password`, `login`, `ping`, `traceroute`, `show ip interface brief`, `show interfaces`, `show ip route`, `show arp`, `show running-config`, `show startup-config`, `show version`, `copy running-config startup-config` (`wr`), `erase startup-config`, `reload`, `do <exec-cmd>`.

- [ ] **Step 1: Capture static golden outputs from Packet Tracer 9.0.1 (or create normalized golden fixtures)**
  Save static normalized command outputs (`show_ip_int_brief.txt`, `show_ip_route.txt` — command output only, zero Cisco copyright/boot banners) in `packages/vendor_cisco/test/goldens/`.

- [ ] **Step 2: Write failing tests in `packages/vendor_cisco/test/ios/cisco_ios_core_test.dart`**

```dart
import 'dart:io';
import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('configures router via abbreviated IOS commands, matches golden show ip int brief, and handles do/wr/reload', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r0')
      ..add('cisco_2960', 'sw0')
      ..link('r0:GigabitEthernet0/0', 'sw0:FastEthernet0/1');
    final out = lab.cli('r0').run([
      'en',
      'conf t',
      'hostname R1',
      'int g0/0',
      'ip add 192.168.1.1 255.255.255.0',
      'no shut',
      'do sh ip int br',
      'end',
      'wr',
    ]);
    expect(out.join('\n'), contains('%LINK-5-CHANGED: Interface GigabitEthernet0/0, changed state to up'));
    expect(lab.cli('r0').prompt, 'R1#');

    // Overlapping subnet on g0/1 must fail cleanly
    final overlap = lab.cli('r0').run(['conf t', 'int g0/1', 'ip add 192.168.1.2 255.255.255.0', 'end']);
    expect(overlap.join('\n'), contains('% 192.168.1.0 overlaps with GigabitEthernet0/0'));

    // Unsaved hostname change lost on reload; saved R1 + g0/0 IP preserved
    lab.cli('r0').run(['conf t', 'hostname UNSAVED', 'end', 'reload']);
    expect(lab.dev('r0').config.hostname, 'R1');
    expect(lab.dev('r0').config.interfaces['GigabitEthernet0/0']!.ip.toString(), '192.168.1.1');

    // Golden check
    final brief = lab.normalizeIos(lab.cli('r0').run(['show ip interface brief']).single);
    final golden = File('test/goldens/show_ip_int_brief.txt').readAsStringSync().trim();
    expect(brief, golden);
  });

  test('enable secret gates Privileged EXEC with Password prompt and rejects bad secrets', () {
    final lab = CiscoLab()..add('cisco_1941', 'r0');
    lab.cli('r0').run(['en', 'conf t', 'enable secret class', 'end', 'disable']);
    expect(lab.cli('r0').prompt, 'Router>');
    lab.cli('r0').run(['enable']);
    expect(lab.cli('r0').prompt, 'Password: ');
    final wrong = lab.cli('r0').run(['wrong1', 'wrong2', 'wrong3']);
    expect(wrong.join('\n'), contains('% Bad secrets'));
    expect(lab.cli('r0').prompt, 'Router>');
    lab.cli('r0').run(['enable', 'class']);
    expect(lab.cli('r0').prompt, 'Router#');
  });
}
```

- [ ] **Step 3: Run test to verify failure**
  Run: `cd packages/vendor_cisco; dart test test/ios/cisco_ios_core_test.dart`
  Expected: FAIL.

- [ ] **Step 4: Implement `CiscoIosDialect`, `exec_commands.dart`, `config_commands.dart`, and `CiscoLab`**
  Write an original educational boot banner (`Android Packet Tracer Beta — Simulated IOS Engine`). Wire `ping` and `traceroute` to `SimulationEngine.startPing` / `startTraceroute` as async `CliJob`s streaming `.!!!!` / hop lines.

- [ ] **Step 5: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): implement CiscoIosDialect core modes, password auth, and golden tests"
  ```

---

### Task 9: `HostCliSession` & Slice 1 Headless Multi-Router Lab Verification

**Files:**
- Create: `packages/vendor_cisco/lib/src/host/host_cli_session.dart`
- Modify: `packages/vendor_cisco/lib/vendor_cisco.dart`
- Test: `packages/vendor_cisco/test/host/slice1_end_to_end_lab_test.dart`

**Interfaces:**
- Consumes: `SimulationEngine`, `Topology`, `DeviceNode`, `CliJob`.
- Produces:
  - `HostCliSession(DeviceNode host, Topology topo, SimulationEngine engine)` supporting `help`/`?`, `ipconfig`, `ipconfig /all`, `ping <ip>`, `tracert <ip>`, `arp -a`.

- [ ] **Step 1: Write failing test in `packages/vendor_cisco/test/host/slice1_end_to_end_lab_test.dart`**

```dart
import 'package:test/test.dart';
import 'package:sim_core/sim_core.dart';
import '../support/cisco_lab.dart';

void main() {
  test('two-router Serial WAN lab configured purely via Cisco IOS CLI passes PC ping, tracert, and arp -a', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc0')
      ..add('cisco_2960', 'sw0')
      ..add('cisco_1941', 'r0')
      ..add('cisco_1941', 'r1')
      ..add('generic_pc', 'pc1')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'r0:GigabitEthernet0/0')
      ..link('r0:Serial0/0/0', 'r1:Serial0/0/0', cable: CableType.serialDce)
      ..link('r1:GigabitEthernet0/0', 'pc1:FastEthernet0');

    lab.setHostIp('pc0', '10.0.1.10/24', gateway: '10.0.1.1');
    lab.setHostIp('pc1', '10.0.2.10/24', gateway: '10.0.2.1');
    lab.cli('r0').run(['en', 'conf t', 'int g0/0', 'ip add 10.0.1.1 255.255.255.0', 'no shut', 'int s0/0/0', 'ip add 10.0.12.1 255.255.255.252', 'clock rate 64000', 'no shut', 'exit', 'ip route 10.0.2.0 255.255.255.0 10.0.12.2', 'end']);
    lab.cli('r1').run(['en', 'conf t', 'int s0/0/0', 'ip add 10.0.12.2 255.255.255.252', 'no shut', 'int g0/0', 'ip add 10.0.2.1 255.255.255.0', 'no shut', 'exit', 'ip route 10.0.1.0 255.255.255.0 10.0.12.1', 'end']);

    final pingOut = lab.host('pc0').runJob('ping 10.0.2.10').join('\n');
    expect(pingOut, contains('Reply from 10.0.2.10'));
    final traceOut = lab.host('pc0').runJob('tracert 10.0.2.10').join('\n');
    expect(traceOut, allOf(contains('10.0.1.1'), contains('10.0.12.2'), contains('10.0.2.10')));
    expect(lab.host('pc0').run(['arp -a']).join('\n'), contains('10.0.1.1'));
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/vendor_cisco; dart test test/host/slice1_end_to_end_lab_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `HostCliSession`**
  Format `ipconfig`, `arp -a`, `ping`, and `tracert` cleanly in standard Packet Tracer PC Command Prompt style.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): implement HostCliSession and Slice 1 end-to-end lab test"
  ```

---

### Task 10: Flutter App Scaffold, `WorkspaceController` (with Undo Delete) & Material 3 Theme

**Files:**
- Modify: `pubspec.yaml` (add `apps/android_packet_tracer`)
- Create: `apps/android_packet_tracer/` (via `flutter create`)
- Modify: `apps/android_packet_tracer/pubspec.yaml`
- Modify: `apps/android_packet_tracer/android/app/build.gradle.kts` (`minSdk = 26`, `targetSdk = 35`, `compileSdk = 35`)
- Modify: `apps/android_packet_tracer/android/app/src/main/AndroidManifest.xml` (label `"Android Packet Tracer Beta"`, remove `INTERNET` permission)
- Create: `apps/android_packet_tracer/lib/state/workspace_controller.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart`
- Test: `apps/android_packet_tracer/test/state/workspace_controller_test.dart`

**Interfaces:**
- Consumes: `sim_core`, `cli_framework`, `vendor_cisco`.
- Produces:
  - `enum WorkspaceTool { select, wire, delete, note, simplePdu }`
  - `WorkspaceController` (`ChangeNotifier`, owned by root `StatefulWidget` so rotation never recreates it) with `addDeviceFromTemplate`, `moveDevice`, `deleteDeviceWithUndo(String id) -> UndoAction`, `undoLastDelete()`, `connectPorts`, `disconnectLink`, `addNote`, `showPortLabels` toggle, `terminalFor(id)`, `hostCliFor(id)`, `isDirty`, `overloadWarning`.

- [ ] **Step 1: Scaffold Flutter app & configure Android SDK/Manifest**
  Run: `flutter create --org com.aptbeta --project-name android_packet_tracer --platforms android,windows apps/android_packet_tracer`
  Add `resolution: workspace` and path deps on `sim_core`, `cli_framework`, `vendor_cisco`. Ensure `android/local.properties` sets `sdk.dir=C:\\Users\\MSI\\AppData\\Local\\Android\\Sdk`. Run `flutter pub get`.

- [ ] **Step 2: Write failing test in `apps/android_packet_tracer/test/state/workspace_controller_test.dart`**

```dart
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('delete_device_can_be_undone_restoring_links', () {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    final sw0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(250, 100));
    ctrl.connectPorts(PortRef(r0.id, 'GigabitEthernet0/0'), PortRef(sw0.id, 'FastEthernet0/1'), CableType.autoChoose);
    expect(ctrl.topology.links.length, 1);

    ctrl.deleteDeviceWithUndo(r0.id);
    expect(ctrl.topology.devices.containsKey(r0.id), isFalse);
    expect(ctrl.topology.links, isEmpty);

    ctrl.undoLastDelete();
    expect(ctrl.topology.devices.containsKey(r0.id), isTrue);
    expect(ctrl.topology.links.length, 1);
    ctrl.dispose();
  });
}
```

- [ ] **Step 3: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/state/workspace_controller_test.dart`
  Expected: FAIL.

- [ ] **Step 4: Implement `WorkspaceController` and Material 3 `main.dart`**
  Catch `SimulationOverloadException` inside the 50 ms realtime ticker, pause ticking, and expose `overloadWarning` banner text (`"Too many events (possible broadcast storm). Simulation paused."`).

- [ ] **Step 5: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add pubspec.yaml apps/android_packet_tracer
  git commit -m "feat(app): scaffold Flutter app, Android SDK config, and WorkspaceController with undo"
  ```

---

### Task 11: Touch `TopologyCanvas`, Port Labels, Tap-a-Cable Sheet, Notes, Component Drawer & Wiring

**Files:**
- Create: `apps/android_packet_tracer/lib/canvas/device_icons_painter.dart`
- Create: `apps/android_packet_tracer/lib/canvas/topology_canvas.dart`
- Create: `apps/android_packet_tracer/lib/sheets/component_drawer_sheet.dart`
- Create: `apps/android_packet_tracer/lib/sheets/port_picker_sheet.dart`
- Create: `apps/android_packet_tracer/lib/sheets/cable_inspect_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart`
- Test: `apps/android_packet_tracer/test/canvas/topology_and_wiring_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `Topology`, `DeviceNode`, `Link`, `LinkLight`, `CanvasNote`.
- Produces:
  - `TopologyCanvas` (pan/zoom `InteractiveViewer`, per-device drag without fighting canvas pan, Green/Red/Amber/Black link lights, `showPortLabels` toggle, tap-a-cable hit-testing opening `CableInspectSheet`, movable `CanvasNote` pills, contextual floating action pill with Delete → Undo SnackBar).
  - `ComponentDrawerSheet` (searchable Cisco devices & cables), `PortPickerSheet` (disables occupied/incompatible ports).

- [ ] **Step 1: Write failing widget tests in `apps/android_packet_tracer/test/canvas/topology_and_wiring_test.dart`**

```dart
import 'package:android_packet_tracer/canvas/topology_canvas.dart';
import 'package:android_packet_tracer/sheets/component_drawer_sheet.dart';
import 'package:android_packet_tracer/sheets/port_picker_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets('dragging device moves coordinates cleanly and search drawer filters templates', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(200, 200));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TopologyCanvas(controller: ctrl, onOpenCli: (_) {}, onOpenDesktop: (_) {}, onStartWire: (_) {}, onTapCable: (_) {}))));
    await tester.drag(find.byKey(ValueKey('device_node_${r0.id}')), const Offset(60, 40));
    await tester.pumpAndSettle();
    expect(ctrl.topology.devices[r0.id]!.x, closeTo(260, 5));

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ComponentDrawerSheet(controller: ctrl, onPicked: () {}))));
    await tester.enterText(find.byType(TextField), '2960');
    await tester.pumpAndSettle();
    expect(find.text('Catalyst 2960'), findsOneWidget);
    expect(find.text('Cisco 1941'), findsNothing);
    ctrl.dispose();
  });

  testWidgets('port picker disables occupied ports and hides incompatible media', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    final sw0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(250, 100));
    ctrl.connectPorts(PortRef(r0.id, 'GigabitEthernet0/0'), PortRef(sw0.id, 'FastEthernet0/1'), CableType.copperStraight);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PortPickerSheet(device: r0, topology: ctrl.topology, cableType: CableType.copperStraight))));
    final occupiedTile = tester.widget<ListTile>(find.ancestor(of: find.text('GigabitEthernet0/0'), matching: find.byType(ListTile)));
    expect(occupiedTile.enabled, isFalse);
    expect(find.text('Console0'), findsNothing); // incompatible with copper cable
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/canvas/topology_and_wiring_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `TopologyCanvas`, painters, `ComponentDrawerSheet`, `PortPickerSheet`, and `CableInspectSheet`**
  Render cable lines with point-to-segment tap detection (18 dp touch slop) opening `CableInspectSheet` (`Disconnect` button + status summary), and toggleable port labels (`Gig0/0`, `Fa0/1`).

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): implement TopologyCanvas, port labels, tap-a-cable, notes, and wiring sheets"
  ```

---

### Task 12: Touch Cisco `IosTerminalSheet`, `PcDesktopSheet` & Slice 1 Debug APK Verification

**Files:**
- Create: `apps/android_packet_tracer/lib/terminal/ios_terminal_sheet.dart`
- Create: `apps/android_packet_tracer/lib/desktop/pc_desktop_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/main.dart` (wire CLI, PC Desktop, Undo SnackBar)
- Test: `apps/android_packet_tracer/test/terminal/terminal_and_desktop_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `TerminalSession`, `HostCliSession`, `Topology.findPeer`.
- Produces:
  - `IosTerminalSheet` (dark monospace output, `viewInsets.bottom` keyboard padding, pinned accessory bar `[Tab] [?] [/] [↑] [↓] [Ctrl+C] [Ctrl+Z] [conf t] [no shut] [sh ip int br] [do wr]`, Paste Multi-Line Config dialog, landscape-friendly).
  - `PcDesktopSheet` (`IP Configuration` with classful mask auto-fill, `Command Prompt`, `Console Terminal` requiring a `CableType.console` link from `RS232` to a Cisco `Console0`).

- [ ] **Step 1: Write failing widget tests in `apps/android_packet_tracer/test/terminal/terminal_and_desktop_test.dart`**

```dart
import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/terminal/ios_terminal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('IOS accessory bar triggers Tab completion, quick macros, and multi-line paste', (tester) async {
    final ctrl = WorkspaceController();
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: IosTerminalSheet(controller: ctrl, device: r0))));

    await tester.enterText(find.byKey(const ValueKey('cli_input_field')), 'en');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('conf t'));
    await tester.pumpAndSettle();
    expect(ctrl.terminalFor(r0.id).prompt, 'Router(config)#');

    await tester.enterText(find.byKey(const ValueKey('cli_input_field')), 'ho');
    await tester.tap(find.text('Tab'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const ValueKey('cli_input_field')));
    expect(field.controller!.text, 'hostname ');

    ctrl.terminalFor(r0.id).pasteLines('hostname LAB1\nint g0/0\nip add 10.0.0.1 255.255.255.0\nno shut\nend');
    expect(r0.config.hostname, 'LAB1');
    ctrl.dispose();
  });

  testWidgets('PC Console Terminal requires a Console cable on RS232', (tester) async {
    final ctrl = WorkspaceController();
    final pc0 = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', const Offset(100, 100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0))));
    await tester.tap(find.text('Terminal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Connect a Console cable'), findsOneWidget);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/terminal/terminal_and_desktop_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `IosTerminalSheet` and `PcDesktopSheet`**
  Disable text input (except `Ctrl+C` accessory button) while `session.isJobRunning == true`.

- [ ] **Step 4: Slice 1 Definition of Done Gate**
  - Run: `.\tool\check.ps1` → Expected: EXIT 0 (all tests across all 4 packages PASS).
  - Run: `cd apps/android_packet_tracer; flutter build apk --debug` → Expected: `app-debug.apk` built cleanly.
  - Phone smoke test: place 2×1941 + 2960 + 2×PC, wire Serial + Copper, configure via mobile IOS CLI, verify `ping` and `tracert` succeed.
  - Bump version to `0.1.0`, commit, and tag `slice-1`.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add touch IOS terminal, PC desktop, and Slice 1 MVP release 0.1.0"
  git tag slice-1
  ```
