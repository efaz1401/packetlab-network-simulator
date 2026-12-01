# Slice 5: Dynamic Routing (RIPv2 & Single-Area OSPF) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver **v0.5.0** adding RIPv2 and single-area point-to-point OSPF (D7) dynamic routing protocols, full Cisco IOS `router rip` and `router ospf` CLI modes, `show ip protocols` / `show ip ospf neighbor` / `show ip route` (`R` and `O` codes), and multi-router failover convergence.

**Architecture:** Extends `DeviceConfig`/`DeviceRuntime` with `(S5)` `RipConfig`/`OspfConfig` and `dynamicRoutes`, registers `RipModule` (UDP 520) and `OspfModule` (IP protocol 89) in `StackFactory`, and feeds learned routes cleanly into `RoutingTable` (`AD=120` for RIP, `AD=110` for OSPF).

**Tech Stack:** Flutter `3.44.9`, Dart `3.12.2`, `package:test`, `flutter_test`.

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md) & [Master Plan](2026-12-02-android-packet-tracer-beta-master.md)

## Global Constraints

- Follow D7 (single area 0, P2P adjacencies `FULL/  -`, Router-LSA flooding, Dijkstra SPF cost `max(1, 10^8 ~/ bandwidthBps)`, Router-ID precedence `router-id` → highest active `Loopback` → highest active physical IP) and exact timers (`RIP 30s/180s/240s`, `OSPF Hello 10s / Dead 40s`).
- Update `packages/sim_core/test/model/device_config_json_test.dart` for `RipConfig` and `OspfConfig`.

## Review Focus

1. **RIPv2 Split Horizon & Max Hop 15:** Never advertise a route back out the interface it was learned from; drop routes with metric `>= 16`. *(Pinned by Task 1 `rip_converges_respects_split_horizon_and_flushes_on_link_down`)*
2. **OSPF Cost Preference Over Hop Count:** Prefer 2×1 Gbps Gigabit hops (`cost 1+1=2`) over 1×1.544 Mbps Serial hop (`cost 64`). *(Pinned by Task 2 `ospf_dijkstra_prefers_gigabit_path_over_serial_and_elects_router_id`)*
3. **`no router ospf` & `no router rip` Cleanup:** Disabling a routing process cancels its timers and immediately removes its `dynamicRoutes` from `RoutingTable`. *(Pinned by Task 2 `disabling_ospf_clears_dynamic_routes_and_neighbors`)*
4. **Administrative Distance Precedence:** Connected (`0`) < Static (`1`) < OSPF (`110`) < RIP (`120`) for identical prefixes. *(Pinned by Task 3 `ad_precedence_prefers_ospf_over_rip_and_static_over_ospf`)*
5. **Link-Failure Reconvergence:** Shutting down the primary Gigabit link in an OSPF triangle triggers Dead timer (`40 s`) and reroutes traffic over the backup Serial path cleanly. *(Pinned by Task 3 `ospf_failover_reroutes_after_dead_interval`)*

---

### Task 1: `RipModule` (RIPv2) & Cisco IOS `router rip` CLI

