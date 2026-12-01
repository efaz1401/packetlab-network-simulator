import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'filter chips toggle engine.visibleFilters and display bufferFull banner',
    (tester) async {
      final ctrl = WorkspaceController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EventListDrawer(
              controller: ctrl,
              onInspectEvent: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.widgetWithText(FilterChip, 'ARP'));
      await tester.pumpAndSettle();
      expect(ctrl.engine.visibleFilters.contains(ProtocolType.arp), isFalse);
      await tester.tap(find.text('Show All'));
      await tester.pumpAndSettle();
      expect(ctrl.engine.visibleFilters.contains(ProtocolType.arp), isTrue);

      for (var i = 0; i < 1005; i++) {
        ctrl.engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc1');
      }
      ctrl.markDirty();
      await tester.pumpAndSettle();
      expect(find.textContaining('Simulation Buffer Full'), findsOneWidget);
      ctrl.dispose();
    },
  );
}
