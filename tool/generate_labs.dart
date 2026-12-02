import 'dart:io';

import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

/// Deterministically generates all 5 bundled `.apt.json` starter labs by running
/// real Cisco IOS CLI commands on each router/switch and saving `wr` startup-config.
void main() {
  final outDir = Directory('apps/android_packet_tracer/assets/labs');
  if (!outDir.existsSync()) {
    outDir.createSync(recursive: true);
  }

  _writeLab(outDir, '01_basic_lan.apt.json', _buildBasicLan());
  _writeLab(outDir, '02_static_routing.apt.json', _buildStaticRouting());
  _writeLab(outDir, '03_router_on_a_stick.apt.json', _buildRouterOnAStick());
  _writeLab(outDir, '04_ospf_and_dhcp.apt.json', _buildOspfAndDhcp());
  _writeLab(outDir, '05_stp_and_web_dns.apt.json', _buildStpAndWebDns());
  stdout.writeln('Generated 5 starter labs in ${outDir.path}');
}

void _writeLab(Directory dir, String filename, AptDocument doc) {
  final file = File('${dir.path}${Platform.pathSeparator}$filename');
  file.writeAsStringSync('${AptJsonSerializer.encode(doc)}\n');
  stdout.writeln('  wrote ${file.path} (${doc.topology.devices.length} devices, ${doc.topology.links.length} links)');
}

class _LabBuilder {
  _LabBuilder()
    : plugin = CiscoVendorPlugin(),
      topology = Topology() {
    engine = SimulationEngine(topology, seed: 42);
  }

  final CiscoVendorPlugin plugin;
  final Topology topology;
  late final SimulationEngine engine;

  DeviceNode add(
    String templateId,
    String id, {
    required String name,
    required double x,
    required double y,
  }) {
    final dev = plugin.instantiate(
      templateId,
      id: id,
      displayName: name,
      x: x,
      y: y,
    );
    topology.addDevice(dev);
    return dev;
  }

  void link(String a, String b, {CableType cable = CableType.autoChoose}) {
    topology.connect(PortRef.parse(a), PortRef.parse(b), cable);
  }

  void setHostIp(
    String id,
    String ipCidr, {
    String? gateway,
    String? dns,
    bool dhcp = false,
  }) {
    final d = topology.devices[id]!;
    d.config.host ??= HostIpConfig();
    d.config.host!
      ..dhcp = dhcp
      ..gateway = gateway == null ? null : Ipv4Address.parse(gateway)
      ..dns = dns == null ? null : Ipv4Address.parse(dns);
    if (!dhcp) {
      final parts = ipCidr.split('/');
      d.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse(parts[0])
        ..mask = SubnetMask.fromPrefixLength(int.parse(parts[1]))
        ..adminUp = true;
    } else {
      d.config.interfaces['FastEthernet0']!
        ..ip = null
        ..mask = null
        ..ipFromDhcp = true
        ..adminUp = true;
    }
    topology.recomputeLinkStates();
  }

  void ios(String id, List<String> commands) {
    final dev = topology.devices[id]!;
    final dialect = plugin.createCliDialect(dev, topology, engine)!;
    final session = TerminalSession(dialect: dialect, includeBootBanner: false);
    for (final cmd in commands) {
      final out = session.executeLine(cmd);
      if (out.startsWith('% Invalid') || out.startsWith('% Ambiguous') || out.startsWith('% Incomplete')) {
        throw StateError('IOS error on $id for "$cmd": $out');
      }
    }
  }

  void note(String id, double x, double y, String text) {
    topology.notes.add(CanvasNote(id: id, x: x, y: y, text: text));
  }
}

AptDocument _buildBasicLan() {
  final b = _LabBuilder();
  b.add('generic_pc', 'pc0', name: 'PC0', x: 80, y: 245);
  b.add('cisco_2960', 'sw0', name: 'SW0', x: 260, y: 145);
  b.add('generic_pc', 'pc1', name: 'PC1', x: 440, y: 245);
  b.link('pc0:FastEthernet0', 'sw0:FastEthernet0/1');
  b.link('pc1:FastEthernet0', 'sw0:FastEthernet0/2');
  b.setHostIp('pc0', '192.168.1.10/24');
  b.setHostIp('pc1', '192.168.1.11/24');
  b.ios('sw0', ['en', 'conf t', 'hostname SW0', 'end', 'wr']);
  b.note('note_1', 170, 16, 'LAN: 192.168.1.0/24\nPC0 .10  <->  PC1 .11');
  return AptDocument(
    title: '01 — Basic Switched LAN',
    topology: b.topology,
    instructions:
        '1. Press +30s (or wait for amber STP lights to turn green).\n'
        '2. Switch to Simulation Mode, tap Simple PDU, then tap PC0 -> PC1.\n'
        '3. Step Forward to inspect ARP broadcast, switch MAC learning, and ICMP Echo/Reply.',
  );
}

