import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  test(
    'simulation stepForward records ARP and ICMP OSI In/Out layers and updates SimplePduStatus',
    () {
      final lab = (LabBuilder()
            ..pc('pc0', ip: '192.168.1.10/24')
            ..switch_('sw0')
            ..pc('pc1', ip: '192.168.1.11/24')
            ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
            ..link('sw0:FastEthernet0/2', 'pc1:FastEthernet0'))
          .build();
      lab.engine.fastForward(35000);
      lab.engine.mode = SimMode.simulation;
      final pdu = lab.engine.sendSimplePdu('pc0', 'pc1');
      expect(pdu.status, PduDeliveryStatus.inProgress);

      for (var i = 0; i < 20 && pdu.status == PduDeliveryStatus.inProgress; i++) {
        lab.engine.stepForward();
      }
      expect(pdu.status, PduDeliveryStatus.successful);
      final swEvent = lab.engine.historyLog.firstWhere((e) => e.atDeviceId == 'sw0');
      expect(swEvent.inLayers.map((l) => l.layerNumber), containsAllInOrder([1, 2]));
      expect(swEvent.outLayers.map((l) => l.layerNumber), containsAllInOrder([2, 1]));
      expect(swEvent.inboundFrame, isNotNull);
      expect(swEvent.outboundFrame, isNotNull);
    },
  );

  test('hidden_filter_protocol_still_executes_in_network', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '192.168.1.10/24')
          ..pc('pc1', ip: '192.168.1.11/24')
          ..link('pc0:FastEthernet0', 'pc1:FastEthernet0'))
        .build();
    lab.engine
      ..mode = SimMode.simulation
      ..visibleFilters.remove(ProtocolType.arp);
    final pdu = lab.engine.sendSimplePdu('pc0', 'pc1');
    final returned = <FrameEvent>[];
    for (var i = 0; i < 10 && pdu.status == PduDeliveryStatus.inProgress; i++) {
      returned.addAll(lab.engine.stepForward());
    }
    expect(pdu.status, PduDeliveryStatus.successful);
    expect(returned.any((e) => e.protocol == ProtocolType.arp), isFalse);
    expect(
      lab.dev('pc0').runtime.arp.containsKey(Ipv4Address.parse('192.168.1.11')),
      isTrue,
    );
  });

  test('history_log_caps_at_1000_events_and_sets_buffer_full', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '10.0.0.1/24')
          ..pc('pc1', ip: '10.0.0.2/24')
          ..link('pc0:FastEthernet0', 'pc1:FastEthernet0'))
        .build();
    for (var i = 0; i < 1200; i++) {
      lab.engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc1');
    }
    expect(lab.engine.historyLog.length, 1000);
    expect(lab.engine.bufferFull, isTrue);
  });
}
