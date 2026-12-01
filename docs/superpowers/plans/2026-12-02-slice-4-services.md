# Slice 4: DHCP, DNS, HTTP Web Browser & Simulated Telnet Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver **v0.4.0** adding full DHCP DORA (Router pools, Server-PT pools, `ip helper-address` unicast relay with `giaddr`, and APIPA `169.254.x.x` fallback), DNS (`A`/`CNAME`, `nslookup`, and hostname-backed `ping`/`tracert`), HTTP (simplified TCP 3-way handshake + PC Web Browser), lightweight simulated `telnet` on `line vty 0 4`, and the `ServerServicesSheet` editor.

**Architecture:** Extends `DeviceConfig`/`DeviceRuntime` with `(S4)` fields (`DhcpPoolConfig`, `ServerServicesConfig`, `ipFromDhcp`, `helperAddress`), adds `UdpModule`, `TcpModule`, `DhcpModule`, `DnsModule`, `HttpModule`, and `TelnetModule` to `StackFactory`, adds DHCP/Telnet IOS & Host commands, and wires `ServerServicesSheet` and PC `Web Browser` into the Flutter app.

**Tech Stack:** Flutter `3.44.9`, Dart `3.12.2`, `package:test`, `flutter_test`.

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md) & [Master Plan](2026-12-02-android-packet-tracer-beta-master.md)

## Global Constraints

- Follow every constraint and exact timers (DHCP timeout `5_000 ms`, DNS timeout `3_000 ms`) in [Master Plan](2026-12-02-android-packet-tracer-beta-master.md).
- Update `packages/sim_core/test/model/device_config_json_test.dart` for all `(S4)` config fields.

## Review Focus

1. **DHCP Relay (`ip helper-address`) matches server pool by `giaddr`, not server interface subnet.** *(Pinned by Task 1 `dhcp_relay_assigns_ip_from_remote_subnet_pool_via_giaddr`)*
2. **DHCP timeout falls back to APIPA `169.254.x.x/16` cleanly instead of leaving client stuck.** *(Pinned by Task 1 `dhcp_timeout_assigns_apipa_169_254`)*
3. **DNS CNAME loop (`a -> b -> a`) terminates with NXDOMAIN instead of infinite recursion.** *(Pinned by Task 2 `dns_cname_loop_returns_null_without_stack_overflow`)*
4. **PC `ping <hostname>` resolves via DNS before sending ICMP.** *(Pinned by Task 2 `ping_by_hostname_resolves_dns_then_pings`)*
5. **`telnet <ip>` rejects connection when `line vty 0 4` has `login` with no password set (matching Cisco IOS `% Password required, but none set`).** *(Pinned by Task 3 `telnet_enforces_vty_password_policy`)*

---

### Task 1: `UdpModule` & `DhcpModule` (Router Pools, Server Pools, Relay & APIPA)

**Files:**
- Modify: `packages/sim_core/lib/src/model/device_config.dart` (`DhcpPoolConfig`, `DnsRecord`, `ServerServicesConfig`, `dhcpExcluded`, `dhcpPools`, `services`, `ipFromDhcp`, `helperAddress` + `toJson`/`fromJson`)
- Modify: `packages/sim_core/lib/src/model/device_runtime.dart` (`DhcpBinding`, `HostLease`)
- Create: `packages/sim_core/lib/src/pdu/l4_l7_packets.dart` (`UdpDatagram`, `TcpSegment`, `DhcpPacket`, `DnsPacket`, `HttpPacket`, `TelnetPacket`)
- Create: `packages/sim_core/lib/src/modules/udp_module.dart`
- Create: `packages/sim_core/lib/src/modules/dhcp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/protocol_module.dart` (register `UdpModule`, `DhcpModule`)
- Modify: `packages/sim_core/lib/src/engine/simulation_engine.dart` (`startDhcpRenew(String devId, String iface)`)
- Modify: `packages/sim_core/test/model/device_config_json_test.dart`
- Test: `packages/sim_core/test/modules/dhcp_module_test.dart`

