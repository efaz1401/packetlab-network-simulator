import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  test('switch_isolates_vlans_and_tags_8021q_trunks', () {
    final lab = (LabBuilder()
          ..pc('pc1', ip: '10.0.10.1/24')
          ..pc('pc2', ip: '10.0.10.2/24')
          ..pc('pc3', ip: '10.0.20.1/24')
          ..switch_('sw0', vlans: {1: 'default', 10: 'SALES', 20: 'ENG'})
          ..switch_('sw1', vlans: {1: 'default', 10: 'SALES', 20: 'ENG'})
          ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/1')
          ..link('pc3:FastEthernet0', 'sw0:FastEthernet0/2')
          ..link('sw0:GigabitEthernet0/1', 'sw1:GigabitEthernet0/1')
          ..link('sw1:FastEthernet0/1', 'pc2:FastEthernet0'))
        .build();
    lab.dev('sw0').config.interfaces['FastEthernet0/1']!
      ..mode = SwitchportMode.access
      ..accessVlan = 10;
    lab.dev('sw0').config.interfaces['FastEthernet0/2']!
      ..mode = SwitchportMode.access
      ..accessVlan = 20;
    lab.dev('sw1').config.interfaces['FastEthernet0/1']!
      ..mode = SwitchportMode.access
      ..accessVlan = 10;
    lab.dev('sw0').config.interfaces['GigabitEthernet0/1']!.mode =
        SwitchportMode.trunk;
    lab.dev('sw1').config.interfaces['GigabitEthernet0/1']!.mode =
        SwitchportMode.trunk;
    lab.engine.fastForward(35000);

    final pingJob = lab.engine.startPing(
      'pc1',
      Ipv4Address.parse('10.0.10.2'),
      count: 3,
    );
    lab.engine.runUntil(() => pingJob.isDone);
    expect(pingJob.result.received, greaterThanOrEqualTo(2));
    expect(lab.dev('pc3').runtime.ports['FastEthernet0']!.rxPackets, 0);

    final trunkFrame = lab.engine.historyLog
        .where(
          (e) => e.atDeviceId == 'sw1' && e.inboundFrame is EthernetFrame,
        )
        .map((e) => e.inboundFrame! as EthernetFrame)
        .firstWhere((f) => f.dot1qVlanId == 10);
    expect(trunkFrame.dot1qVlanId, 10);

    // Deleting VLAN 10 isolates its access ports cleanly until reassigned
    lab.dev('sw0').config.vlans.remove(10);
    final blockedPing = lab.engine.startPing(
      'pc1',
      Ipv4Address.parse('10.0.10.2'),
      count: 2,
    );
    lab.engine.runUntil(() => blockedPing.isDone);
    expect(blockedPing.result.received, 0);
  });

  test('dtp_negotiates_trunk_only_when_desirable_and_not_nonegotiate', () {
    final lab = (LabBuilder()
          ..switch_('sw0')
          ..switch_('sw1')
          ..link('sw0:GigabitEthernet0/1', 'sw1:GigabitEthernet0/1'))
        .build();
    lab.engine.fastForward(1000);
    // Default dynamicAuto <-> dynamicAuto stays access
    expect(
      lab.dev('sw0').runtime.ports['GigabitEthernet0/1']!.switchMode,
      OperationalSwitchMode.access,
    );

    // dynamicDesirable <-> dynamicAuto negotiates trunk
    lab.dev('sw0').config.interfaces['GigabitEthernet0/1']!.mode =
        SwitchportMode.dynamicDesirable;
    lab.engine.fastForward(31000);
    expect(
      lab.dev('sw0').runtime.ports['GigabitEthernet0/1']!.switchMode,
      OperationalSwitchMode.trunk,
    );
    expect(
      lab.dev('sw1').runtime.ports['GigabitEthernet0/1']!.switchMode,
      OperationalSwitchMode.trunk,
    );

    // trunk + nonegotiate on sw2 <-> dynamicAuto on sw3 keeps sw3 in access
    final lab2 = (LabBuilder()
          ..switch_('sw2')
          ..switch_('sw3')
          ..link('sw2:GigabitEthernet0/1', 'sw3:GigabitEthernet0/1'))
        .build();
    lab2.dev('sw2').config.interfaces['GigabitEthernet0/1']!
      ..mode = SwitchportMode.trunk
      ..nonegotiate = true;
    lab2.engine.fastForward(31000);
    expect(
      lab2.dev('sw2').runtime.ports['GigabitEthernet0/1']!.switchMode,
      OperationalSwitchMode.trunk,
    );
    expect(
      lab2.dev('sw3').runtime.ports['GigabitEthernet0/1']!.switchMode,
      OperationalSwitchMode.access,
    );
  });
}
