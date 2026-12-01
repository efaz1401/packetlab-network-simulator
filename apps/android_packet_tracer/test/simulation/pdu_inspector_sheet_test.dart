import 'package:android_packet_tracer/simulation/pdu_inspector_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  final sampleFrame = EthernetFrame(
    srcMac: MacAddress.forPort('pc0', 'FastEthernet0'),
    dstMac: MacAddress.broadcast,
    etherType: 0x0806,
    payload: ArpPacket(
      isRequest: true,
      senderMac: MacAddress.forPort('pc0', 'FastEthernet0'),
      senderIp: Ipv4Address.parse('192.168.1.10'),
      targetMac: MacAddress.zero,
      targetIp: Ipv4Address.parse('192.168.1.1'),
    ),
  );

  testWidgets(
    'hides Inbound tab for originating device and unlocks Challenge Me on right action',
    (tester) async {
      final evt = FrameEvent(
        id: 'e1',
        timestampMs: 0,
        protocol: ProtocolType.arp,
        lastDeviceId: null,
        atDeviceId: 'pc0',
        ingressPortName: null,
        egressPortNames: const ['FastEthernet0'],
        inboundFrame: null,
        outboundFrame: sampleFrame,
        inLayers: const [],
        outLayers: const [
          OsiLayerStep(
            layerNumber: 2,
            summary: 'Ethernet II Header',
            details: ['ARP Request broadcast'],
            action: OsiAction.encapsulate,
          ),
          OsiLayerStep(
            layerNumber: 1,
            summary: 'Port FastEthernet0',
            details: ['Transmits frame'],
            action: OsiAction.transmit,
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: PduInspectorSheet(event: evt))),
      );
      expect(find.text('OSI Model'), findsOneWidget);
      expect(find.text('Outbound PDU'), findsOneWidget);
      expect(find.text('Inbound PDU'), findsNothing);

      await tester.tap(find.text('Challenge Me'));
      await tester.pumpAndSettle();
      expect(find.text('ARP Request broadcast'), findsNothing);
      await tester.tap(find.text('Encapsulate'));
      await tester.pumpAndSettle();
      expect(find.text('ARP Request broadcast'), findsOneWidget);
    },
  );
}
