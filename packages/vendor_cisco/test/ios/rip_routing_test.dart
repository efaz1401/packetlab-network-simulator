import 'package:sim_core/sim_core.dart';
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
    lab.cli('r1').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 10.1.0.1 255.255.255.0',
      'no shut',
      'int g0/1',
      'ip add 10.12.0.1 255.255.255.252',
      'no shut',
      'router rip',
      'version 2',
      'no auto-summary',
      'network 10.0.0.0',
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
      'router rip',
      'version 2',
      'no auto-summary',
      'network 10.0.0.0',
      'end',
    ]);
    lab.cli('r3').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 10.23.0.2 255.255.255.252',
      'no shut',
      'int g0/1',
      'ip add 10.3.0.1 255.255.255.0',
      'no shut',
      'router rip',
      'version 2',
      'no auto-summary',
      'network 10.0.0.0',
      'end',
    ]);

    lab.engine.fastForward(65000);
    final routeOut = lab.cli('r1').run(['show ip route']).single;
    expect(routeOut, allOf(contains('R'), contains('10.3.0.0/24'), contains('[120/2]')));
    expect(lab.host('pc1').runJob('ping 10.3.0.10').join('\n'), contains('Reply from 10.3.0.10'));

    // Split horizon verification: r2 learned 10.1.0.0/24 from g0/0 so must NOT advertise it back to r1.
    // Check that r1's route to 10.1.0.0/24 remains connected and r1 has no RIP route for 10.1.0.0/24.
    expect(
      lab.dev('r1').runtime.rip.learned.keys.any((k) => k.$1.toString() == '10.1.0.0'),
      isFalse,
    );

    // Shut r3 LAN and advance past 240s flush -> route removed from r1
    lab.cli('r3').run(['conf t', 'int g0/1', 'shutdown', 'end']);
    lab.engine.fastForward(250000);
    expect(lab.cli('r1').run(['show ip route']).single, isNot(contains('10.3.0.0/24')));

    // Disabling RIP clears learned RIP dynamic routes immediately
    lab.cli('r1').run(['conf t', 'no router rip', 'end']);
    expect(lab.dev('r1').config.rip, isNull);
    expect(
      lab.dev('r1').runtime.dynamicRoutes.where((r) => r.source == RouteSource.rip),
      isEmpty,
    );
  });
}
