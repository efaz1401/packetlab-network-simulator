import 'package:android_packet_tracer/canvas/topology_canvas.dart';
import 'package:android_packet_tracer/sheets/component_drawer_sheet.dart';
import 'package:android_packet_tracer/sheets/port_picker_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'dragging device moves coordinates cleanly and search drawer filters templates',
    (tester) async {
      final ctrl = WorkspaceController();
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(200, 200),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TopologyCanvas(
              controller: ctrl,
              onOpenCli: (_) {},
              onOpenDesktop: (_) {},
              onStartWire: (_) {},
              onTapCable: (_) {},
            ),
          ),
        ),
      );
      await tester.drag(
        find.byKey(ValueKey('device_node_${r0.id}')),
        const Offset(60, 40),
      );
      await tester.pumpAndSettle();
      expect(ctrl.topology.devices[r0.id]!.x, closeTo(260, 5));
      expect(ctrl.topology.devices[r0.id]!.y, closeTo(240, 5));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComponentDrawerSheet(controller: ctrl, onPicked: () {}),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '2960');
      await tester.pumpAndSettle();
      expect(find.text('Catalyst 2960'), findsOneWidget);
      expect(find.text('Cisco 1941'), findsNothing);
      ctrl.dispose();
    },
  );

  testWidgets(
    'port picker disables occupied ports and hides incompatible media',
    (tester) async {
      final ctrl = WorkspaceController();
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      final sw0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(250, 100),
      );
      ctrl.connectPorts(
        PortRef(r0.id, 'GigabitEthernet0/0'),
        PortRef(sw0.id, 'FastEthernet0/1'),
        CableType.copperStraight,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PortPickerSheet(
              device: r0,
              topology: ctrl.topology,
              cableType: CableType.copperStraight,
            ),
          ),
        ),
      );
      final occupiedTile = tester.widget<ListTile>(
        find.ancestor(
          of: find.text('GigabitEthernet0/0'),
          matching: find.byType(ListTile),
        ),
      );
      expect(occupiedTile.enabled, isFalse);
      expect(find.text('Console0'), findsNothing);
      expect(find.text('Serial0/0/0'), findsNothing);
      ctrl.dispose();
    },
  );
}
