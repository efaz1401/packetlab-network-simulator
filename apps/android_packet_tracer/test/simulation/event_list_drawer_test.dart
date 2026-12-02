import 'dart:io';

import 'package:android_packet_tracer/main.dart';
import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/simulation/pdu_inspector_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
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

  testWidgets(
    'event_list_drawer_and_pdu_inspector_show_friendly_hostnames_close_button_and_summary',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final raw = File('assets/labs/05_stp_and_web_dns.apt.json').readAsStringSync();
      LabStorageService(Directory.systemTemp).loadFromJsonString(ctrl, raw);
      ctrl.fastForward(45000);
      ctrl.setMode(SimMode.simulation);
      expect(ctrl.triggerSimplePdu('pc0', 'srv0'), isNull);
      ctrl.stepForward();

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
      await tester.pumpAndSettle();

      // Close X button exists in header
      expect(find.byTooltip('Close Event List'), findsOneWidget);
      // Friendly hostnames shown in Simple PDU chip & event rows (not raw IDs)
      expect(find.textContaining('PC0'), findsWidgets);
      expect(find.textContaining('Web-DNS'), findsWidgets);
      expect(find.textContaining('SW0-Root'), findsWidgets);
      expect(find.textContaining('pc0'), findsNothing);
      expect(find.textContaining('srv0'), findsNothing);
      expect(find.textContaining('sw0'), findsNothing);
      // Short packet/port summary shown
      expect(find.textContaining('Who has 192.168.5.5'), findsWidgets);

      // Opening PDU Inspector from WorkspaceScreen shows friendly hostname in title & quiz
      await tester.pumpWidget(
        MaterialApp(home: WorkspaceScreen(controller: ctrl)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Events'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(EventListDrawer),
              matching: find.textContaining('SW0-Root'),
            )
            .first,
      );
      await tester.pumpAndSettle();

      expect(find.byType(PduInspectorSheet), findsOneWidget);
      expect(find.textContaining('PDU Info — SW0-Root'), findsOneWidget);
      expect(find.textContaining('sw0'), findsNothing);

      await tester.tap(find.text('Challenge Me'));
      await tester.pumpAndSettle();
      final quizFinder = find.textContaining('does SW0-Root take');
      await tester.scrollUntilVisible(
        quizFinder,
        120,
        scrollable: find
            .descendant(
              of: find.byType(PduInspectorSheet),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      expect(quizFinder, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );
}
