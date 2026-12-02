import 'dart:io';

import 'package:test/test.dart';

import '../support/cisco_lab.dart';

void main() {
  test(
    'configures router via abbreviated IOS commands, matches golden show ip int brief and route, and handles do/wr/reload',
    () {
      final lab = CiscoLab()
        ..add('cisco_1941', 'r0')
        ..add('cisco_2960', 'sw0')
        ..link('r0:GigabitEthernet0/0', 'sw0:FastEthernet0/1');
      final out = lab.cli('r0').run([
        'en',
        'conf t',
        'hostname R1',
        'int g0/0',
        'ip add 192.168.1.1 255.255.255.0',
        'no shut',
        'do sh ip int br',
        'end',
        'wr',
      ]);
      expect(
        out.join('\n'),
        contains(
          '%LINK-5-CHANGED: Interface GigabitEthernet0/0, changed state to up',
        ),
      );
      expect(lab.cli('r0').prompt, 'R1#');

      // Overlapping subnet on g0/1 must fail cleanly
      final overlap = lab.cli('r0').run([
        'conf t',
        'int g0/1',
        'ip add 192.168.1.2 255.255.255.0',
        'end',
      ]);
      expect(
        overlap.join('\n'),
        contains('% 192.168.1.0 overlaps with GigabitEthernet0/0'),
      );

      // Unsaved hostname change lost on reload; saved R1 + g0/0 IP preserved
      lab.cli('r0').run(['conf t', 'hostname UNSAVED', 'end', 'reload']);
      expect(lab.dev('r0').config.hostname, 'R1');
      expect(
        lab.dev('r0').config.interfaces['GigabitEthernet0/0']!.ip.toString(),
        '192.168.1.1',
      );

      // Golden check: show ip interface brief
      final brief = lab.normalizeIos(
        lab.cli('r0').run(['show ip interface brief']).single,
      );
      final goldenBrief = File(
        'test/goldens/show_ip_int_brief.txt',
      ).readAsStringSync().trim().replaceAll('\r\n', '\n');
      expect(brief, goldenBrief);

      // Golden check: show ip route
      lab.cli('r0').run([
        'en',
        'conf t',
        'ip route 10.0.2.0 255.255.255.0 192.168.1.254',
        'end',
      ]);
      final route = lab.normalizeIos(
        lab.cli('r0').run(['show ip route']).single,
      );
      final goldenRoute = File(
        'test/goldens/show_ip_route.txt',
      ).readAsStringSync().trim().replaceAll('\r\n', '\n');
      expect(route, goldenRoute);
    },
  );

  test(
    'enable secret gates Privileged EXEC with Password prompt and rejects bad secrets',
    () {
      final lab = CiscoLab()..add('cisco_1941', 'r0');
      lab.cli('r0').run([
        'en',
        'conf t',
        'enable secret class',
        'end',
        'disable',
      ]);
      expect(lab.cli('r0').prompt, 'Router>');
      lab.cli('r0').run(['enable']);
      expect(lab.cli('r0').prompt, 'Password: ');
      final wrong = lab.cli('r0').run(['wrong1', 'wrong2', 'wrong3']);
      expect(wrong.join('\n'), contains('% Bad secrets'));
      expect(lab.cli('r0').prompt, 'Router>');
      lab.cli('r0').run(['enable', 'class']);
      expect(lab.cli('r0').prompt, 'Router#');
    },
  );

  test('line con 0 login gates console access after logout', () {
    final lab = CiscoLab()..add('cisco_1941', 'r0');
    lab.cli('r0').run([
      'en',
      'conf t',
      'line con 0',
      'password cisco',
      'login',
      'end',
      'disable',
      'exit',
    ]);
    expect(lab.cli('r0').prompt, 'Password: ');
    lab.cli('r0').run(['cisco']);
    expect(lab.cli('r0').prompt, 'Router>');
  });

  test('router IOS ping streams async .!!!! output through SimulationEngine', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r0')
      ..add('generic_pc', 'pc0')
      ..link('r0:GigabitEthernet0/0', 'pc0:FastEthernet0');
    lab.setHostIp('pc0', '10.0.0.2/24', gateway: '10.0.0.1');
    lab.cli('r0').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 10.0.0.1 255.255.255.0',
      'no shut',
      'end',
    ]);
    final out = lab.cli('r0').runJob('ping 10.0.0.2').join('\n');
    expect(out, contains('.!!!!'));
    expect(out, contains('Success rate is 80 percent (4/5)'));
  });

  test('banner_motd_round_trips_caret_c_delimiter_from_running_config', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r0')
      ..add('cisco_1941', 'r1');
    lab.cli('r0').run([
      'en',
      'conf t',
      'banner motd ^CHello Lab^C',
      'end',
    ]);
    expect(lab.dev('r0').config.bannerMotd, 'Hello Lab');

    final running = lab.cli('r0').run(['show running-config']).single;
    expect(running, contains('banner motd ^CHello Lab^C'));

    // Paste full show running-config output back into a fresh device.
    lab.cli('r1').session.pasteLines('en\nconf t\n$running');
    expect(lab.dev('r1').config.bannerMotd, 'Hello Lab');

    // Single-char delimiters remain supported alongside ^C.
    lab.cli('r1').run(['conf t', 'banner motd #Maintenance Window#', 'end']);
    expect(lab.dev('r1').config.bannerMotd, 'Maintenance Window');
  });
}
