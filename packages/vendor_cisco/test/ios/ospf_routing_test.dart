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

    lab.cli('r1').run([
      'en',
      'conf t',
      'int lo0',
      'ip add 1.1.1.1 255.255.255.255',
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
      'router-id 2.2.2.2',
      'network 10.0.0.0 0.255.255.255 area 0',
      'end',
    ]);
    lab.cli('r3').run([
      'en',
      'conf t',
      'int lo0',
      'ip add 3.3.3.3 255.255.255.255',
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
    expect(lab.dev('r1').runtime.ospf.electedRouterId.toString(), '1.1.1.1');
    expect(lab.dev('r2').runtime.ospf.electedRouterId.toString(), '2.2.2.2');
    expect(lab.dev('r3').runtime.ospf.electedRouterId.toString(), '3.3.3.3');
    expect(
      lab.cli('r1').run(['show ip ospf neighbor']).single,
      allOf(contains('2.2.2.2'), contains('FULL/  -')),
    );
    expect(
      lab.cli('r1').run(['show ip protocols']).single,
      allOf(contains('ospf 1'), contains('1.1.1.1')),
    );
    final route = RoutingTable.buildFor(lab.dev('r1'), lab.topology)
        .lookup(Ipv4Address.parse('192.168.3.50'));
    expect(route?.source, RouteSource.ospf);
    expect(route?.nextHop.toString(), '10.12.0.2'); // chose R2 Gigabit path (cost 3) over direct Serial (cost 65)!
    expect(route?.metric, 3);
  });

  test('disabling_ospf_clears_dynamic_routes_and_neighbors', () {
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
      'ip add 172.16.2.1 255.255.255.0',
      'no shut',
      'router ospf 1',
      'network 10.0.0.0 0.0.0.3 area 0',
      'network 172.16.2.0 0.0.0.255 area 0',
      'end',
    ]);
    lab.engine.fastForward(25000);
    expect(lab.dev('r1').runtime.dynamicRoutes, isNotEmpty);

    lab.cli('r1').run(['conf t', 'no router ospf 1', 'end']);
    expect(lab.dev('r1').runtime.dynamicRoutes, isEmpty);
    expect(lab.dev('r1').runtime.ospf.neighbors, isEmpty);
  });
}
