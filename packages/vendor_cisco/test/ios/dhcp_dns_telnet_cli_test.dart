import 'package:test/test.dart';

import '../support/cisco_lab.dart';

void main() {
  test(
    'router DHCP pool CLI leases IP to PC via ipconfig /renew and show ip dhcp binding',
    () {
      final lab = CiscoLab()
        ..add('cisco_1941', 'r0')
        ..add('generic_pc', 'pc0')
        ..link('r0:GigabitEthernet0/0', 'pc0:FastEthernet0');
      lab.cli('r0').run([
        'en',
        'conf t',
        'int g0/0',
        'ip add 192.168.1.1 255.255.255.0',
        'no shut',
        'exit',
        'ip dhcp excluded-address 192.168.1.1 192.168.1.10',
        'ip dhcp pool LAN',
        'network 192.168.1.0 255.255.255.0',
        'default-router 192.168.1.1',
        'dns-server 192.168.1.5',
        'end',
      ]);
      final out = lab.host('pc0').runJob('ipconfig /renew').join('\n');
      expect(out, contains('192.168.1.11'));
      expect(
        lab.cli('r0').run(['show ip dhcp binding']).single,
        contains('192.168.1.11'),
      );
    },
  );

  test('telnet_enforces_vty_password_policy', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r0')
      ..add('generic_pc', 'pc0')
      ..link('r0:GigabitEthernet0/0', 'pc0:FastEthernet0');
    lab.cli('r0').run([
      'en',
      'conf t',
      'hostname CoreR0',
      'int g0/0',
      'ip add 10.0.0.1 255.255.255.0',
      'no shut',
      'line vty 0 4',
      'login',
      'end',
    ]);
    lab.setHostIp('pc0', '10.0.0.2/24', gateway: '10.0.0.1');

    // No password set on vty -> rejected
    expect(
      lab.host('pc0').runJob('telnet 10.0.0.1').join('\n'),
      contains('Password required, but none set'),
    );

    // Set vty password -> connects, prompts Password:, enters remote Cisco IOS session
    lab.cli('r0').run([
      'conf t',
      'line vty 0 4',
      'password cisco',
      'login',
      'end',
    ]);
    final host = lab.host('pc0');
    host.runJob('telnet 10.0.0.1');
    expect(host.prompt, 'Password: ');
    host.run(['cisco']);
    expect(host.prompt, 'CoreR0>');
    host.run(['exit']);
    expect(host.prompt, r'C:\>');
  });
}
