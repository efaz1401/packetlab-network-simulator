import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('cold_arp_router_drops_first_echo_host_buffers', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '192.168.1.10/24', gateway: '192.168.1.1')
      ..switch_('sw0')
      ..router('r0', ifaces: {'GigabitEthernet0/0': '192.168.1.1/24', 'GigabitEthernet0/1': '192.168.2.1/24'})
      ..pc('pc1', ip: '192.168.2.10/24', gateway: '192.168.2.1')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'pc1:FastEthernet0'))
      .build();
    lab.engine.fastForward(35000);

    // Cold ARP on r0->pc1 drops echo #1; echoes #2..#4 succeed
    final job1 = lab.engine.startPing('pc0', Ipv4Address.parse('192.168.2.10'), count: 4);
    lab.engine.runUntil(() => job1.isDone);
    expect(job1.result.received, 3);
    expect(job1.result.lost, 1);

    // Warm ARP succeeds 4/4
    final job2 = lab.engine.startPing('pc0', Ipv4Address.parse('192.168.2.10'), count: 4);
    lab.engine.runUntil(() => job2.isDone);
    expect(job2.result.received, 4);

    // Router cold ping produces authentic .!!!!
    final rLab = (LabBuilder()
      ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.0.1/24'})
      ..pc('pc2', ip: '10.0.0.2/24', gateway: '10.0.0.1')
      ..link('r0:GigabitEthernet0/0', 'pc2:FastEthernet0'))
      .build();
    final rJob = rLab.engine.startPing('r0', Ipv4Address.parse('10.0.0.2'), count: 5);
    rLab.engine.runUntil(() => rJob.isDone);
    expect(rJob.result.pattern, '.!!!!');
  });

  test('serial_wan_link_routes_ipv4_without_arp', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '10.0.1.10/24', gateway: '10.0.1.1')
      ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.1.1/24', 'Serial0/0/0': '10.0.12.1/30'}, clockRates: {'Serial0/0/0': 64000})
      ..router('r1', ifaces: {'Serial0/0/0': '10.0.12.2/30', 'GigabitEthernet0/0': '10.0.2.1/24'})
      ..pc('pc1', ip: '10.0.2.10/24', gateway: '10.0.2.1')
      ..route('r0', '10.0.2.0/24', via: '10.0.12.2')
      ..route('r1', '10.0.1.0/24', via: '10.0.12.1')
      ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0')
      ..link('r0:Serial0/0/0', 'r1:Serial0/0/0', cable: CableType.serialDce)
      ..link('r1:GigabitEthernet0/0', 'pc1:FastEthernet0'))
      .build();

    final pJob = lab.engine.startPing('pc0', Ipv4Address.parse('10.0.2.10'), count: 4);
    lab.engine.runUntil(() => pJob.isDone);
    expect(pJob.result.received, greaterThanOrEqualTo(3));
    expect(lab.dev('r0').runtime.arp.containsKey(Ipv4Address.parse('10.0.12.2')), isFalse);

    final tJob = lab.engine.startTraceroute('pc0', Ipv4Address.parse('10.0.2.10'));
    lab.engine.runUntil(() => tJob.isDone);
    expect(tJob.result.reachedDestination, isTrue);
    expect(
      tJob.result.hops.map((h) => h.responderIp.toString()).toList(),
      ['10.0.1.1', '10.0.12.2', '10.0.2.10'],
    );
  });

  test('routing loop terminates cleanly with ICMP TTL Exceeded', () {
    final lab = (LabBuilder()
      ..pc('pc0', ip: '10.0.1.10/24', gateway: '10.0.1.1')
      ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.1.1/24', 'GigabitEthernet0/1': '10.0.12.1/30'})
      ..router('r1', ifaces: {'GigabitEthernet0/0': '10.0.12.2/30'})
      ..route('r0', '10.99.0.0/24', via: '10.0.12.2')
      ..route('r1', '10.99.0.0/24', via: '10.0.12.1')
      ..route('r1', '10.0.1.0/24', via: '10.0.12.1')
      ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'r1:GigabitEthernet0/0'))
      .build();

    final pJob = lab.engine.startPing('pc0', Ipv4Address.parse('10.99.0.5'), count: 2);
    lab.engine.runUntil(() => pJob.isDone);
    expect(pJob.result.received, 0);
    expect(pJob.result.ttlExceededCount, greaterThan(0));
  });

  test('rejects_overlapping_subnets_on_router_interfaces', () {
    final lab = (LabBuilder()..router('r0', ifaces: {'GigabitEthernet0/0': '192.168.1.1/24'})).build();
    final conflict = RoutingTable.validateNoOverlap(
      lab.dev('r0'),
      'GigabitEthernet0/1',
      Ipv4Address.parse('192.168.1.2'),
      SubnetMask.fromPrefixLength(24),
    );
    expect(conflict, 'GigabitEthernet0/0');
  });
}
