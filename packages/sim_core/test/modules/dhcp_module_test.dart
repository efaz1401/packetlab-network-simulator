import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  test('dhcp_relay_assigns_ip_from_remote_subnet_pool_via_giaddr', () {
    final lab = (LabBuilder()
          ..pc('pc0', dhcp: true)
          ..router('r0', ifaces: {
            'GigabitEthernet0/0': '192.168.10.1/24',
            'GigabitEthernet0/1': '192.168.20.1/24',
          })
          ..server('srv0', ip: '192.168.20.5/24', gateway: '192.168.20.1')
          ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0')
          ..link('r0:GigabitEthernet0/1', 'srv0:FastEthernet0'))
        .build();
    lab.dev('r0').config.interfaces['GigabitEthernet0/0']!.helperAddress =
        Ipv4Address.parse('192.168.20.5');
    lab.dev('srv0').config.services!.dhcpEnabled = true;
    lab.dev('srv0').config.dhcpExcluded.add((
      Ipv4Address.parse('192.168.10.1'),
      Ipv4Address.parse('192.168.10.10'),
    ));
    lab.dev('srv0').config.dhcpPools.add(
      DhcpPoolConfig(
        name: 'LAN10',
        network: Ipv4Address.parse('192.168.10.0'),
        mask: SubnetMask.fromPrefixLength(24),
        defaultRouter: Ipv4Address.parse('192.168.10.1'),
        dnsServer: Ipv4Address.parse('192.168.20.5'),
      ),
    );

    final job = lab.engine.startDhcpRenew('pc0', 'FastEthernet0');
    lab.engine.runUntil(() => job.isDone, maxMs: 10000);
    expect(
      lab.dev('pc0').config.interfaces['FastEthernet0']!.ip.toString(),
      '192.168.10.11',
    );
    expect(lab.dev('pc0').config.host!.gateway.toString(), '192.168.10.1');
    expect(lab.dev('pc0').config.host!.dns.toString(), '192.168.20.5');
  });

  test('dhcp_timeout_assigns_apipa_169_254', () {
    final lab = (LabBuilder()
          ..pc('pc0', dhcp: true)
          ..switch_('sw0')
          ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1'))
        .build();
    lab.engine.fastForward(35000);
    final job = lab.engine.startDhcpRenew('pc0', 'FastEthernet0');
    lab.engine.runUntil(() => job.isDone, maxMs: 10000);
    expect(
      lab.dev('pc0').config.interfaces['FastEthernet0']!.ip!.isApipa,
      isTrue,
    );
  });
}
