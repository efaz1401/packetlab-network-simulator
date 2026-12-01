import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('ad_precedence_prefers_ospf_over_rip_and_static_over_ospf', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..link('r1:GigabitEthernet0/0', 'r2:GigabitEthernet0/0');
    lab.cli('r1').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 10.0.0.1 255.255.255.252',
      'no shut',
      'router rip',
      'version 2',
      'no auto-summary',
      'network 10.0.0.0',
      'router ospf 1',
      'network 10.0.0.0 0.0.0.3 area 0',
      'end',
    ]);
    lab.cli('r2').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 10.0.0.2 255.255.255.252',
      'no shut',
      'int g0/1',
      'ip add 192.168.50.1 255.255.255.0',
      'no shut',
      'router rip',
      'version 2',
      'no auto-summary',
      'network 10.0.0.0',
      'network 192.168.50.0',
      'router ospf 1',
      'network 10.0.0.0 0.0.0.3 area 0',
      'network 192.168.50.0 0.0.0.255 area 0',
      'end',
    ]);
    lab.engine.fastForward(45000);
    // Verify BOTH RIP (AD 120) and OSPF (AD 110) actually learned 192.168.50.0/24,
    // and RoutingTable prefers OSPF over RIP by AD precedence.
    expect(
      lab.dev('r1').runtime.dynamicRoutes.any(
        (r) => r.source == RouteSource.rip && r.network.toString() == '192.168.50.0',
      ),
      isTrue,
    );
    expect(
      lab.dev('r1').runtime.dynamicRoutes.any(
        (r) => r.source == RouteSource.ospf && r.network.toString() == '192.168.50.0',
      ),
      isTrue,
    );
    expect(
      RoutingTable.buildFor(lab.dev('r1'), lab.topology)
          .lookup(Ipv4Address.parse('192.168.50.5'))
          ?.source,
      RouteSource.ospf,
    );

    lab.cli('r1').run(['conf t', 'ip route 192.168.50.0 255.255.255.0 10.0.0.2', 'end']);
    expect(
      RoutingTable.buildFor(lab.dev('r1'), lab.topology)
          .lookup(Ipv4Address.parse('192.168.50.5'))
          ?.source,
      RouteSource.staticRoute,
    );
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
    lab.cli('r1').run([
      'en',
      'conf t',
      'int s0/0/0',
      'ip add 10.13.0.1 255.255.255.252',
      'clock rate 64000',
      'no shut',
      'int g0/0',
      'ip add 10.12.0.1 255.255.255.252',
      'no shut',
      'router ospf 1',
      'network 10.0.0.0 0.255.255.255 area 0',
      'end',
    ]);
    lab.cli('r2').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 10.12.0.2 255.255.255.252',
      'no shut',
      'int g0/1',
      'ip add 10.23.0.1 255.255.255.252',
      'no shut',
      'router ospf 1',
      'network 10.0.0.0 0.255.255.255 area 0',
      'end',
    ]);
    lab.cli('r3').run([
      'en',
      'conf t',
      'int s0/0/0',
      'ip add 10.13.0.2 255.255.255.252',
      'no shut',
      'int g0/0',
      'ip add 10.23.0.2 255.255.255.252',
      'no shut',
      'int g0/1',
      'ip add 192.168.3.1 255.255.255.0',
      'no shut',
      'router ospf 1',
      'network 10.0.0.0 0.255.255.255 area 0',
      'network 192.168.3.0 0.0.0.255 area 0',
      'end',
    ]);
    lab.engine.fastForward(45000);
    expect(
      RoutingTable.buildFor(lab.dev('r1'), lab.topology)
          .lookup(Ipv4Address.parse('192.168.3.10'))
          ?.nextHop
          .toString(),
      '10.12.0.2',
    );

    // Shut primary Gigabit link -> after 45s dead interval, reroutes via Serial 10.13.0.2!
    lab.cli('r1').run(['conf t', 'int g0/0', 'shutdown', 'end']);
    lab.engine.fastForward(45000);
    expect(
      RoutingTable.buildFor(lab.dev('r1'), lab.topology)
          .lookup(Ipv4Address.parse('192.168.3.10'))
          ?.nextHop
          .toString(),
      '10.13.0.2',
    );
    expect(lab.cli('r1').runJob('ping 192.168.3.10').join('\n'), contains('!'));
  });
}