**Interfaces:**
- Consumes: `Ipv4Module`, `SimulationEngine`, `SimConstants`.
- Produces:
  - `DhcpModule` (UDP 67/68 DORA: Discover → Offer → Request → Ack; respects `dhcpExcluded` ranges; unicast relay when ingress router interface has `helperAddress != null` setting `giaddr = ingressInterfaceIp`; client assigns APIPA `169.254.x.y/16` after `5_000 ms` timeout with no Offer).

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/modules/dhcp_module_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('dhcp_relay_assigns_ip_from_remote_subnet_pool_via_giaddr', () {
    final lab = (LabBuilder()
      ..pc('pc0', dhcp: true)
      ..router('r0', ifaces: {'GigabitEthernet0/0': '192.168.10.1/24', 'GigabitEthernet0/1': '192.168.20.1/24'})
      ..server('srv0', ip: '192.168.20.5/24', gateway: '192.168.20.1')
      ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'srv0:FastEthernet0'))
      .build();
    lab.dev('r0').config.interfaces['GigabitEthernet0/0']!.helperAddress = Ipv4Address.parse('192.168.20.5');
    lab.dev('srv0').config.services!.dhcpEnabled = true;
    lab.dev('srv0').config.dhcpExcluded.add((Ipv4Address.parse('192.168.10.1'), Ipv4Address.parse('192.168.10.10')));
    lab.dev('srv0').config.dhcpPools.add(DhcpPoolConfig(
      name: 'LAN10',
      network: Ipv4Address.parse('192.168.10.0'),
      mask: SubnetMask.fromPrefixLength(24),
      defaultRouter: Ipv4Address.parse('192.168.10.1'),
      dnsServer: Ipv4Address.parse('192.168.20.5'),
    ));

    final job = lab.engine.startDhcpRenew('pc0', 'FastEthernet0');
    lab.engine.runUntil(() => job.isDone);
    expect(lab.dev('pc0').config.interfaces['FastEthernet0']!.ip.toString(), '192.168.10.11');
    expect(lab.dev('pc0').config.host!.gateway.toString(), '192.168.10.1');
    expect(lab.dev('pc0').config.host!.dns.toString(), '192.168.20.5');
  });

  test('dhcp_timeout_assigns_apipa_169_254', () {
    final lab = (LabBuilder()
      ..pc('pc0', dhcp: true)
      ..switch_('sw0')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1'))
      .build();
    lab.engine.fastForward(35000);
    final job = lab.engine.startDhcpRenew('pc0', 'FastEthernet0');
    lab.engine.runUntil(() => job.isDone, maxMs: 10000);
    expect(lab.dev('pc0').config.interfaces['FastEthernet0']!.ip!.isApipa, isTrue);
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/modules/dhcp_module_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `UdpModule`, `DhcpModule`, and S4 config serialization**

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement UdpModule and DhcpModule with relay and APIPA fallback"
  ```

---

### Task 2: `DnsModule`, `TcpModule` & `HttpModule`

**Files:**
- Create: `packages/sim_core/lib/src/modules/dns_module.dart`
- Create: `packages/sim_core/lib/src/modules/tcp_http_module.dart`
- Modify: `packages/sim_core/lib/src/modules/protocol_module.dart` (register `DnsModule`, `TcpModule`, `HttpModule`)
- Modify: `packages/sim_core/lib/src/engine/simulation_engine.dart` (`startDnsLookup`, `startHttpGet`, DNS resolution inside `startPing`/`startTraceroute` when target is a hostname)
- Test: `packages/sim_core/test/modules/dns_http_test.dart`

**Interfaces:**
- Consumes: `UdpModule`, `Ipv4Module`, `DnsPacket`, `TcpSegment`, `HttpPacket`, `SimConstants`.
- Produces:
  - `DnsModule` (UDP 53, `A` and `CNAME` lookup with max chain depth `5`).
  - `TcpModule` & `HttpModule` (TCP 80 SYN → SYN-ACK → ACK + HTTP GET → `HttpResponseResult(statusCode, body)`).

- [ ] **Step 1: Write failing tests in `packages/sim_core/test/modules/dns_http_test.dart`**

```dart
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('ping_by_hostname_resolves_dns_then_pings', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '192.168.1.10/24', dns: '192.168.1.5')
      ..server('srv0', ip: '192.168.1.5/24')
      ..switch_('sw0')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'srv0:FastEthernet0'))
      .build();
    lab.dev('srv0').config.services!
      ..dnsEnabled = true
      ..httpEnabled = true
      ..dnsRecords.addAll([
        DnsRecord(name: 'web.lab.local', type: DnsRecordType.a, value: '192.168.1.5'),
        DnsRecord(name: 'www.lab.local', type: DnsRecordType.cname, value: 'web.lab.local'),
      ])
      ..httpPages['/index.html'] = '<h1>Welcome Lab</h1>';
    lab.engine.fastForward(35000);

    final ping = lab.pingHost('pc0', 'www.lab.local', count: 3);
    expect(ping.resolvedIp.toString(), '192.168.1.5');
    expect(ping.received, greaterThanOrEqualTo(2));

    final http = lab.httpGet('pc0', 'http://www.lab.local/index.html');
    expect(http.statusCode, 200);
    expect(http.body, contains('Welcome Lab'));
  });

  test('dns_cname_loop_returns_null_without_stack_overflow', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '192.168.1.10/24', dns: '192.168.1.5')
      ..server('srv0', ip: '192.168.1.5/24')
      ..link('pc0:FastEthernet0', 'srv0:FastEthernet0'))
      .build();
    lab.dev('srv0').config.services!
      ..dnsEnabled = true
      ..dnsRecords.addAll([
        DnsRecord(name: 'a.local', type: DnsRecordType.cname, value: 'b.local'),
        DnsRecord(name: 'b.local', type: DnsRecordType.cname, value: 'a.local'),
      ]);
    final job = lab.engine.startDnsLookup('pc0', 'a.local');
    lab.engine.runUntil(() => job.isDone, maxMs: 5000);
    expect(job.resolvedIp, isNull);
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/sim_core; dart test test/modules/dns_http_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `DnsModule`, `TcpModule`, and `HttpModule`**

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/sim_core
  git commit -m "feat(sim_core): implement DnsModule, TcpModule, and HttpModule"
  ```

---

### Task 3: Cisco IOS DHCP / Relay CLI, Host `ipconfig /renew` + `nslookup` & Simulated `telnet`

**Files:**
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_ios_dialect.dart` (add `dhcpPoolConfig` mode `(dhcp-config)#`)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` (`ip dhcp excluded-address`, `ip dhcp pool <name>`, `network`, `default-router`, `dns-server`, `ip address dhcp`, `ip helper-address <ip>`)
- Modify: `packages/vendor_cisco/lib/src/ios/exec_commands.dart` (`show ip dhcp binding`, `telnet <ip>`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_running_config.dart`
- Modify: `packages/vendor_cisco/lib/src/host/host_cli_session.dart` (`ipconfig /renew`, `ipconfig /release`, `nslookup <host>`, hostname `ping`/`tracert`, `telnet <ip>`)
- Test: `packages/vendor_cisco/test/ios/dhcp_dns_telnet_cli_test.dart`

