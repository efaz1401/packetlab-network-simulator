import 'dart:io';

import 'package:test/test.dart';

import '../support/cisco_lab.dart';

void main() {
  test(
    'interface range, VLANs, trunk, Router-on-a-Stick CLI, and show commands work end-to-end',
    () {
      final lab = CiscoLab()
        ..add('generic_pc', 'pc1')
        ..add('generic_pc', 'pc2')
        ..add('cisco_2960', 'sw0')
        ..add('cisco_1941', 'r0')
        ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/1')
        ..link('pc2:FastEthernet0', 'sw0:FastEthernet0/2')
        ..link('sw0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0');

      lab.cli('sw0').run([
        'en',
        'conf t',
        'vlan 10',
        'name SALES',
        'vlan 20',
        'name ENG',
        'exit',
        'int range fa0/1-1',
        'switchport mode access',
        'switchport access vlan 10',
        'spanning-tree portfast',
        'exit',
        'int fa0/2',
        'switchport mode access',
        'switchport access vlan 20',
        'spanning-tree portfast',
        'exit',
        'int g0/1',
        'switchport mode trunk',
        'end',
      ]);
      lab.cli('r0').run([
        'en',
        'conf t',
        'int g0/0',
        'no shut',
        'exit',
        'int g0/0.10',
        'encapsulation dot1Q 10',
        'ip add 10.0.10.1 255.255.255.0',
        'exit',
        'int g0/0.20',
        'encapsulation dot1Q 20',
        'ip add 10.0.20.1 255.255.255.0',
        'end',
      ]);
      lab.setHostIp('pc1', '10.0.10.10/24', gateway: '10.0.10.1');
      lab.setHostIp('pc2', '10.0.20.10/24', gateway: '10.0.20.1');
      lab.engine.fastForward(35000);

      expect(
        lab.host('pc1').runJob('ping 10.0.20.10').join('\n'),
        contains('Reply from 10.0.20.10'),
      );
      final vlanOut = lab.normalizeIos(
        lab.cli('sw0').run(['show vlan brief']).single,
      );
      final goldenVlan = File(
        'test/goldens/show_vlan_brief.txt',
      ).readAsStringSync().trim().replaceAll('\r\n', '\n');
      expect(vlanOut, goldenVlan);

      expect(
        lab.cli('sw0').run(['show spanning-tree']).single,
        allOf(contains('VLAN0001'), contains('32769')),
      );
      expect(
        lab.cli('sw0').run(['show interfaces trunk']).single,
        contains('Gig0/1'),
      );
      lab.engine.fastForward(61000);
      expect(
        lab.cli('sw0').run(['show cdp neighbors']).single,
        contains('Router'),
      );
    },
  );
}
