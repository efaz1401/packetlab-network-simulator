import 'dart:io';

import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

/// Deterministically generates all 7 bundled `.apt.json` starter labs by running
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
  _writeLab(outDir, '06_nat_pat_and_acl.apt.json', _buildNatPatAndAcl());
  _writeLab(outDir, '07_port_security_and_ssh.apt.json', _buildPortSecurityAndSsh());
  stdout.writeln('Generated 7 starter labs in ${outDir.path}');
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

AptDocument _buildNatPatAndAcl() {
  final b = _LabBuilder();
  b.add('generic_pc', 'pc0', name: 'PC-Inside', x: 60, y: 215);
  b.add('generic_pc', 'pc1', name: 'PC-Admin', x: 60, y: 355);
  b.add('cisco_2960', 'sw0', name: 'SW-LAN', x: 190, y: 285);
  b.add('cisco_1941', 'r0', name: 'NAT-RTR', x: 330, y: 220);
  b.add('cisco_1941', 'r1', name: 'ISP-RTR', x: 490, y: 220);
  final srv = b.add('generic_server', 'srv0', name: 'Public-Web', x: 640, y: 220);

  b.link('pc0:FastEthernet0', 'sw0:FastEthernet0/1');
  b.link('pc1:FastEthernet0', 'sw0:FastEthernet0/2');
  b.link('r0:GigabitEthernet0/0', 'sw0:GigabitEthernet0/1');
  b.link('r0:Serial0/0/0', 'r1:Serial0/0/0', cable: CableType.serialDce);
  b.link('r1:GigabitEthernet0/0', 'srv0:FastEthernet0');

  b.setHostIp('pc0', '192.168.1.10/24', gateway: '192.168.1.1', dns: '203.0.113.10');
  b.setHostIp('pc1', '192.168.1.20/24', gateway: '192.168.1.1', dns: '203.0.113.10');
  b.setHostIp('srv0', '203.0.113.10/24', gateway: '203.0.113.1');

  srv.config.services = ServerServicesConfig(
    dhcpEnabled: false,
    dnsEnabled: true,
    httpEnabled: true,
    dnsRecords: [
      DnsRecord(name: 'ext.lab.local', type: DnsRecordType.a, value: '203.0.113.10'),
    ],
    httpPages: {
      '/index.html':
          '<html><body><h1>Public Web Server</h1><p>Reached ext.lab.local through PAT Overload &amp; Extended ACL FIREWALL!</p></body></html>',
    },
  );

  b.ios('sw0', ['en', 'conf t', 'hostname SW-LAN', 'end', 'wr']);
  b.ios('r0', [
    'en',
    'conf t',
    'hostname NAT-RTR',
    'int g0/0',
    'ip add 192.168.1.1 255.255.255.0',
    'ip nat inside',
    'no shut',
    'int s0/0/0',
    'ip add 198.51.100.1 255.255.255.248',
    'clock rate 64000',
    'ip nat outside',
    'no shut',
    'exit',
    'ip route 0.0.0.0 0.0.0.0 198.51.100.2',
    'access-list 1 permit 192.168.1.0 0.0.0.255',
    'ip nat inside source static 192.168.1.20 198.51.100.5',
    'ip nat inside source list 1 interface Serial0/0/0 overload',
    'ip access-list extended FIREWALL',
    'deny tcp any host 203.0.113.10 eq 23',
    'deny tcp host 192.168.1.20 host 203.0.113.10 eq 80',
    'permit ip any any',
    'exit',
    'int g0/0',
    'ip access-group FIREWALL in',
    'end',
    'wr',
  ]);
  b.ios('r1', [
    'en',
    'conf t',
    'hostname ISP-RTR',
    'int s0/0/0',
    'ip add 198.51.100.2 255.255.255.248',
    'no shut',
    'int g0/0',
    'ip add 203.0.113.1 255.255.255.0',
    'no shut',
    'end',
    'wr',
  ]);

  b.note(
    'note_1',
    20,
    12,
    'Inside LAN: 192.168.1.0/24\nPAT Overload on S0/0/0\nStatic NAT: .20 -> 198.51.100.5',
  );
  b.note(
    'note_2',
    250,
    12,
    'ACL FIREWALL (G0/0 in)\nDenies TCP:23 & .20 HTTP\nPermits Web/DNS/ICMP',
  );
  b.note(
    'note_3',
    465,
    310,
    'Public Web + DNS: 203.0.113.10\nhttp://ext.lab.local/index.html',
  );

  return AptDocument(
    title: '06 — NAT/PAT & Extended ACL Firewall',
    topology: b.topology,
    instructions:
        '1. Press +30s so SW-LAN STP converges, then open PC-Inside -> Web Browser and load "http://ext.lab.local/index.html".\n'
        '2. Inspect NAT-RTR CLI -> "show ip nat translations" and "show access-lists" to see PAT overload & ACL hit counts.\n'
        '3. Try Complex PDU (TCP:23 to 203.0.113.10) or HTTP from PC-Admin (.20) to observe FIREWALL ACL drops.',
  );
}