AptDocument _buildStaticRouting() {
  final b = _LabBuilder();
  b.add('generic_pc', 'pc0', name: 'PC0', x: 50, y: 225);
  b.add('cisco_1941', 'r0', name: 'R0', x: 200, y: 155);
  b.add('cisco_1941', 'r1', name: 'R1', x: 380, y: 155);
  b.add('generic_pc', 'pc1', name: 'PC1', x: 520, y: 225);
  b.link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0');
  b.link('r0:Serial0/0/0', 'r1:Serial0/0/0', cable: CableType.serialDce);
  b.link('r1:GigabitEthernet0/0', 'pc1:FastEthernet0');
  b.setHostIp('pc0', '10.0.1.10/24', gateway: '10.0.1.1');
  b.setHostIp('pc1', '10.0.2.10/24', gateway: '10.0.2.1');
  b.ios('r0', [
    'en',
    'conf t',
    'hostname R0',
    'int g0/0',
    'ip add 10.0.1.1 255.255.255.0',
    'no shut',
    'int s0/0/0',
    'ip add 10.0.12.1 255.255.255.252',
    'clock rate 64000',
    'no shut',
    'exit',
    'ip route 10.0.2.0 255.255.255.0 10.0.12.2',
    'end',
    'wr',
  ]);
  b.ios('r1', [
    'en',
    'conf t',
    'hostname R1',
    'int s0/0/0',
    'ip add 10.0.12.2 255.255.255.252',
    'no shut',
    'int g0/0',
    'ip add 10.0.2.1 255.255.255.0',
    'no shut',
    'exit',
    'ip route 10.0.1.0 255.255.255.0 10.0.12.1',
    'end',
    'wr',
  ]);
  b.note('note_1', 10, 22, 'LAN A: 10.0.1.0/24');
  b.note('note_2', 200, 16, 'Serial WAN: 10.0.12.0/30 (DCE on R0)');
  b.note('note_3', 415, 22, 'LAN B: 10.0.2.0/24');
  return AptDocument(
    title: '02 — Static Routing over Serial WAN',
    topology: b.topology,
    instructions:
        '1. Open R0 CLI and run "show ip route" to inspect connected (C) and static (S) routes.\n'
        '2. Open PC0 Desktop -> Command Prompt and run "ping 10.0.2.10" or "tracert 10.0.2.10".\n'
        '3. Try Simulation Mode to watch HDLC encapsulation on the Serial link (no ARP needed!).',
  );
}

AptDocument _buildRouterOnAStick() {
  final b = _LabBuilder();
  b.add('cisco_1941', 'r0', name: 'R0', x: 260, y: 75);
  b.add('cisco_2960', 'sw0', name: 'SW0', x: 260, y: 215);
  b.add('generic_pc', 'pc1', name: 'PC-Sales', x: 100, y: 345);
  b.add('generic_pc', 'pc2', name: 'PC-Eng', x: 420, y: 345);
  b.link('r0:GigabitEthernet0/0', 'sw0:GigabitEthernet0/1');
  b.link('pc1:FastEthernet0', 'sw0:FastEthernet0/1');
  b.link('pc2:FastEthernet0', 'sw0:FastEthernet0/2');
  b.setHostIp('pc1', '10.0.10.10/24', gateway: '10.0.10.1');
  b.setHostIp('pc2', '10.0.20.10/24', gateway: '10.0.20.1');
  b.ios('sw0', [
    'en',
    'conf t',
    'hostname SW0',
    'vlan 10',
    'name SALES',
    'vlan 20',
    'name ENG',
    'exit',
    'int fa0/1',
    'switchport mode access',
    'switchport access vlan 10',
    'int fa0/2',
    'switchport mode access',
    'switchport access vlan 20',
    'int g0/1',
    'switchport mode trunk',
    'end',
    'wr',
  ]);
  b.ios('r0', [
    'en',
    'conf t',
    'hostname R0',
    'int g0/0',
    'no shut',
    'int g0/0.10',
    'encapsulation dot1Q 10',
    'ip add 10.0.10.1 255.255.255.0',
    'int g0/0.20',
    'encapsulation dot1Q 20',
    'ip add 10.0.20.1 255.255.255.0',
    'end',
    'wr',
  ]);
  b.note('note_1', 10, 190, 'VLAN 10 (SALES)\n10.0.10.0/24');
  b.note('note_2', 350, 190, 'VLAN 20 (ENG)\n10.0.20.0/24');
  b.note('note_3', 340, 48, '802.1Q Trunk\nG0/0.10 & G0/0.20');
  return AptDocument(
    title: '03 — Router-on-a-Stick Inter-VLAN Routing',
    topology: b.topology,
    instructions:
        '1. Tap SW0 -> CLI and run "show vlan brief" and "show interfaces trunk".\n'
        '2. Press +30s for STP convergence, then ping 10.0.20.10 from PC-Sales (VLAN 10).\n'
        '3. In Simulation Mode, inspect the 802.1Q VLAN tag changing from 10 to 20 at R0.',
  );
}

