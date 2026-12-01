import 'package:android_packet_tracer/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/sheets/device_tables_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceTablesSheet(controller: ctrl, device: r0)),
        ),
      );
      expect(find.text('ARP'), findsOneWidget);
      expect(find.text('Routing'), findsOneWidget);
      ctrl.dispose();
    },
  );
}
