import 'package:android_packet_tracer/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/sheets/device_tables_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'gui_config_sheet_logs_and_applies_equivalent_ios_commands',
    (tester) async {
      final ctrl = WorkspaceController();
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: r0)),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('config_hostname_field')),
        'EdgeR1',
      );
      await tester.tap(find.text('Apply Hostname'));
      await tester.pumpAndSettle();
      expect(r0.config.hostname, 'EdgeR1');
      expect(find.textContaining('hostname EdgeR1'), findsOneWidget);

      final r1 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(260, 100),
      );
      ctrl.connectPorts(
        PortRef(r0.id, 'GigabitEthernet0/0'),
        PortRef(r1.id, 'GigabitEthernet0/0'),
        CableType.copperCross,
      );
      for (final cmd in [
        'en',
        'conf t',
        'int g0/0',
        'ip add 10.0.0.1 255.255.255.252',
        'no shut',
        'router ospf 1',
        'router-id 1.1.1.1',
        'network 10.0.0.0 0.0.0.3 area 0',
        'end',
      ]) {
        ctrl.terminalFor(r0.id).executeLine(cmd);
      }
      for (final cmd in [
        'en',
        'conf t',
        'int g0/0',
        'ip add 10.0.0.2 255.255.255.252',
        'no shut',
        'int g0/1',
        'ip add 192.168.50.1 255.255.255.0',
        'no shut',
        'router ospf 1',
        'router-id 2.2.2.2',
        'network 10.0.0.0 0.0.0.3 area 0',
        'network 192.168.50.0 0.0.0.255 area 0',
        'end',
      ]) {
        ctrl.terminalFor(r1.id).executeLine(cmd);
      }
      ctrl.fastForward(25000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceTablesSheet(controller: ctrl, device: r0)),
        ),
      );
      expect(find.text('ARP'), findsOneWidget);
      expect(find.text('Routing'), findsOneWidget);
      expect(find.text('OSPF'), findsOneWidget);

      await tester.tap(find.text('Routing'));
      await tester.pumpAndSettle();
      expect(find.text('O'), findsOneWidget);
      expect(find.text('192.168.50.0/24'), findsOneWidget);

      await tester.tap(find.text('OSPF'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2.2.2.2'), findsOneWidget);
      ctrl.dispose();
    },
  );
}
