import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/cisco_lab.dart';

void main() {
  test(
    'two-router Serial WAN lab configured purely via Cisco IOS CLI passes PC ping, tracert, and arp -a',
    () {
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
      lab.cli('r0').run([
        'en',
        'conf t',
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
      ]);
      lab.cli('r1').run([
        'en',
        'conf t',
        'int s0/0/0',
        'ip add 10.0.12.2 255.255.255.252',
        'no shut',
        'int g0/0',
        'ip add 10.0.2.1 255.255.255.0',
        'no shut',
        'exit',
        'ip route 10.0.1.0 255.255.255.0 10.0.12.1',
        'end',
      ]);
      lab.engine.fastForward(35000);

      final ipOut = lab.host('pc0').run(['ipconfig /all']).join('\n');
      expect(ipOut, allOf(contains('10.0.1.10'), contains('255.255.255.0'), contains('10.0.1.1')));

      final pingOut = lab.host('pc0').runJob('ping 10.0.2.10').join('\n');
      expect(pingOut, contains('Reply from 10.0.2.10'));

      final traceOut = lab.host('pc0').runJob('tracert 10.0.2.10').join('\n');
      expect(
        traceOut,
        allOf(
          contains('10.0.1.1'),
          contains('10.0.12.2'),
          contains('10.0.2.10'),
        ),
      );
      expect(lab.host('pc0').run(['arp -a']).join('\n'), contains('10.0.1.1'));
    },
  );
}
