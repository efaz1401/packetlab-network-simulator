import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  test('converged_stp_stops_broadcast_storm', () {
    final lab = (LabBuilder()
          ..switch_('sw0', stpPriority: 4096)
          ..switch_('sw1', stpPriority: 32768)
          ..pc('pc0', ip: '10.0.0.1/24')
          ..link('sw0:FastEthernet0/1', 'sw1:FastEthernet0/1')
          ..link('sw0:FastEthernet0/2', 'sw1:FastEthernet0/2')
          ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/3'))
        .build();
    // Before 30s convergence, switch port is amber (blocking/listening)
    lab.engine.tick(100);
    expect(
      lab.topology.linkLight(const PortRef('sw1', 'FastEthernet0/1')),
      LinkLight.blocking,
    );

    // After 35s convergence, sw0 is root (both forwarding); sw1 Fa0/1 is root port (up), Fa0/2 is blocking (amber)
    lab.engine.fastForward(35000);
    expect(lab.dev('sw0').runtime.stp.isRootBridge, isTrue);
    expect(lab.dev('sw1').runtime.stp.isRootBridge, isFalse);
    expect(
      lab.topology.linkLight(const PortRef('sw1', 'FastEthernet0/1')),
      LinkLight.up,
    );
    expect(
      lab.topology.linkLight(const PortRef('sw1', 'FastEthernet0/2')),
      LinkLight.blocking,
    );

    // Broadcast frame must NOT trip overload guard
    final bcast = EthernetFrame(
      srcMac: lab.dev('pc0').macFor('FastEthernet0'),
      dstMac: MacAddress.broadcast,
      etherType: 0x0806,
      payload: const RawPayload('b'),
    );
    lab.engine.transmit(lab.dev('pc0'), 'FastEthernet0', bcast);
    expect(() => lab.engine.tick(100), returnsNormally);
  });

  test('portFast transitions immediately to forwarding and CDP discovers neighbor', () {
    final lab = (LabBuilder()
          ..switch_('sw0')
          ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.0.1/24'})
          ..link('sw0:FastEthernet0/1', 'r0:GigabitEthernet0/0'))
        .build();
    lab.dev('sw0').config.interfaces['FastEthernet0/1']!.portFast = true;
    lab.engine.tick(500);
    expect(
      lab.topology.linkLight(const PortRef('sw0', 'FastEthernet0/1')),
      LinkLight.up,
    );
    lab.engine.fastForward(61000);
    expect(
      lab.dev('sw0').runtime.cdpNeighbors.map((n) => n.deviceId),
      contains('r0'),
    );
  });
}