**Files:**
- Modify: `packages/sim_core/lib/src/model/device_config.dart` (`RipConfig`, `OspfConfig`, `OspfNetworkStatement` + `toJson`/`fromJson`)
- Modify: `packages/sim_core/lib/src/model/device_runtime.dart` (`RipRuntime`, `OspfRuntime`, `OspfNeighbor`, `dynamicRoutes`)
- Create: `packages/sim_core/lib/src/pdu/routing_packets.dart` (`RipPacket`, `OspfPacket`)
- Create: `packages/sim_core/lib/src/modules/rip_module.dart`
- Modify: `packages/sim_core/lib/src/modules/protocol_module.dart` (register `RipModule`)
- Modify: `packages/sim_core/lib/src/routing/routing_table.dart` (merge `dynamicRoutes`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_ios_dialect.dart` (`routerRipConfig` mode `(config-router)#`)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` (`router rip`, `version 2`, `network`, `no auto-summary`, `passive-interface`, `default-information originate`, `no router rip`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_running_config.dart`
- Modify: `packages/sim_core/test/model/device_config_json_test.dart`
- Test: `packages/vendor_cisco/test/ios/rip_routing_test.dart`

**Interfaces:**
- Consumes: `UdpModule`, `RoutingTable`, `SimulationEngine`, `SimConstants`.
- Produces: `RipModule` (UDP 520, multicast `224.0.0.9`, 30 s update, 180 s timeout, 240 s flush, split horizon, max hop 15, `AD = 120`).

- [ ] **Step 1: Write failing test in `packages/vendor_cisco/test/ios/rip_routing_test.dart`**

```dart
import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('rip_converges_respects_split_horizon_and_flushes_on_link_down', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc1')
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..add('cisco_1941', 'r3')
      ..add('generic_pc', 'pc3')
      ..link('pc1:FastEthernet0', 'r1:GigabitEthernet0/0')
      ..link('r1:GigabitEthernet0/1', 'r2:GigabitEthernet0/0')
      ..link('r2:GigabitEthernet0/1', 'r3:GigabitEthernet0/0')
      ..link('r3:GigabitEthernet0/1', 'pc3:FastEthernet0');
    lab.setHostIp('pc1', '10.1.0.10/24', gateway: '10.1.0.1');
    lab.setHostIp('pc3', '10.3.0.10/24', gateway: '10.3.0.1');
    lab.cli('r1').run(['en', 'conf t', 'int g0/0', 'ip add 10.1.0.1 255.255.255.0', 'no shut', 'int g0/1', 'ip add 10.12.0.1 255.255.255.252', 'no shut', 'router rip', 'version 2', 'no auto-summary', 'network 10.0.0.0', 'end']);
    lab.cli('r2').run(['en', 'conf t', 'int g0/0', 'ip add 10.12.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 10.23.0.1 255.255.255.252', 'no shut', 'router rip', 'version 2', 'no auto-summary', 'network 10.0.0.0', 'end']);
    lab.cli('r3').run(['en', 'conf t', 'int g0/0', 'ip add 10.23.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 10.3.0.1 255.255.255.0', 'no shut', 'router rip', 'version 2', 'no auto-summary', 'network 10.0.0.0', 'end']);

    lab.engine.fastForward(65000);
    final routeOut = lab.cli('r1').run(['show ip route']).single;
    expect(routeOut, allOf(contains('R'), contains('10.3.0.0/24'), contains('[120/2]')));
    expect(lab.host('pc1').runJob('ping 10.3.0.10').join('\n'), contains('Reply from 10.3.0.10'));

    // Shut r3 LAN and advance past 240s flush -> route removed from r1
    lab.cli('r3').run(['conf t', 'int g0/1', 'shutdown', 'end']);
    lab.engine.fastForward(250000);
    expect(lab.cli('r1').run(['show ip route']).single, isNot(contains('10.3.0.0/24')));
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/vendor_cisco; dart test test/ios/rip_routing_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `RipModule` and `router rip` IOS CLI**

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core packages/vendor_cisco
  git commit -m "feat(routing): implement RIPv2 RipModule and Cisco IOS router rip CLI"
  ```

---

### Task 2: `OspfModule` (Single-Area P2P Dijkstra SPF) & Cisco IOS `router ospf` CLI

**Files:**
- Create: `packages/sim_core/lib/src/modules/ospf_module.dart`
- Modify: `packages/sim_core/lib/src/modules/protocol_module.dart` (register `OspfModule` for IP protocol `89`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_ios_dialect.dart` (`routerOspfConfig` mode)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` (`router ospf <pid>`, `router-id <ip>`, `network <ip> <wc> area 0`, `passive-interface`, `default-information originate`, `no router ospf <pid>`, `interface loopback <n>`)
- Modify: `packages/vendor_cisco/lib/src/ios/exec_commands.dart` (`show ip ospf neighbor`, `show ip protocols`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_running_config.dart`
- Test: `packages/vendor_cisco/test/ios/ospf_routing_test.dart`

**Interfaces:**
- Consumes: `Ipv4Module`, `RoutingTable`, `OspfPacket`, `SimulationEngine`, `SimConstants`.
- Produces: `OspfModule` (D7: Hello 10 s, Dead 40 s, Router-ID election `router-id` → highest active `Loopback` → highest active physical IP, Router-LSA flooding with sequence numbers, Dijkstra SPF with cost `max(1, 100000000 ~/ bandwidthBps)`, emits `%OSPF-5-ADJCHG` syslog, installs `RouteSource.ospf` `AD = 110`).

- [ ] **Step 1: Write failing tests in `packages/vendor_cisco/test/ios/ospf_routing_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('ospf_dijkstra_prefers_gigabit_path_over_serial_and_elects_router_id', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..add('cisco_1941', 'r3')
      ..link('r1:Serial0/0/0', 'r3:Serial0/0/0', cable: CableType.serialDce) // cost 64
      ..link('r1:GigabitEthernet0/0', 'r2:GigabitEthernet0/0')               // cost 1
      ..link('r2:GigabitEthernet0/1', 'r3:GigabitEthernet0/0');              // cost 1

    lab.cli('r1').run(['en', 'conf t', 'int lo0', 'ip add 1.1.1.1 255.255.255.255', 'int s0/0/0', 'ip add 10.13.0.1 255.255.255.252', 'clock rate 64000', 'no shut', 'int g0/0', 'ip add 10.12.0.1 255.255.255.252', 'no shut', 'router ospf 1', 'network 10.0.0.0 0.255.255.255 area 0', 'end']);
    lab.cli('r2').run(['en', 'conf t', 'int g0/0', 'ip add 10.12.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 10.23.0.1 255.255.255.252', 'no shut', 'router ospf 1', 'router-id 2.2.2.2', 'network 10.0.0.0 0.255.255.255 area 0', 'end']);
    lab.cli('r3').run(['en', 'conf t', 'int lo0', 'ip add 3.3.3.3 255.255.255.255', 'int s0/0/0', 'ip add 10.13.0.2 255.255.255.252', 'no shut', 'int g0/0', 'ip add 10.23.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 192.168.3.1 255.255.255.0', 'no shut', 'router ospf 1', 'network 10.0.0.0 0.255.255.255 area 0', 'network 192.168.3.0 0.0.0.255 area 0', 'end']);

    lab.engine.fastForward(45000);
    expect(lab.cli('r1').run(['show ip ospf neighbor']).single, allOf(contains('2.2.2.2'), contains('FULL/  -')));
    final route = RoutingTable.buildFor(lab.dev('r1'), lab.topology).lookup(Ipv4Address.parse('192.168.3.50'));
    expect(route?.source, RouteSource.ospf);
    expect(route?.nextHop.toString(), '10.12.0.2'); // chose R2 Gigabit path (cost 3) over direct Serial (cost 65)!
  });

  test('disabling_ospf_clears_dynamic_routes_and_neighbors', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..link('r1:GigabitEthernet0/0', 'r2:GigabitEthernet0/0');
    lab.cli('r1').run(['en', 'conf t', 'int g0/0', 'ip add 10.0.0.1 255.255.255.252', 'no shut', 'router ospf 1', 'network 10.0.0.0 0.0.0.3 area 0', 'end']);
    lab.cli('r2').run(['en', 'conf t', 'int g0/0', 'ip add 10.0.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 172.16.2.1 255.255.255.0', 'no shut', 'router ospf 1', 'network 10.0.0.0 0.0.0.3 area 0', 'network 172.16.2.0 0.0.0.255 area 0', 'end']);
    lab.engine.fastForward(25000);
    expect(lab.dev('r1').runtime.dynamicRoutes, isNotEmpty);

    lab.cli('r1').run(['conf t', 'no router ospf 1', 'end']);
    expect(lab.dev('r1').runtime.dynamicRoutes, isEmpty);
    expect(lab.dev('r1').runtime.ospf.neighbors, isEmpty);
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/vendor_cisco; dart test test/ios/ospf_routing_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `OspfModule` and `router ospf` IOS CLI**

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core packages/vendor_cisco
  git commit -m "feat(routing): implement single-area P2P OspfModule and Cisco IOS router ospf CLI"
  ```

---

### Task 3: AD Precedence, OSPF Link-Failure Failover Tests & Slice 5 APK Gate

**Files:**
- Modify: `apps/android_packet_tracer/lib/sheets/device_tables_sheet.dart` (add `OSPF Neighbors` sub-tab + `O` / `R` badges in Routing Table)
- Test: `packages/vendor_cisco/test/ios/routing_failover_and_ad_test.dart`

**Interfaces:**
- Consumes: `RipModule`, `OspfModule`, `RoutingTable`, `DeviceTablesSheet`.
- Produces: Verified multi-protocol AD precedence & failover behavior + UI routing table badges.

- [ ] **Step 1: Write failing tests in `packages/vendor_cisco/test/ios/routing_failover_and_ad_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('ad_precedence_prefers_ospf_over_rip_and_static_over_ospf', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..link('r1:GigabitEthernet0/0', 'r2:GigabitEthernet0/0');
    lab.cli('r1').run(['en', 'conf t', 'int g0/0', 'ip add 10.0.0.1 255.255.255.252', 'no shut', 'router rip', 'version 2', 'no auto-summary', 'network 10.0.0.0', 'router ospf 1', 'network 10.0.0.0 0.0.0.3 area 0', 'end']);
    lab.cli('r2').run(['en', 'conf t', 'int g0/0', 'ip add 10.0.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 192.168.50.1 255.255.255.0', 'no shut', 'router rip', 'version 2', 'no auto-summary', 'network 10.0.0.0', 'network 192.168.50.0', 'router ospf 1', 'network 10.0.0.0 0.0.0.3 area 0', 'network 192.168.50.0 0.0.0.255 area 0', 'end']);
    lab.engine.fastForward(45000);
    expect(RoutingTable.buildFor(lab.dev('r1'), lab.topology).lookup(Ipv4Address.parse('192.168.50.5'))?.source, RouteSource.ospf);

    lab.cli('r1').run(['conf t', 'ip route 192.168.50.0 255.255.255.0 10.0.0.2', 'end']);
    expect(RoutingTable.buildFor(lab.dev('r1'), lab.topology).lookup(Ipv4Address.parse('192.168.50.5'))?.source, RouteSource.staticRoute);
  });

  test('ospf_failover_reroutes_after_dead_interval', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..add('cisco_1941', 'r3')
      ..add('generic_pc', 'pc3')
      ..link('r1:Serial0/0/0', 'r3:Serial0/0/0', cable: CableType.serialDce)
      ..link('r1:GigabitEthernet0/0', 'r2:GigabitEthernet0/0')
      ..link('r2:GigabitEthernet0/1', 'r3:GigabitEthernet0/0')
      ..link('r3:GigabitEthernet0/1', 'pc3:FastEthernet0');
    lab.setHostIp('pc3', '192.168.3.10/24', gateway: '192.168.3.1');
    lab.cli('r1').run(['en', 'conf t', 'int s0/0/0', 'ip add 10.13.0.1 255.255.255.252', 'clock rate 64000', 'no shut', 'int g0/0', 'ip add 10.12.0.1 255.255.255.252', 'no shut', 'router ospf 1', 'network 10.0.0.0 0.255.255.255 area 0', 'end']);
    lab.cli('r2').run(['en', 'conf t', 'int g0/0', 'ip add 10.12.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 10.23.0.1 255.255.255.252', 'no shut', 'router ospf 1', 'network 10.0.0.0 0.255.255.255 area 0', 'end']);
    lab.cli('r3').run(['en', 'conf t', 'int s0/0/0', 'ip add 10.13.0.2 255.255.255.252', 'no shut', 'int g0/0', 'ip add 10.23.0.2 255.255.255.252', 'no shut', 'int g0/1', 'ip add 192.168.3.1 255.255.255.0', 'no shut', 'router ospf 1', 'network 10.0.0.0 0.255.255.255 area 0', 'network 192.168.3.0 0.0.0.255 area 0', 'end']);
    lab.engine.fastForward(45000);
    expect(RoutingTable.buildFor(lab.dev('r1'), lab.topology).lookup(Ipv4Address.parse('192.168.3.10'))?.nextHop.toString(), '10.12.0.2');

    // Shut primary Gigabit link -> after 45s dead interval, reroutes via Serial 10.13.0.2!
    lab.cli('r1').run(['conf t', 'int g0/0', 'shutdown', 'end']);
    lab.engine.fastForward(45000);
    expect(RoutingTable.buildFor(lab.dev('r1'), lab.topology).lookup(Ipv4Address.parse('192.168.3.10'))?.nextHop.toString(), '10.13.0.2');
    expect(lab.cli('r1').runJob('ping 192.168.3.10').join('\n'), contains('!'));
  });
}
```

- [ ] **Step 2: Run tests to verify they pass and update `DeviceTablesSheet`**
  Run: `cd packages/vendor_cisco; dart test test/ios/routing_failover_and_ad_test.dart`
  Expected: PASS.

- [ ] **Step 3: Slice 5 Definition of Done Gate**
  - Run: `.\tool\check.ps1` → Expected: EXIT 0.
  - Run: `cd apps/android_packet_tracer; flutter build apk --debug` → Expected: APK builds cleanly.
  - Phone smoke test: run 3-router OSPF triangle, inspect `show ip ospf neighbor` & Routing Table, shut primary link, press `+30s` twice, confirm failover ping succeeds.
  - Bump version to `0.5.0`, commit, and tag `slice-5`.
  ```bash
  git add packages/ apps/android_packet_tracer
  git commit -m "feat(routing): add AD precedence/failover tests, OSPF UI table, and Slice 5 release 0.5.0"
  git tag slice-5
  ```
