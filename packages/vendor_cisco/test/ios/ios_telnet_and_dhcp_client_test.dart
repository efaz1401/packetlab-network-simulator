import 'package:test/test.dart';
import '../support/cisco_lab.dart';

void main() {
  test('cisco_ios_exec_telnet_opens_vty_session_and_router_dhcp_client_acquires_lease', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..link('r1:GigabitEthernet0/0', 'r2:GigabitEthernet0/0');

    // Configure R2 as DHCP server + VTY Telnet server
    lab.cli('r2').run([
      'en',
      'conf t',
      'hostname R2',
      'ip dhcp excluded-address 10.50.0.1',
      'ip dhcp pool WAN',
      'network 10.50.0.0 255.255.255.0',
      'default-router 10.50.0.1',
      'exit',
      'int g0/0',
      'ip add 10.50.0.1 255.255.255.0',
      'no shut',
      'line vty 0 4',
      'password ciscovty',
      'login',
      'end',
    ]);

    // Configure R1 g0/0 as DHCP client -> should automatically request & obtain 10.50.0.2!
    lab.cli('r1').run([
      'en',
      'conf t',
      'hostname R1',
      'int g0/0',
      'ip address dhcp',
      'no shut',
      'end',
    ]);
    lab.engine.fastForward(5000);
    expect(lab.dev('r1').config.interfaces['GigabitEthernet0/0']!.ip.toString(), '10.50.0.2');

    // Telnet from R1 EXEC -> R2 VTY
    final connectLines = lab.cli('r1').runJob('telnet 10.50.0.1');
    expect(connectLines.join('\n'), contains('Open'));
    expect(lab.cli('r1').prompt, 'Password: ');

    lab.cli('r1').run(['ciscovty']);
    expect(lab.cli('r1').prompt, 'R2>');
    expect(lab.cli('r1').run(['show version']).single, contains('Hostname: R2'));

    lab.cli('r1').run(['exit']);
    expect(lab.cli('r1').prompt, 'R1#');
  });

  test('no_router_ospf_requires_matching_process_id_and_reload_restarts_stp', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_2960', 'sw0');
    lab.cli('r1').run(['en', 'conf t', 'router ospf 1', 'end']);
    lab.cli('r1').run(['conf t', 'no router ospf 2', 'end']);
    expect(lab.dev('r1').config.ospf, isNotNull);
    lab.cli('r1').run(['conf t', 'no router ospf 1', 'end']);
    expect(lab.dev('r1').config.ospf, isNull);

    // Reload switch and verify STP stack restarts cleanly
    lab.cli('sw0').run(['en', 'reload']);
    lab.engine.fastForward(35000);
    expect(lab.dev('sw0').runtime.stp.isRootBridge, isTrue);
  });
}
