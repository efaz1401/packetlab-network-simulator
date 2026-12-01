import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'PC Web Browser resolves DNS and renders Server-PT HTTP page',
    (tester) async {
      final ctrl = WorkspaceController();
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(100, 100),
      );
      final srv0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_server',
        const Offset(300, 100),
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(srv0.id, 'FastEthernet0'),
        CableType.autoChoose,
      );
      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.2')
        ..mask = SubnetMask.fromPrefixLength(24);
      pc0.config.host!.dns = Ipv4Address.parse('10.0.0.5');
      srv0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.5')
        ..mask = SubnetMask.fromPrefixLength(24);
      srv0.config.services!
        ..dnsEnabled = true
        ..httpEnabled = true
        ..dnsRecords.add(
          DnsRecord(
            name: 'site.local',
            type: DnsRecordType.a,
            value: '10.0.0.5',
          ),
        )
        ..httpPages['/index.html'] = '<h1>Hello Android PT</h1>';
      ctrl.topology.recomputeLinkStates();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0)),
        ),
      );
      await tester.tap(find.text('Web Browser'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('browser_url_field')),
        'http://site.local/index.html',
      );
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hello Android PT'), findsOneWidget);
      ctrl.dispose();
    },
  );
}