**Interfaces:**
- Consumes: `DhcpModule`, `DnsModule`, `TcpModule`, `TerminalSession`, `HostCliSession`.
- Produces: Complete Cisco IOS DHCP/Relay/Telnet CLI and Host CLI updates.

- [ ] **Step 1: Write failing tests in `packages/vendor_cisco/test/ios/dhcp_dns_telnet_cli_test.dart`**

```dart
import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('router DHCP pool CLI leases IP to PC via ipconfig /renew and show ip dhcp binding', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r0')
      ..add('generic_pc', 'pc0')
      ..link('r0:GigabitEthernet0/0', 'pc0:FastEthernet0');
    lab.cli('r0').run([
      'en', 'conf t',
      'int g0/0', 'ip add 192.168.1.1 255.255.255.0', 'no shut', 'exit',
      'ip dhcp excluded-address 192.168.1.1 192.168.1.10',
      'ip dhcp pool LAN', 'network 192.168.1.0 255.255.255.0', 'default-router 192.168.1.1', 'end',
    ]);
    final out = lab.host('pc0').runJob('ipconfig /renew').join('\n');
    expect(out, contains('192.168.1.11'));
    expect(lab.cli('r0').run(['show ip dhcp binding']).single, contains('192.168.1.11'));
  });

  test('telnet_enforces_vty_password_policy', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r0')
      ..add('generic_pc', 'pc0')
      ..link('r0:GigabitEthernet0/0', 'pc0:FastEthernet0');
    lab.cli('r0').run(['en', 'conf t', 'hostname CoreR0', 'int g0/0', 'ip add 10.0.0.1 255.255.255.0', 'no shut', 'line vty 0 4', 'login', 'end']);
    lab.setHostIp('pc0', '10.0.0.2/24', gateway: '10.0.0.1');

    // No password set on vty -> rejected
    expect(lab.host('pc0').runJob('telnet 10.0.0.1').join('\n'), contains('Password required, but none set'));

    // Set vty password -> connects, prompts Password:, enters remote Cisco IOS session
    lab.cli('r0').run(['conf t', 'line vty 0 4', 'password cisco', 'login', 'end']);
    final host = lab.host('pc0');
    host.runJob('telnet 10.0.0.1');
    expect(host.prompt, 'Password: ');
    host.run(['cisco']);
    expect(host.prompt, 'CoreR0>');
    host.run(['exit']);
    expect(host.prompt, r'C:\>');
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd packages/vendor_cisco; dart test test/ios/dhcp_dns_telnet_cli_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement DHCP/Relay/Telnet CLI and `HostCliSession` updates**
  Simulated `telnet <ip>` verifies L3 reachability via a TCP/23 SYN/SYN-ACK exchange through `SimulationEngine`, enforces `line vty 0 4` `login`/`password`, and attaches a nested `TerminalSession` to the remote device until `exit`.

- [ ] **Step 4: Run `.\tool\check.ps1` & commit**
  Expected: PASS.
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): add DHCP/relay CLI, nslookup, and simulated Telnet over VTY"
  ```

