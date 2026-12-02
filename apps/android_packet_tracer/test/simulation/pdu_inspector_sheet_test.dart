import 'package:android_packet_tracer/simulation/pdu_inspector_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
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

  testWidgets(
    'displays both IPv4 header fields and inner ICMP fields without overwriting',
    (tester) async {
      final icmpFrame = EthernetFrame(
        srcMac: MacAddress.forPort('pc0', 'FastEthernet0'),
        dstMac: MacAddress.forPort('pc1', 'FastEthernet0'),
        etherType: 0x0800,
        payload: Ipv4Packet(
          srcIp: Ipv4Address.parse('192.168.1.10'),
          dstIp: Ipv4Address.parse('192.168.1.11'),
          ttl: 128,
          protocol: 1,
          payload: const IcmpPacket(
            type: IcmpPacket.typeEchoRequest,
            identifier: 7,
            sequence: 1,
          ),
        ),
      );
      final evt = FrameEvent(
        id: 'e2',
        timestampMs: 5,
        protocol: ProtocolType.icmp,
        lastDeviceId: 'pc0',
        atDeviceId: 'pc1',
        ingressPortName: 'FastEthernet0',
        egressPortNames: const [],
        inboundFrame: icmpFrame,
        outboundFrame: null,
        inLayers: const [],
        outLayers: const [],
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: PduInspectorSheet(event: evt))),
      );
      await tester.tap(find.text('Inbound PDU'));
      await tester.pumpAndSettle();

      expect(find.text('IPv4'), findsOneWidget);
      expect(find.text('ICMP'), findsOneWidget);
      expect(find.text('192.168.1.10'), findsOneWidget);
      expect(find.text('192.168.1.11'), findsOneWidget);
      expect(find.text('128'), findsOneWidget);
    },
  );

  testWidgets(
    'displays friendly hostname from topology in header and Challenge Me quiz',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final sw0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(100, 100),
      );
      ctrl.terminalFor(sw0.id).pasteLines('en\nconf t\nhostname SW0-Root\nend');

      final evt = FrameEvent(
        id: 'e3',
        timestampMs: 10,
        protocol: ProtocolType.arp,
        lastDeviceId: 'pc0',
        atDeviceId: sw0.id,
        ingressPortName: 'FastEthernet0/1',
        outLayers: const [
          OsiLayerStep(
            layerNumber: 2,
            summary: 'Ethernet II Header',
            details: ['Forwards ARP broadcast'],
            action: OsiAction.transfer,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PduInspectorSheet(event: evt, topology: ctrl.topology),
          ),
        ),
      );

      expect(find.text('PDU Info — SW0-Root (ARP)'), findsOneWidget);
      await tester.tap(find.text('Challenge Me'));
      await tester.pumpAndSettle();
      expect(
        find.text('Quiz: What action does SW0-Root take at Layer 2?'),
        findsOneWidget,
      );
      ctrl.dispose();
    },
  );

  testWidgets(
    'renders side-by-side 2-pane OSI layout in landscape with active details immediately visible',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;

      final evt = FrameEvent(
        id: 'e_land',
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
        MaterialApp(
          home: Scaffold(
            body: FractionallySizedBox(
              heightFactor: 0.85,
              child: PduInspectorSheet(event: evt),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final inLayersRect = tester.getRect(find.text('In Layers'));
      final outLayersRect = tester.getRect(find.text('Out Layers'));
      final detailFinder = find.text('ARP Request broadcast');
      expect(detailFinder, findsOneWidget);
      final detailRect = tester.getRect(detailFinder);

      // Active details appear in the right pane beside the left OSI stack, visible without scrolling.
      expect(detailRect.left, greaterThan(outLayersRect.right));
      expect(detailRect.left, greaterThan(inLayersRect.right));
      expect(detailRect.top, greaterThanOrEqualTo(0));
      expect(detailRect.bottom, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
    },
  );
}