AptDocument _buildPortSecurityAndSsh() {
  final b = _LabBuilder();
  b.add('cisco_1941', 'r0', name: 'R-MGMT', x: 270, y: 90);
  b.add('cisco_2960', 'sw0', name: 'SW-SEC', x: 270, y: 225);
  b.add('generic_pc', 'pc0', name: 'PC-Admin', x: 90, y: 295);
  b.add('generic_pc', 'pc1', name: 'PC-User', x: 450, y: 295);

  b.link('r0:GigabitEthernet0/0', 'sw0:GigabitEthernet0/1');
  b.link('pc0:FastEthernet0', 'sw0:FastEthernet0/1');
  b.link('pc1:FastEthernet0', 'sw0:FastEthernet0/2');

  b.setHostIp('pc0', '10.70.1.10/24', gateway: '10.70.1.1');
  b.setHostIp('pc1', '10.70.1.20/24', gateway: '10.70.1.1');

  b.ios('sw0', [
    'en',
    'conf t',
    'hostname SW-SEC',
    'int fa0/1',
    'switchport mode access',
    'switchport port-security',
    'switchport port-security maximum 1',
    'switchport port-security mac-address sticky',
    'switchport port-security violation restrict',
    'int fa0/2',
    'switchport mode access',
    'switchport port-security',
    'switchport port-security maximum 1',
    'switchport port-security mac-address sticky',
    'switchport port-security violation shutdown',
    'int vlan 1',
    'ip add 10.70.1.2 255.255.255.0',
    'no shut',
    'exit',
    'ip default-gateway 10.70.1.1',
    'ip domain-name lab.local',
    'username admin secret cisco123',
    'crypto key generate rsa',
    'ip ssh version 2',
    'line vty 0 4',
    'transport input ssh',
    'login local',
    'end',
    'wr',
  ]);
  b.ios('r0', [
    'en',
    'conf t',
    'hostname R-MGMT',
    'int g0/0',
    'ip add 10.70.1.1 255.255.255.0',
    'no shut',
    'exit',
    'ip domain-name lab.local',
    'username admin secret cisco123',
    'crypto key generate rsa',
    'ip ssh version 2',
    'line vty 0 4',
    'transport input ssh',
    'login local',
    'end',
    'wr',
  ]);

  b.note(
    'note_1',
    16,
    36,
    'Mgmt Subnet: 10.70.1.0/24\nR-MGMT: .1  |  SW-SEC: .2',
  );
  b.note(
    'note_2',
    344,
    36,
    'SSHv2 Only (1024-bit RSA)\nadmin / cisco123\ntransport input ssh',
  );
  b.note(
    'note_3',
    180,
    310,
    'Port Security on Fa0/1-2\nMax 1 MAC + Sticky',
  );

  return AptDocument(
    title: '07 — Switch Port Security & SSH Management',
    topology: b.topology,
    instructions:
        '1. Press +30s for STP, then open PC-Admin -> Desktop -> Telnet / SSH Client (SSH, 10.70.1.2, admin, cisco123).\n'
        '2. Or use PC-Admin -> Command Prompt: run "ssh -l admin 10.70.1.2" (notice "telnet 10.70.1.2" is refused!).\n'
        '3. On SW-SEC CLI run "show ip ssh" and "show port-security interface fa0/1" to inspect sticky MAC bindings.',
  );
}
