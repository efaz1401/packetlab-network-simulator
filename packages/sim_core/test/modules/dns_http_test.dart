import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  test('ping_by_hostname_resolves_dns_then_pings', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '192.168.1.10/24', dns: '192.168.1.5')
          ..server('srv0', ip: '192.168.1.5/24')
          ..switch_('sw0')
          ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
          ..link('sw0:FastEthernet0/2', 'srv0:FastEthernet0'))
        .build();
    lab.dev('srv0').config.services!
      ..dnsEnabled = true
      ..httpEnabled = true
      ..dnsRecords.addAll([
        DnsRecord(
          name: 'web.lab.local',
          type: DnsRecordType.a,
          value: '192.168.1.5',
        ),
        DnsRecord(
          name: 'www.lab.local',
          type: DnsRecordType.cname,
          value: 'web.lab.local',
        ),
      ])
      ..httpPages['/index.html'] = '<h1>Welcome Lab</h1>';
    lab.engine.fastForward(35000);

    final ping = lab.engine.startPingTarget('pc0', 'www.lab.local', count: 3);
    lab.engine.runUntil(() => ping.isDone, maxMs: 15000);
    expect(ping.result.resolvedIp.toString(), '192.168.1.5');
    expect(ping.result.received, greaterThanOrEqualTo(2));

    final http = lab.engine.startHttpGet('pc0', 'http://www.lab.local/index.html');
    lab.engine.runUntil(() => http.isDone, maxMs: 10000);
    expect(http.response?.statusCode, 200);
    expect(http.response?.body, contains('Welcome Lab'));
  });

  test('dns_cname_loop_returns_null_without_stack_overflow', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '192.168.1.10/24', dns: '192.168.1.5')
          ..server('srv0', ip: '192.168.1.5/24')
          ..link('pc0:FastEthernet0', 'srv0:FastEthernet0'))
        .build();
    lab.dev('srv0').config.services!
      ..dnsEnabled = true
      ..dnsRecords.addAll([
        DnsRecord(name: 'a.local', type: DnsRecordType.cname, value: 'b.local'),
        DnsRecord(name: 'b.local', type: DnsRecordType.cname, value: 'a.local'),
      ]);
    final job = lab.engine.startDnsLookup('pc0', 'a.local');
    lab.engine.runUntil(() => job.isDone, maxMs: 5000);
    expect(job.resolvedIp, isNull);
    expect(job.nxDomain, isTrue);
  });
}
