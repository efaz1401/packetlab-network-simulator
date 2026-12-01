import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  test(
    'router-on-a-stick routes between VLAN 10 and VLAN 20 over 802.1Q sub-interfaces',
    () {
      final lab = (LabBuilder()
            ..pc('pc1', ip: '10.0.10.10/24', gateway: '10.0.10.1')
            ..pc('pc2', ip: '10.0.20.10/24', gateway: '10.0.20.1')
            ..switch_('sw0', vlans: {1: 'default', 10: 'V10', 20: 'V20'})
            ..router('r0', ifaces: {'GigabitEthernet0/0': null})
            ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/1')
            ..link('pc2:FastEthernet0', 'sw0:FastEthernet0/2')
            ..link('sw0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0'))
          .build();
      lab.dev('sw0').config.interfaces['FastEthernet0/1']!
        ..mode = SwitchportMode.access
        ..accessVlan = 10;
      lab.dev('sw0').config.interfaces['FastEthernet0/2']!
        ..mode = SwitchportMode.access
        ..accessVlan = 20;
      lab.dev('sw0').config.interfaces['GigabitEthernet0/1']!.mode =
          SwitchportMode.trunk;
      lab.dev('r0').config.interfaces['GigabitEthernet0/0']!.adminUp = true;
      lab.dev('r0').config.interfaces['GigabitEthernet0/0.10'] = InterfaceConfig(
        name: 'GigabitEthernet0/0.10',
        adminUp: true,
        dot1qVlan: 10,
        ip: Ipv4Address.parse('10.0.10.1'),
        mask: SubnetMask.fromPrefixLength(24),
      );
      lab.dev('r0').config.interfaces['GigabitEthernet0/0.20'] = InterfaceConfig(
        name: 'GigabitEthernet0/0.20',
        adminUp: true,
        dot1qVlan: 20,
        ip: Ipv4Address.parse('10.0.20.1'),
        mask: SubnetMask.fromPrefixLength(24),
      );
      lab.topology.recomputeLinkStates();
      lab.engine.fastForward(35000);

      final ping = lab.engine.startPing(
        'pc1',
        Ipv4Address.parse('10.0.20.10'),
        count: 4,
      );
      lab.engine.runUntil(() => ping.isDone);
      expect(ping.result.received, greaterThanOrEqualTo(3));
    },
  );

  test('l3_switch_svi_requires_active_vlan_port_to_come_up', () {
    final lab = (LabBuilder()
          ..switch_('mls0', l3: true, vlans: {1: 'default', 10: 'V10', 20: 'V20'})
          ..pc('pc1', ip: '10.0.10.10/24', gateway: '10.0.10.1')
          ..pc('pc2', ip: '10.0.20.10/24', gateway: '10.0.20.1')
          ..link('pc1:FastEthernet0', 'mls0:FastEthernet0/1'))
        .build();
    final mls = lab.dev('mls0');
    mls.config.ipRouting = true;
    mls.config.interfaces['FastEthernet0/1']!
      ..mode = SwitchportMode.access
      ..accessVlan = 10;
    mls.config.interfaces['Vlan10'] = InterfaceConfig(
      name: 'Vlan10',
      adminUp: true,
      ip: Ipv4Address.parse('10.0.10.1'),
      mask: SubnetMask.fromPrefixLength(24),
    );
    mls.config.interfaces['Vlan20'] = InterfaceConfig(
      name: 'Vlan20',
      adminUp: true,
      ip: Ipv4Address.parse('10.0.20.1'),
      mask: SubnetMask.fromPrefixLength(24),
    );
    lab.topology.recomputeLinkStates();
    lab.engine.fastForward(35000);
    expect(mls.runtime.ports['Vlan10']!.lineProtocolUp, isTrue);
    expect(mls.runtime.ports['Vlan20']!.lineProtocolUp, isFalse);

    lab.topology.connect(
      const PortRef('pc2', 'FastEthernet0'),
      const PortRef('mls0', 'FastEthernet0/2'),
      CableType.copperStraight,
    );
    mls.config.interfaces['FastEthernet0/2']!
      ..mode = SwitchportMode.access
      ..accessVlan = 20;
    lab.topology.recomputeLinkStates();
    lab.engine.fastForward(35000);
    expect(mls.runtime.ports['Vlan20']!.lineProtocolUp, isTrue);

    final ping = lab.engine.startPing(
      'pc1',
      Ipv4Address.parse('10.0.20.10'),
      count: 4,
    );
    lab.engine.runUntil(() => ping.isDone);
    expect(ping.result.received, greaterThanOrEqualTo(3));
  });

  test('l3 switch no-switchport routed port forwards IPv4 directly to router without VLAN tag', () {
    final lab = (LabBuilder()
          ..switch_('mls0', l3: true)
          ..router('r0', ifaces: {'GigabitEthernet0/0': '10.99.0.2/30', 'GigabitEthernet0/1': '192.168.50.1/24'})
          ..pc('pc0', ip: '192.168.50.10/24', gateway: '192.168.50.1')
          ..link('mls0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0')
          ..link('r0:GigabitEthernet0/1', 'pc0:FastEthernet0'))
        .build();
    final mls = lab.dev('mls0');
    mls.config
      ..ipRouting = true
      ..staticRoutes.add(
        StaticRoute(
          network: Ipv4Address.parse('192.168.50.0'),
          mask: SubnetMask.fromPrefixLength(24),
          nextHop: Ipv4Address.parse('10.99.0.2'),
        ),
      );
    mls.config.interfaces['GigabitEthernet0/1']!
      ..isRoutedPort = true
      ..ip = Ipv4Address.parse('10.99.0.1')
      ..mask = SubnetMask.fromPrefixLength(30)
      ..adminUp = true;
    lab.topology.recomputeLinkStates();

    final ping = lab.engine.startPing(
      'mls0',
      Ipv4Address.parse('192.168.50.10'),
      count: 4,
    );
    lab.engine.runUntil(() => ping.isDone);
    expect(ping.result.received, greaterThanOrEqualTo(2));
  });
}