---

### Task 4: `ServerServicesSheet`, PC `Web Browser` Utility & Slice 4 APK Gate

**Files:**
- Create: `apps/android_packet_tracer/lib/desktop/server_services_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/desktop/pc_desktop_sheet.dart` (add `Web Browser` tile + `DHCP` radio button triggering `startDhcpRenew` + `Services` tab on `DeviceRole.server`)
- Test: `apps/android_packet_tracer/test/desktop/server_and_browser_test.dart`

**Interfaces:**
- Consumes: `WorkspaceController`, `ServerServicesConfig`, `SimulationEngine.startHttpGet` & `startDhcpRenew`.
- Produces: `ServerServicesSheet(controller, device)` (DHCP pool editor, DNS A/CNAME editor, HTTP HTML editor) and PC `Web Browser` view.

- [ ] **Step 1: Write failing widget test in `apps/android_packet_tracer/test/desktop/server_and_browser_test.dart`**

```dart
import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets('PC Web Browser resolves DNS and renders Server-PT HTTP page', (tester) async {
    final ctrl = WorkspaceController();
    final pc0 = ctrl.addDeviceFromTemplate('cisco', 'generic_pc', const Offset(100, 100));
    final srv0 = ctrl.addDeviceFromTemplate('cisco', 'generic_server', const Offset(300, 100));
    ctrl.connectPorts(PortRef(pc0.id, 'FastEthernet0'), PortRef(srv0.id, 'FastEthernet0'), CableType.autoChoose);
    pc0.config.interfaces['FastEthernet0']!..ip = Ipv4Address.parse('10.0.0.2')..mask = SubnetMask.fromPrefixLength(24);
    pc0.config.host!.dns = Ipv4Address.parse('10.0.0.5');
    srv0.config.interfaces['FastEthernet0']!..ip = Ipv4Address.parse('10.0.0.5')..mask = SubnetMask.fromPrefixLength(24);
    srv0.config.services!
      ..dnsEnabled = true
      ..httpEnabled = true
      ..dnsRecords.add(DnsRecord(name: 'site.local', type: DnsRecordType.a, value: '10.0.0.5'))
      ..httpPages['/index.html'] = '<h1>Hello Android PT</h1>';

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0))));
    await tester.tap(find.text('Web Browser'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('browser_url_field')), 'http://site.local/index.html');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hello Android PT'), findsOneWidget);
    ctrl.dispose();
  });
}
```

- [ ] **Step 2: Run test to verify failure**
  Run: `cd apps/android_packet_tracer; flutter test test/desktop/server_and_browser_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `ServerServicesSheet` and PC `Web Browser`**

- [ ] **Step 4: Slice 4 Definition of Done Gate**
  - Run: `.\tool\check.ps1` → Expected: EXIT 0.
  - Run: `cd apps/android_packet_tracer; flutter build apk --debug` → Expected: APK builds cleanly.
  - Phone smoke test: configure Server-PT DHCP/DNS/HTTP, tap DHCP on PC to lease IP, open Web Browser to load `http://site.local`, and `telnet` from PC to Router.
  - Bump version to `0.4.0`, commit, and tag `slice-4`.
  ```bash
  git add apps/android_packet_tracer
  git commit -m "feat(app): add ServerServicesSheet, PC Web Browser, and Slice 4 release 0.4.0"
  git tag slice-4
  ```
