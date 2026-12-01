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
}
