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
        'Serial0/0/0': InterfaceConfig(
          name: 'Serial0/0/0',
          adminUp: true,
          clockRate: 64000,
        ),
      },
      staticRoutes: [
        StaticRoute(
          network: Ipv4Address.parse('10.0.2.0'),
          mask: SubnetMask.fromPrefixLength(24),
          nextHop: Ipv4Address.parse('10.0.12.2'),
        ),
      ],
      lines: {'con 0': LineConfig(password: 'class', login: true)},
    );
    final decoded = DeviceConfig.fromJson(cfg.toJson());
    expect(decoded.hostname, 'R1');
    expect(decoded.enableSecret, 'cisco');
    expect(decoded.bannerMotd, 'Authorized Only');
    expect(decoded.interfaces['GigabitEthernet0/0']!.ip.toString(), '192.168.1.1');
    expect(decoded.interfaces['Serial0/0/0']!.clockRate, 64000);
    expect(decoded.staticRoutes.single.nextHop.toString(), '10.0.12.2');
    expect(decoded.lines['con 0']!.login, isTrue);

    final clone = cfg.copy()..hostname = 'R2';
    expect(cfg.hostname, 'R1');
    expect(clone.hostname, 'R2');
  });

  test('DeviceConfig JSON round-trips all S3 switching, VLAN, trunk, and STP fields', () {
    final swCfg = DeviceConfig(
      hostname: 'SW1',
      vlans: {1: 'default', 10: 'SALES', 20: 'ENG'},
      stpPriority: 4096,
      ipRouting: true,
      interfaces: {
        'FastEthernet0/1': InterfaceConfig(
          name: 'FastEthernet0/1',
          adminUp: true,
          mode: SwitchportMode.access,
          accessVlan: 10,
          portFast: true,
        ),
        'GigabitEthernet0/1': InterfaceConfig(
          name: 'GigabitEthernet0/1',
          adminUp: true,
          mode: SwitchportMode.trunk,
          nonegotiate: true,
          nativeVlan: 99,
          trunkAllowed: {10, 20, 99},
        ),
        'GigabitEthernet0/2': InterfaceConfig(
          name: 'GigabitEthernet0/2',
          adminUp: true,
          isRoutedPort: true,
          ip: Ipv4Address.parse('10.1.1.1'),
          mask: SubnetMask.fromPrefixLength(30),
        ),
        'GigabitEthernet0/0.10': InterfaceConfig(
          name: 'GigabitEthernet0/0.10',
          adminUp: true,
          dot1qVlan: 10,
          dot1qNative: true,
        ),
      },
    );
    final decoded = DeviceConfig.fromJson(swCfg.toJson());
    expect(decoded.vlans, {1: 'default', 10: 'SALES', 20: 'ENG'});
    expect(decoded.stpPriority, 4096);
    expect(decoded.interfaces['FastEthernet0/1']!.mode, SwitchportMode.access);
    expect(decoded.interfaces['FastEthernet0/1']!.accessVlan, 10);
    expect(decoded.interfaces['FastEthernet0/1']!.portFast, isTrue);
    expect(decoded.interfaces['GigabitEthernet0/1']!.mode, SwitchportMode.trunk);
    expect(decoded.interfaces['GigabitEthernet0/1']!.nonegotiate, isTrue);
    expect(decoded.interfaces['GigabitEthernet0/1']!.nativeVlan, 99);
    expect(decoded.interfaces['GigabitEthernet0/1']!.trunkAllowed, {10, 20, 99});
    expect(decoded.interfaces['GigabitEthernet0/2']!.isRoutedPort, isTrue);
    expect(decoded.interfaces['GigabitEthernet0/0.10']!.dot1qVlan, 10);
    expect(decoded.interfaces['GigabitEthernet0/0.10']!.dot1qNative, isTrue);
  });

  test('DeviceConfig JSON round-trips all S4 DHCP/DNS/HTTP service fields', () {
    final srvCfg = DeviceConfig(
      hostname: 'SRV1',
      dhcpExcluded: [
        (Ipv4Address.parse('192.168.10.1'), Ipv4Address.parse('192.168.10.10')),
      ],
      dhcpPools: [
        DhcpPoolConfig(
          name: 'LAN10',
          network: Ipv4Address.parse('192.168.10.0'),
          mask: SubnetMask.fromPrefixLength(24),
          defaultRouter: Ipv4Address.parse('192.168.10.1'),
          dnsServer: Ipv4Address.parse('192.168.10.5'),
        ),
      ],
      interfaces: {
        'GigabitEthernet0/0': InterfaceConfig(
          name: 'GigabitEthernet0/0',
          adminUp: true,
          ipFromDhcp: true,
          helperAddress: Ipv4Address.parse('192.168.20.5'),
        ),
      },
      services: ServerServicesConfig(
        dhcpEnabled: true,
        dnsEnabled: true,
        httpEnabled: true,
        dnsRecords: [
          DnsRecord(name: 'web.local', type: DnsRecordType.a, value: '10.0.0.5'),
        ],
        httpPages: {'/index.html': '<h1>Hi</h1>'},
      ),
    );
    final decoded = DeviceConfig.fromJson(srvCfg.toJson());
    expect(decoded.dhcpExcluded.single.$2.toString(), '192.168.10.10');
    expect(decoded.dhcpPools.single.name, 'LAN10');
    expect(decoded.interfaces['GigabitEthernet0/0']!.ipFromDhcp, isTrue);
    expect(
      decoded.interfaces['GigabitEthernet0/0']!.helperAddress.toString(),
      '192.168.20.5',
    );
    expect(decoded.services!.dnsEnabled, isTrue);
    expect(decoded.services!.dnsRecords.single.name, 'web.local');
    expect(decoded.services!.httpPages['/index.html'], '<h1>Hi</h1>');
  });

  test('DeviceConfig JSON round-trips S5 RipConfig and OspfConfig fields', () {
    final rtrCfg = DeviceConfig(
      hostname: 'R-DYN',
      rip: RipConfig(
        version: 2,
        autoSummary: false,
        defaultInfoOriginate: true,
        networks: [Ipv4Address.parse('10.0.0.0'), Ipv4Address.parse('192.168.1.0')],
        passiveInterfaces: {'GigabitEthernet0/0'},
      ),
      ospf: OspfConfig(
        processId: 1,
        routerId: Ipv4Address.parse('1.1.1.1'),
        defaultInfoOriginate: true,
        networks: [
          OspfNetworkStatement(
            network: Ipv4Address.parse('10.0.0.0'),
            wildcard: Ipv4Address.parse('0.0.0.3'),
            area: 0,
          ),
        ],
        passiveInterfaces: {'GigabitEthernet0/1'},
      ),
    );
    final decoded = DeviceConfig.fromJson(rtrCfg.toJson());
    expect(decoded.rip!.version, 2);
    expect(decoded.rip!.autoSummary, isFalse);
    expect(decoded.rip!.defaultInfoOriginate, isTrue);
    expect(decoded.rip!.networks.map((e) => e.toString()), ['10.0.0.0', '192.168.1.0']);
    expect(decoded.rip!.passiveInterfaces, {'GigabitEthernet0/0'});
    expect(decoded.ospf!.processId, 1);
    expect(decoded.ospf!.routerId.toString(), '1.1.1.1');
    expect(decoded.ospf!.defaultInfoOriginate, isTrue);
    expect(decoded.ospf!.networks.single.wildcard.toString(), '0.0.0.3');
    expect(decoded.ospf!.networks.single.area, 0);
    expect(decoded.ospf!.passiveInterfaces, {'GigabitEthernet0/1'});
  });

  test('DeviceConfig JSON round-trips portSecurity, ospfCost, ospfPriority, ipHosts and loads legacy JSON', () {
    final cfg = DeviceConfig(
      hostname: 'SW-SEC',
      ipHosts: {'srv1': Ipv4Address.parse('10.0.0.50')},
      interfaces: {
        'FastEthernet0/1': InterfaceConfig(
          name: 'FastEthernet0/1',
          adminUp: true,
          mode: SwitchportMode.access,
          portSecurity: PortSecurityConfig(
            enabled: true,
            maxMacAddresses: 2,
            sticky: true,
            violation: PortSecurityViolation.restrict,
            allowedMacs: {'0200.0000.0001'},
          ),
        ),
        'GigabitEthernet0/0': InterfaceConfig(
          name: 'GigabitEthernet0/0',
          adminUp: true,
          ospfCost: 50,
          ospfPriority: 10,
        ),
      },
    );
    final decoded = DeviceConfig.fromJson(cfg.toJson());
    final ps = decoded.interfaces['FastEthernet0/1']!.portSecurity!;
    expect(ps.enabled, isTrue);
    expect(ps.maxMacAddresses, 2);
    expect(ps.sticky, isTrue);
    expect(ps.violation, PortSecurityViolation.restrict);
    expect(ps.allowedMacs, {'0200.0000.0001'});
    expect(decoded.interfaces['GigabitEthernet0/0']!.ospfCost, 50);
    expect(decoded.interfaces['GigabitEthernet0/0']!.ospfPriority, 10);
    expect(decoded.ipHosts['srv1'].toString(), '10.0.0.50');

    final cloned = cfg.copy();
    cloned.ipHosts['srv2'] = Ipv4Address.parse('10.0.0.51');
    cloned.interfaces['FastEthernet0/1']!.portSecurity!.allowedMacs.add('0200.0000.0002');
    expect(cfg.ipHosts.containsKey('srv2'), isFalse);
    expect(cfg.interfaces['FastEthernet0/1']!.portSecurity!.allowedMacs.length, 1);

    // Legacy v1.0.0-beta JSON lacking new fields deserializes cleanly with defaults.
    final legacyJson = <String, Object?>{
      'hostname': 'LEGACY',
      'interfaces': {
        'FastEthernet0/1': {'name': 'FastEthernet0/1', 'adminUp': true},
      },
    };
    final legacy = DeviceConfig.fromJson(legacyJson);
    expect(legacy.ipHosts, isEmpty);
    expect(legacy.interfaces['FastEthernet0/1']!.portSecurity, isNull);
    expect(legacy.interfaces['FastEthernet0/1']!.ospfCost, isNull);
    expect(legacy.interfaces['FastEthernet0/1']!.ospfPriority, isNull);
  });
}