AptDocument _buildOspfAndDhcp() {
  final b = _LabBuilder();
  b.add('generic_pc', 'pc0', name: 'PC-DHCP', x: 50, y: 235);
  b.add('cisco_1941', 'r0', name: 'R0', x: 200, y: 165);
  b.add('cisco_1941', 'r1', name: 'R1', x: 380, y: 165);
  b.add('generic_pc', 'pc1', name: 'PC1', x: 520, y: 235);
  b.link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0');
  b.link('r0:Serial0/0/0', 'r1:Serial0/0/0', cable: CableType.serialDce);
  b.link('r1:GigabitEthernet0/1', 'pc1:FastEthernet0');
  b.setHostIp('pc0', '', dhcp: true);
  b.setHostIp('pc1', '192.168.20.10/24', gateway: '192.168.20.1');
  b.ios('r0', [
    'en',
    'conf t',
    'hostname R0',
    'ip dhcp excluded-address 192.168.10.1 192.168.10.9',
    'ip dhcp pool LAN10',
    'network 192.168.10.0 255.255.255.0',
    'default-router 192.168.10.1',
    'exit',
    'int g0/0',
    'ip add 192.168.10.1 255.255.255.0',
    'no shut',
    'int s0/0/0',
    'ip add 10.0.12.1 255.255.255.252',
    'clock rate 64000',
    'no shut',
    'router ospf 1',
    'router-id 1.1.1.1',
    'network 192.168.10.0 0.0.0.255 area 0',
    'network 10.0.12.0 0.0.0.3 area 0',
    'end',
    'wr',
  ]);
  b.ios('r1', [
    'en',
    'conf t',
    'hostname R1',
    'int s0/0/0',
    'ip add 10.0.12.2 255.255.255.252',
    'no shut',
    'int g0/1',
    'ip add 192.168.20.1 255.255.255.0',
    'no shut',
    'router ospf 1',
    'router-id 2.2.2.2',
    'network 10.0.12.0 0.0.0.3 area 0',
    'network 192.168.20.0 0.0.0.255 area 0',
    'end',
    'wr',
  ]);
  b.note('note_1', 10, 16, 'DHCP LAN: 192.168.10.0/24\nPool excludes .1-.9');
  b.note('note_2', 200, 240, 'OSPF Area 0 Serial WAN\n10.0.12.0/30 (cost 64)');
  b.note('note_3', 395, 24, 'Remote LAN: 192.168.20.0/24');
  return AptDocument(
    title: '04 — OSPF Area 0 & Router DHCP',
    topology: b.topology,
    instructions:
        '1. Press +30s twice so OSPF reaches FULL adjacency (check R0 Tables -> OSPF & Routing).\n'
        '2. Open PC-DHCP -> Desktop -> Command Prompt and run "ipconfig /renew".\n'
        '3. Run "ping 192.168.20.10" and inspect "show ip dhcp binding" on R0.',
  );
}

AptDocument _buildStpAndWebDns() {
  final b = _LabBuilder();
  b.add('generic_pc', 'pc0', name: 'PC0', x: 60, y: 270);
  b.add('cisco_2960', 'sw0', name: 'SW0-Root', x: 210, y: 190);
  b.add('cisco_2960', 'sw1', name: 'SW1', x: 370, y: 190);
  final srv = b.add('generic_server', 'srv0', name: 'Web-DNS', x: 520, y: 270);
  b.link('pc0:FastEthernet0', 'sw0:FastEthernet0/3');
  b.link('sw0:FastEthernet0/1', 'sw1:FastEthernet0/1');
  b.link('sw0:FastEthernet0/2', 'sw1:FastEthernet0/2');
  b.link('sw1:FastEthernet0/3', 'srv0:FastEthernet0');
  b.setHostIp('pc0', '192.168.5.10/24', dns: '192.168.5.5');
  b.setHostIp('srv0', '192.168.5.5/24');

  srv.config.services = ServerServicesConfig(
    dhcpEnabled: false,
    dnsEnabled: true,
    httpEnabled: true,
    dnsRecords: [
      DnsRecord(name: 'web.lab.local', type: DnsRecordType.a, value: '192.168.5.5'),
    ],
    httpPages: {
      '/index.html':
          '<html><body><h1>Android Packet Tracer Beta</h1><p>Welcome to web.lab.local — STP loop blocked, DNS resolved, HTTP 200 OK!</p></body></html>',
    },
  );
  b.ios('sw0', [
    'en',
    'conf t',
    'hostname SW0-Root',
    'spanning-tree vlan 1 priority 4096',
    'end',
    'wr',
  ]);
  b.ios('sw1', ['en', 'conf t', 'hostname SW1', 'end', 'wr']);
  b.note('note_1', 200, 16, 'Redundant STP Loop (Priority 4096 = Root)\nOne link turns Amber (Altn BLK)');
  b.note('note_2', 360, 336, 'DNS: web.lab.local -> 192.168.5.5\nHTTP: /index.html');
  return AptDocument(
    title: '05 — Redundant STP Loop + DNS & Web Server',
    topology: b.topology,
    instructions:
        '1. Press +30s twice and watch SW1 block one redundant link (amber light) via 802.1D STP.\n'
        '2. Inspect SW1 CLI -> "show spanning-tree" to verify Root Bridge and Altn BLK port.\n'
        '3. Open PC0 -> Desktop -> Web Browser and load "http://web.lab.local/index.html".',
  );
}
