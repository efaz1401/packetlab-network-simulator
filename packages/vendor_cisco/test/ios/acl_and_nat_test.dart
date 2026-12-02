import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/cisco_lab.dart';

void main() {
  test('standard_numbered_acl_blocks_host_permits_others_and_counts_hits', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc0')
      ..add('generic_pc', 'pc1')
      ..add('cisco_2960', 'sw0')
      ..add('cisco_1941', 'r0')
      ..add('generic_server', 'srv0')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/2')
      ..link('sw0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'srv0:FastEthernet0');

    lab.setHostIp('pc0', '192.168.1.10/24', gateway: '192.168.1.1');
    lab.setHostIp('pc1', '192.168.1.11/24', gateway: '192.168.1.1');
    lab.setHostIp('srv0', '10.0.2.5/24', gateway: '10.0.2.1');

    lab.cli('r0').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 192.168.1.1 255.255.255.0',
      'no shut',
      'exit',
      'int g0/1',
      'ip add 10.0.2.1 255.255.255.0',
      'no shut',
      'exit',
      'access-list 10 deny host 192.168.1.10',
      'access-list 10 permit any',
      'int g0/1',
      'ip access-group 10 out',
      'end',
    ]);

    lab.engine.fastForward(35000);

    final pc0Ping = lab.engine.startPing('pc0', Ipv4Address.parse('10.0.2.5'), count: 4);
    lab.engine.runUntil(() => pc0Ping.isDone);
    expect(pc0Ping.result.received, 0);

    final pc1Ping = lab.engine.startPing('pc1', Ipv4Address.parse('10.0.2.5'), count: 4);
    lab.engine.runUntil(() => pc1Ping.isDone);
    expect(pc1Ping.result.received, greaterThanOrEqualTo(3));

    final showAcl = lab.cli('r0').run(['show access-lists']).single;
    expect(showAcl, contains('Standard IP access list 10'));
    expect(showAcl, contains('10 deny host 192.168.1.10 (4 match(es))'));
    expect(showAcl, contains('20 permit any (4 match(es))'));

    // Simulation Mode records Layer 3 OsiAction.drop for ACL-blocked traffic.
    lab.engine.mode = SimMode.simulation;
    final pdu = lab.engine.sendSimplePdu('pc0', 'srv0');
    for (var i = 0; i < 20 && pdu.status == PduDeliveryStatus.inProgress; i++) {
      lab.engine.stepForward();
    }
    final r0Drop = lab.engine.historyLog.lastWhere(
      (e) => e.atDeviceId == 'r0' && e.dropped,
    );
    final dropSteps = [...r0Drop.inLayers, ...r0Drop.outLayers]
        .where((s) => s.layerNumber == 3 && s.action == OsiAction.drop)
        .toList();
    expect(dropSteps, isNotEmpty);
    expect(dropSteps.first.summary, contains('ACL 10'));
  });

  test('extended_named_acl_blocks_http_while_permitting_icmp_and_implicit_deny', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc0')
      ..add('cisco_2960', 'sw0')
      ..add('cisco_1941', 'r0')
      ..add('generic_server', 'srv0')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'srv0:FastEthernet0');

    lab.setHostIp(
      'pc0',
      '192.168.1.10/24',
      gateway: '192.168.1.1',
      dns: '10.0.2.5',
    );
    lab.setHostIp('srv0', '10.0.2.5/24', gateway: '10.0.2.1');
    lab.dev('srv0').config.services!
      ..httpEnabled = true
      ..dnsEnabled = true
      ..dnsRecords.add(
        DnsRecord(name: 'web.local', type: DnsRecordType.a, value: '10.0.2.5'),
      );

    final r0Cli = lab.cli('r0');
    r0Cli.run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 192.168.1.1 255.255.255.0',
      'no shut',
      'exit',
      'int g0/1',
      'ip add 10.0.2.1 255.255.255.0',
      'no shut',
      'exit',
      'ip access-list extended BLOCK_HTTP',
    ]);
    expect(r0Cli.prompt, 'Router(config-ext-nacl)#');
    r0Cli.run([
      'deny tcp any host 10.0.2.5 eq 80',
      'permit icmp any any',
      'exit',
      'int g0/0',
      'ip access-group BLOCK_HTTP in',
      'end',
    ]);

    lab.engine.fastForward(35000);

    // 1. HTTP GET (TCP/80) is denied by rule 10.
    final httpBlocked = lab.engine.startHttpGet('pc0', 'http://10.0.2.5/index.html');
    lab.engine.runUntil(() => httpBlocked.isDone);
    expect(httpBlocked.response?.statusCode, 0);

    // 2. ICMP ping is permitted by rule 20.
    final ping = lab.engine.startPing('pc0', Ipv4Address.parse('10.0.2.5'), count: 3);
    lab.engine.runUntil(() => ping.isDone);
    expect(ping.result.received, greaterThanOrEqualTo(2));

    // 3. DNS UDP/53 query is dropped by implicit deny any.
    final dns = lab.engine.startDnsLookup('pc0', 'web.local');
    lab.engine.runUntil(() => dns.isDone);
    expect(dns.resolvedIp, isNull);
    expect(
      lab.engine.historyLog.any(
        (e) =>
            e.atDeviceId == 'r0' &&
            e.dropped &&
            e.inLayers.any(
              (s) =>
                  s.layerNumber == 3 &&
                  s.action == OsiAction.drop &&
                  s.details.any((d) => d.contains('implicit deny')),
            ),
      ),
      isTrue,
    );

    final showAcl = r0Cli.run(['show access-lists BLOCK_HTTP']).single;
    expect(showAcl, contains('Extended IP access list BLOCK_HTTP'));
    expect(showAcl, contains('10 deny tcp any host 10.0.2.5 eq 80'));
    expect(showAcl, contains('20 permit icmp any any'));
    expect(showAcl, contains('match(es)'));

    // 4. Removing ACL from interface restores HTTP 200.
    r0Cli.run([
      'conf t',
      'int g0/0',
      'no ip access-group BLOCK_HTTP in',
      'end',
    ]);
    final httpOk = lab.engine.startHttpGet('pc0', 'http://10.0.2.5/index.html');
    lab.engine.runUntil(() => httpOk.isDone);
    expect(httpOk.response?.statusCode, 200);
  });

  test('acl_config_round_trips_through_apt_json_and_running_config', () {
    final lab = CiscoLab()..add('cisco_1941', 'r0');
    final cli = lab.cli('r0');
    cli.run([
      'en',
      'conf t',
      'access-list 10 deny host 192.168.1.10',
      'access-list 10 permit any',
      'ip access-list standard MGMT',
    ]);
    expect(cli.prompt, 'Router(config-std-nacl)#');
    cli.run([
      'permit 10.0.0.0 0.0.0.255',
      'exit',
      'ip access-list extended WEB_FILTER',
      'permit tcp 192.168.1.0 0.0.0.255 host 10.0.2.5 eq www',
      'deny ip any any',
      'exit',
      'int g0/0',
      'ip access-group WEB_FILTER in',
      'int g0/1',
      'ip access-group 10 out',
      'end',
    ]);

    final runCfg = cli.run(['show running-config']).single;
    expect(runCfg, contains('ip access-group WEB_FILTER in'));
    expect(runCfg, contains('ip access-group 10 out'));
    expect(runCfg, contains('access-list 10 deny host 192.168.1.10'));
    expect(runCfg, contains('access-list 10 permit any'));
    expect(runCfg, contains('ip access-list standard MGMT'));
    expect(runCfg, contains('permit 10.0.0.0 0.0.0.255'));
    expect(runCfg, contains('ip access-list extended WEB_FILTER'));
    expect(runCfg, contains('permit tcp 192.168.1.0 0.0.0.255 host 10.0.2.5 eq 80'));
    expect(runCfg, contains('deny ip any any'));

    final rawJson = AptJsonSerializer.encode(
      AptDocument(title: 'ACL Lab', topology: lab.topology),
    );
    final decoded = AptJsonSerializer.decode(
      rawJson,
      deviceFactory: (m) => lab.plugin.instantiate(
        m['modelId']! as String,
        id: m['id']! as String,
        displayName: (m['displayName'] as String?) ?? (m['id']! as String),
        x: ((m['x'] as num?) ?? 0).toDouble(),
        y: ((m['y'] as num?) ?? 0).toDouble(),
      ),
    );
    final decodedR0 = decoded.topology.devices['r0']!;
    expect(decodedR0.config.interfaces['GigabitEthernet0/0']?.aclIn, 'WEB_FILTER');
    expect(decodedR0.config.interfaces['GigabitEthernet0/1']?.aclOut, '10');
    expect(decodedR0.config.accessLists.keys, containsAll(['10', 'MGMT', 'WEB_FILTER']));
    expect(lab.plugin.renderRunningConfig(decodedR0), runCfg);

    // Legacy JSON without accessLists/aclIn/aclOut loads cleanly.
    final legacyCfg = DeviceConfig.fromJson({
      'hostname': 'LegacyR0',
      'interfaces': {
        'GigabitEthernet0/0': {'name': 'GigabitEthernet0/0', 'adminUp': true},
      },
    });
    expect(legacyCfg.accessLists, isEmpty);
    expect(legacyCfg.interfaces['GigabitEthernet0/0']?.aclIn, isNull);
    expect(legacyCfg.interfaces['GigabitEthernet0/0']?.aclOut, isNull);

    // Pasting show running-config back onto a fresh router reconstructs identical ACLs.
    final pasteLab = CiscoLab()..add('cisco_1941', 'r1');
    final pasteCli = pasteLab.cli('r1');
    pasteCli.run(['en', 'conf t']);
    pasteCli.session.pasteLines(runCfg);
    expect(pasteLab.plugin.renderRunningConfig(pasteLab.dev('r1')), runCfg);
  });

  test('numbered_extended_acl_port_aliases_router_originated_bypass_and_removal', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc0')
      ..add('cisco_1941', 'r0')
      ..add('generic_server', 'srv0')
      ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'srv0:FastEthernet0');

    lab.setHostIp('pc0', '192.168.1.10/24', gateway: '192.168.1.1', dns: '10.0.2.5');
    lab.setHostIp('srv0', '10.0.2.5/24', gateway: '10.0.2.1');
    lab.dev('srv0').config.services!
      ..dnsEnabled = true
      ..httpEnabled = true
      ..dnsRecords.add(
        DnsRecord(name: 'app.local', type: DnsRecordType.a, value: '10.0.2.5'),
      );

    lab.cli('r0').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 192.168.1.1 255.255.255.0',
      'no shut',
      'exit',
      'int g0/1',
      'ip add 10.0.2.1 255.255.255.0',
      'no shut',
      'exit',
      'access-list 100 deny udp any any eq domain',
      'access-list 100 deny tcp any any eq telnet',
      'access-list 100 deny tcp any any eq ssh',
      'access-list 100 permit ip any any',
      'int g0/0',
      'ip access-group 100 in',
      'int g0/1',
      'ip access-group UNDEFINED_ACL out',
      'end',
    ]);

    // DNS (UDP/53 eq domain) blocked by ACL 100, while HTTP (TCP/80) is permitted.
    final dnsBlocked = lab.engine.startDnsLookup('pc0', 'app.local');
    lab.engine.runUntil(() => dnsBlocked.isDone);
    expect(dnsBlocked.resolvedIp, isNull);

    final httpAllowed = lab.engine.startHttpGet('pc0', 'http://10.0.2.5/index.html');
    lab.engine.runUntil(() => httpAllowed.isDone);
    expect(httpAllowed.response?.statusCode, 200);

    // Simulation mode verifies OSI Layer 3 PERMITTED detail note on permitted traffic.
    lab.engine.mode = SimMode.simulation;
    final pdu = lab.engine.sendSimplePdu('pc0', 'srv0');
    for (var i = 0; i < 20 && pdu.status == PduDeliveryStatus.inProgress; i++) {
      lab.engine.stepForward();
    }
    expect(pdu.status, PduDeliveryStatus.successful);
    final r0PermitEvt = lab.engine.historyLog.firstWhere(
      (e) =>
          e.atDeviceId == 'r0' &&
          !e.dropped &&
          e.inLayers.any(
            (s) =>
                s.layerNumber == 3 &&
                s.details.any((d) => d.contains('Inbound ACL 100 PERMITTED')),
          ),
    );
    expect(r0PermitEvt, isNotNull);

    // Router-originated ping bypasses outbound ACL even if aclOut denies all transit.
    lab.engine.mode = SimMode.realtime;
    lab.cli('r0').run([
      'conf t',
      'access-list 20 deny any',
      'int g0/1',
      'ip access-group 20 out',
      'end',
    ]);
    final transitBlocked = lab.engine.startPing('pc0', Ipv4Address.parse('10.0.2.5'), count: 2);
    lab.engine.runUntil(() => transitBlocked.isDone);
    expect(transitBlocked.result.received, 0);

    final routerSelfPing = lab.engine.startPing('r0', Ipv4Address.parse('10.0.2.5'), count: 3);
    lab.engine.runUntil(() => routerSelfPing.isDone);
    expect(routerSelfPing.result.received, greaterThanOrEqualTo(2));

    // `no access-list 100` removes ACL 100 and restores DNS resolution.
    lab.cli('r0').run([
      'conf t',
      'no access-list 100',
      'no access-list 20',
      'end',
    ]);
    expect(lab.dev('r0').config.accessLists, isEmpty);
    final dnsOk = lab.engine.startDnsLookup('pc0', 'app.local');
    lab.engine.runUntil(() => dnsOk.isDone);
    expect(dnsOk.resolvedIp, Ipv4Address.parse('10.0.2.5'));
  });
}
