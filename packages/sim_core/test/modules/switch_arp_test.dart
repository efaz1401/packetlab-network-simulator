import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import '../support/lab_builder.dart';

void main() {
  test('switch learns MAC, floods unknown unicast, unicasts reply, and ages out after 300s', () {
    final lab = (LabBuilder()
      ..switch_('sw0')
      ..pc('pc0', ip: '192.168.1.10/24')
      ..pc('pc1', ip: '192.168.1.11/24')
      ..pc('pc2', ip: '192.168.1.12/24')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/2')
      ..link('pc2:FastEthernet0', 'sw0:FastEthernet0/3'))
      .build();
    lab.engine.fastForward(35000);
    final m0 = lab.dev('pc0').macFor('FastEthernet0');
    final m1 = lab.dev('pc1').macFor('FastEthernet0');

    lab.engine.transmit(lab.dev('pc0'), 'FastEthernet0', EthernetFrame(srcMac: m0, dstMac: m1, etherType: 0x0800, payload: const RawPayload('1')));
    lab.engine.tick(10);
    expect(lab.dev('sw0').runtime.cam[(1, m0)]?.portName, 'FastEthernet0/1');
    expect(lab.dev('pc1').runtime.portState('FastEthernet0').rxPackets, 1);
    expect(lab.dev('pc2').runtime.portState('FastEthernet0').rxPackets, 1); // flooded

    // Reply from pc1 -> pc0 is unicast (pc2 stays at 1)
    lab.engine.transmit(lab.dev('pc1'), 'FastEthernet0', EthernetFrame(srcMac: m1, dstMac: m0, etherType: 0x0800, payload: const RawPayload('2')));
    lab.engine.tick(10);
    expect(lab.dev('pc0').runtime.portState('FastEthernet0').rxPackets, 1);
    expect(lab.dev('pc2').runtime.portState('FastEthernet0').rxPackets, 1);

    // Ages out after 300_000 ms
    lab.engine.fastForward(301000);
    expect(lab.dev('sw0').runtime.cam, isEmpty);
  });

  test('arp resolves MAC via broadcast request and unicast reply, expiring pending queue after 2s', () {
    final lab = (LabBuilder()
      ..switch_('sw0')
      ..pc('pc0', ip: '192.168.1.10/24')
      ..pc('pc1', ip: '192.168.1.11/24')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/2'))
      .build();
    lab.engine.fastForward(35000);

    lab.engine.stackFor('pc0').arp!.resolveAndSend(
          lab.dev('pc0'),
          'FastEthernet0',
          Ipv4Address.parse('192.168.1.11'),
          const RawPayload('ip-pkt'),
          lab.engine,
        );
    lab.engine.tick(50);
    expect(
      lab.dev('pc0').runtime.arp[Ipv4Address.parse('192.168.1.11')]?.mac,
      lab.dev('pc1').macFor('FastEthernet0'),
    );

    // Unreachable IP pending entry expires after 2s retry timer
    lab.engine.stackFor('pc0').arp!.resolveAndSend(
          lab.dev('pc0'),
          'FastEthernet0',
          Ipv4Address.parse('192.168.1.99'),
          const RawPayload('ip-pkt-2'),
          lab.engine,
        );
    lab.engine.tick(2500);
    expect(lab.dev('pc0').runtime.pendingArp, isEmpty);
  });
}
