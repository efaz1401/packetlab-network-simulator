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

  test(
    'stp_and_cdp_frames_render_ieee_802_3_llc_headers_not_ethernet_ii',
    () {
      final srcMac = MacAddress.forPort('sw0', 'FastEthernet0/1');
      final stpFrame = EthernetFrame(
        srcMac: srcMac,
        dstMac: BpduPacket.multicastMac,
        etherType: BpduPacket.etherTypeValue,
        payload: BpduPacket(
          rootPriority: 32769,
          rootMac: srcMac,
          rootPathCost: 0,
          senderPriority: 32769,
          senderMac: srcMac,
          senderPortIndex: 1,
        ),
      );
      final stpSections = stpFrame.toSectionedHeaderFields();
      expect(stpSections.containsKey('Ethernet II'), isFalse);
      expect(stpSections.keys, containsAll(['IEEE 802.3', 'IEEE 802.2 LLC', 'STP']));
      expect(
        stpSections['IEEE 802.3']!.keys,
        containsAll(['Preamble', 'Destination MAC', 'Source MAC', 'Length', 'FCS']),
      );
      expect(stpSections['IEEE 802.2 LLC'], {
        'DSAP': '0x42 (STP)',
        'SSAP': '0x42 (STP)',
        'Control': '0x03',
      });

      final taggedStp = stpFrame.withVlanTag(10).toSectionedHeaderFields();
      expect(taggedStp['IEEE 802.3']!['802.1Q TPID'], '0x8100');
      expect(taggedStp['IEEE 802.3']!['802.1Q VLAN ID'], '10');

      final cdpFrame = EthernetFrame(
        srcMac: srcMac,
        dstMac: CdpPacket.multicastMac,
        etherType: CdpPacket.etherTypeValue,
        payload: const CdpPacket(
          deviceId: 'sw0',
          hostname: 'Switch0',
          portId: 'FastEthernet0/1',
          platform: 'cisco_2960',
        ),
      );
      final cdpSections = cdpFrame.toSectionedHeaderFields();
      expect(cdpSections.containsKey('Ethernet II'), isFalse);
      expect(
        cdpSections.keys,
        containsAll(['IEEE 802.3', 'IEEE 802.2 LLC / SNAP', 'CDP']),
      );
      expect(cdpSections['IEEE 802.2 LLC / SNAP'], {
        'DSAP': '0xAA',
        'SSAP': '0xAA',
        'Control': '0x03',
        'OUI': '0x00000C (Cisco)',
        'PID': '0x2000',
      });

      final dtpFrame = EthernetFrame(
        srcMac: srcMac,
        dstMac: DtpPacket.multicastMac,
        etherType: DtpPacket.etherTypeValue,
        payload: const DtpPacket(
          adminMode: SwitchportMode.dynamicAuto,
          nonegotiate: false,
        ),
      );
      final dtpSections = dtpFrame.toSectionedHeaderFields();
      expect(dtpSections.containsKey('Ethernet II'), isFalse);
      expect(
        dtpSections.keys,
        containsAll(['IEEE 802.3', 'IEEE 802.2 LLC / SNAP', 'DTP']),
      );
      expect(dtpSections['IEEE 802.2 LLC / SNAP'], {
        'DSAP': '0xAA',
        'SSAP': '0xAA',
        'Control': '0x03',
        'OUI': '0x00000C (Cisco)',
        'PID': '0x2004',
      });

      final arpFrame = EthernetFrame(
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
      final arpSections = arpFrame.toSectionedHeaderFields();
      expect(arpSections.keys, containsAll(['Ethernet II', 'ARP']));
      expect(arpSections.containsKey('IEEE 802.3'), isFalse);

      final ipv4Frame = EthernetFrame(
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
            identifier: 1,
            sequence: 1,
          ),
        ),
      );
      final ipv4Sections = ipv4Frame.toSectionedHeaderFields();
      expect(ipv4Sections.keys, containsAll(['Ethernet II', 'IPv4', 'ICMP']));
      expect(ipv4Sections.containsKey('IEEE 802.3'), isFalse);
    },
  );
}
