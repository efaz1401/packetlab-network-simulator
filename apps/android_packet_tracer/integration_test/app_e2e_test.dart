import 'package:android_packet_tracer/canvas/topology_canvas.dart';
import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/labs/starter_labs_sheet.dart';
import 'package:android_packet_tracer/main.dart';
import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/simulation/pdu_inspector_sheet.dart';
import 'package:android_packet_tracer/simulation/scenario_dock.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
import 'package:android_packet_tracer/terminal/ios_terminal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Pumps frames in fixed intervals without hanging on continuous 50ms realtime ticks.
Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  const step = Duration(milliseconds: 50);
  final steps = (duration.inMilliseconds / step.inMilliseconds).ceil();
  for (var i = 0; i < steps; i++) {
    await tester.pump(step);
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 8),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
  expect(finder, findsAtLeastNWidgets(1), reason: reason);
}

Future<void> _pumpUntilGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 8),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isEmpty) {
      return;
    }
  }
  expect(finder, findsNothing, reason: reason);
}

Future<void> _tapOverflowMenuItem(WidgetTester tester, String label) async {
  await tester.tap(find.byType(PopupMenuButton<String>));
  await _pumpUntilFound(tester, find.text(label));
  // Wait for PopupMenuRoute entrance animation so menu items are interactive.
  await _pumpFor(tester, const Duration(milliseconds: 350));
  await tester.tap(find.text(label));
}

Future<void> _openStarterLab(
  WidgetTester tester,
  String labTitle, {
  bool fromOnboarding = false,
}) async {
  if (fromOnboarding) {
    await tester.tap(find.text('Browse Starter Labs'));
  } else {
    await _tapOverflowMenuItem(tester, 'Starter Labs');
  }

  final sheet = find.byType(StarterLabsSheet);
  await _pumpUntilFound(tester, sheet);
  await _pumpFor(tester, const Duration(milliseconds: 300));

  final targetLab = find.text(labTitle);
  final scrollable = find.descendant(
    of: sheet,
    matching: find.byType(Scrollable),
  );
  await tester.scrollUntilVisible(targetLab, 150, scrollable: scrollable);
  await _pumpFor(tester, const Duration(milliseconds: 150));
  await tester.tap(targetLab);
  await _pumpFor(tester, const Duration(milliseconds: 350));

  final dirtyDialog = find.text('Discard Unsaved Changes?');
  if (dirtyDialog.evaluate().isNotEmpty) {
    await tester.tap(find.text('Discard'));
    await _pumpUntilGone(tester, dirtyDialog);
  }

  await _pumpUntilGone(tester, sheet);
  await _pumpFor(tester, const Duration(milliseconds: 450));
}

void _expectDevicesPresentAndFitted(
  WidgetTester tester,
  List<({String id, String label})> devices,
) {
  final canvasFinder = find.byType(TopologyCanvas);
  expect(canvasFinder, findsOneWidget);
  final canvasRect = tester.getRect(canvasFinder);

  for (final dev in devices) {
    final node = find.byKey(ValueKey('device_node_${dev.id}'));
    expect(node, findsOneWidget, reason: 'Missing device node ${dev.id}');
    expect(
      find.descendant(of: node, matching: find.text(dev.label)),
      findsOneWidget,
      reason: 'Missing device label ${dev.label}',
    );
    final rect = tester.getRect(node);
    expect(
      rect.left,
      greaterThanOrEqualTo(canvasRect.left - 2.0),
      reason: '${dev.label} left clipped outside canvas',
    );
    expect(
      rect.right,
      lessThanOrEqualTo(canvasRect.right + 2.0),
      reason: '${dev.label} right clipped outside canvas',
    );
    expect(
      rect.top,
      greaterThanOrEqualTo(canvasRect.top - 2.0),
      reason: '${dev.label} top clipped above canvas',
    );
    expect(
      rect.bottom,
      lessThanOrEqualTo(canvasRect.bottom + 2.0),
      reason: '${dev.label} bottom clipped below canvas',
    );
  }
}

Future<void> _openDeviceCli(WidgetTester tester, String deviceId) async {
  await tester.tap(find.byKey(ValueKey('device_node_$deviceId')));
  await _pumpUntilFound(tester, find.text('CLI'));
  await tester.tap(find.text('CLI'));
  await _pumpUntilFound(tester, find.byType(IosTerminalSheet));
  await _pumpFor(tester, const Duration(milliseconds: 300));
}

Future<void> _runCliCommand(WidgetTester tester, String command) async {
  await tester.enterText(
    find.byKey(const ValueKey('cli_input_field')),
    command,
  );
  await _pumpFor(tester, const Duration(milliseconds: 150));
  await tester.tap(find.byTooltip('Send command'));
  await _pumpFor(tester, const Duration(milliseconds: 250));
}

Future<void> _closeCli(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Close CLI'));
  await _pumpUntilGone(tester, find.byType(IosTerminalSheet));
  await _pumpFor(tester, const Duration(milliseconds: 250));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('full student workflow e2e across labs 05, 06, 07 and simulation mode', (
    tester,
  ) async {
    // Ensure a deterministic cold launch regardless of previous manual sessions.
    final storage = await LabStorageService.createDefault();
    await storage.clearAutosave();

    await tester.pumpWidget(const AndroidPacketTracerApp());
    await _pumpUntilFound(tester, find.text('Start a Network Lab'));

    // 1. Cold launch empty onboarding CTA.
    expect(find.text('Start a Network Lab'), findsOneWidget);
    expect(find.text('Browse Starter Labs'), findsOneWidget);

    // 2. Load Lab 05 and verify all 4 devices present & auto-fitted.
    await _openStarterLab(
      tester,
      '05 — Redundant STP Loop + DNS & Web Server',
      fromOnboarding: true,
    );
    _expectDevicesPresentAndFitted(tester, const [
      (id: 'pc0', label: 'PC0'),
      (id: 'sw0', label: 'SW0-Root'),
      (id: 'sw1', label: 'SW1'),
      (id: 'srv0', label: 'Web-DNS'),
    ]);

    // 3. Fast-forward +30s twice, inspect SW1 STP blocking port in CLI.
    await tester.tap(find.text('+30s'));
    await _pumpFor(tester, const Duration(milliseconds: 200));
    await tester.tap(find.text('+30s'));
    await _pumpFor(tester, const Duration(milliseconds: 300));
    expect(find.textContaining(RegExp(r'^6\d\.\ds$')), findsOneWidget);

    await _openDeviceCli(tester, 'sw1');
    await _runCliCommand(tester, 'show spanning-tree');
    final cliSheet = find.byType(IosTerminalSheet);
    expect(
      find.descendant(of: cliSheet, matching: find.textContaining('Altn')),
      findsAtLeastNWidgets(1),
    );
    expect(
      find.descendant(of: cliSheet, matching: find.textContaining('BLK')),
      findsAtLeastNWidgets(1),
    );
    await _closeCli(tester);

    // 4. Open PC0 -> Desktop -> Web Browser -> http://web.lab.local/index.html -> HTTP 200.
    await tester.tap(find.byKey(const ValueKey('device_node_pc0')));
    await _pumpUntilFound(tester, find.text('Desktop'));
    await tester.tap(find.text('Desktop'));
    await _pumpUntilFound(tester, find.byType(PcDesktopSheet));
    await _pumpFor(tester, const Duration(milliseconds: 300));

    await tester.tap(find.text('Web Browser'));
    await _pumpUntilFound(
      tester,
      find.byKey(const ValueKey('browser_url_field')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('browser_url_field')),
      'http://web.lab.local/index.html',
    );
    await _pumpFor(tester, const Duration(milliseconds: 150));
    await tester.tap(find.text('Go'));
    await _pumpUntilFound(tester, find.text('HTTP 200'));
    expect(find.text('HTTP 200'), findsOneWidget);

    await tester.tap(find.byTooltip('Close Desktop'));
    await _pumpUntilGone(tester, find.byType(PcDesktopSheet));
    await _pumpFor(tester, const Duration(milliseconds: 250));

    // Dismiss selected PC0 pill before Simulation Mode PDU taps.
    if (find.byTooltip('Close').evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip('Close'));
      await _pumpFor(tester, const Duration(milliseconds: 200));
    }

    // 5. Simulation Mode -> Simple PDU (PC0 -> Web-DNS) -> Step Forward -> Events -> PDU Inspector.
    await tester.tap(find.text('Simulation'));
    await _pumpUntilFound(tester, find.byTooltip('Step Forward'));
    await tester.tap(find.text('Simple PDU'));
    await _pumpFor(tester, const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('device_node_pc0')));
    await _pumpFor(tester, const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const ValueKey('device_node_srv0')));
    await _pumpUntilFound(tester, find.byType(ScenarioDock));

    expect(
      find.descendant(
        of: find.byType(ScenarioDock),
        matching: find.text('PC0 -> Web-DNS'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Step Forward'));
    await _pumpFor(tester, const Duration(milliseconds: 500));

    await tester.tap(find.text('Events'));
    final eventDrawer = find.byType(EventListDrawer);
    await _pumpUntilFound(tester, eventDrawer);
    await _pumpFor(tester, const Duration(milliseconds: 250));

    // Filter to ICMP so the originating Simple PDU event with Outbound PDU is first.
    await tester.tap(
      find.descendant(of: eventDrawer, matching: find.text('None')),
    );
    await _pumpFor(tester, const Duration(milliseconds: 150));
    await tester.tap(
      find.descendant(of: eventDrawer, matching: find.text('ICMP')),
    );
    await _pumpFor(tester, const Duration(milliseconds: 200));

    final firstIcmpEvent = find
        .descendant(of: eventDrawer, matching: find.text('-- -> PC0'))
        .first;
    expect(firstIcmpEvent, findsOneWidget);
    await tester.tap(firstIcmpEvent);

    final inspector = find.byType(PduInspectorSheet);
    await _pumpUntilFound(tester, inspector);
    await _pumpFor(tester, const Duration(milliseconds: 250));

    expect(
      find.descendant(of: inspector, matching: find.text('OSI Model')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: inspector, matching: find.text('Outbound PDU')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(of: inspector, matching: find.text('Challenge Me')),
    );
    await _pumpFor(tester, const Duration(milliseconds: 200));
    expect(
      find.descendant(
        of: inspector,
        matching: find.textContaining('Quiz: What action does'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(of: inspector, matching: find.text('Outbound PDU')),
    );
    await _pumpFor(tester, const Duration(milliseconds: 250));
    expect(
      find.descendant(of: inspector, matching: find.text('ICMP')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: inspector, matching: find.text('192.168.5.10')),
      findsAtLeastNWidgets(1),
    );

    await tester.tap(find.byTooltip('Close PDU Inspector'));
    await _pumpUntilGone(tester, inspector);
    await tester.tap(
      find.descendant(of: eventDrawer, matching: find.text('Show All')),
    );
    await _pumpFor(tester, const Duration(milliseconds: 150));
    await tester.tap(find.byTooltip('Close Event List'));
    await _pumpUntilGone(tester, eventDrawer);

    // 6. Load Lab 06 (NAT/PAT & Extended ACL) -> verify devices & NAT/ACL CLI.
    await _openStarterLab(tester, '06 — NAT/PAT & Extended ACL Firewall');
    _expectDevicesPresentAndFitted(tester, const [
      (id: 'pc0', label: 'PC-Inside'),
      (id: 'pc1', label: 'PC-Admin'),
      (id: 'sw0', label: 'SW-LAN'),
      (id: 'r0', label: 'NAT-RTR'),
      (id: 'r1', label: 'ISP-RTR'),
      (id: 'srv0', label: 'Public-Web'),
    ]);

    await _openDeviceCli(tester, 'r0');
    await _runCliCommand(tester, 'show ip nat translations');
    expect(
      find.descendant(
        of: cliSheet,
        matching: find.textContaining('198.51.100.5'),
      ),
      findsAtLeastNWidgets(1),
    );
    await _runCliCommand(tester, 'show ip nat statistics');
    expect(
      find.descendant(
        of: cliSheet,
        matching: find.textContaining('Total active translations:'),
      ),
      findsAtLeastNWidgets(1),
    );
    await _runCliCommand(tester, 'show access-lists');
    expect(
      find.descendant(
        of: cliSheet,
        matching: find.textContaining('Extended IP access list FIREWALL'),
      ),
      findsAtLeastNWidgets(1),
    );
    await _closeCli(tester);

    // 7. Load Lab 07 (Port Security & SSH) -> verify all 4 devices present.
    await _openStarterLab(tester, '07 — Switch Port Security & SSH Management');
    _expectDevicesPresentAndFitted(tester, const [
      (id: 'r0', label: 'R-MGMT'),
      (id: 'sw0', label: 'SW-SEC'),
      (id: 'pc0', label: 'PC-Admin'),
      (id: 'pc1', label: 'PC-User'),
    ]);

    // Mark Lab 07 dirty via CLI inspection, then test New Lab dirty guard & clean reset.
    await _openDeviceCli(tester, 'sw0');
    await _runCliCommand(tester, 'show ip ssh');
    expect(
      find.descendant(
        of: cliSheet,
        matching: find.textContaining('SSH Enabled'),
      ),
      findsAtLeastNWidgets(1),
    );
    await _closeCli(tester);

    // 8. New Lab dirty-confirmation guard (Cancel keeps lab; Discard resets cleanly).
    await _tapOverflowMenuItem(tester, 'New Lab');
    await _pumpUntilFound(tester, find.text('Discard Unsaved Changes?'));
    await _pumpFor(tester, const Duration(milliseconds: 200));
    await tester.tap(find.text('Cancel'));
    await _pumpUntilGone(tester, find.text('Discard Unsaved Changes?'));
    await _pumpFor(tester, const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('device_node_sw0')), findsOneWidget);

    await _tapOverflowMenuItem(tester, 'New Lab');
    await _pumpUntilFound(tester, find.text('Discard Unsaved Changes?'));
    await _pumpFor(tester, const Duration(milliseconds: 200));
    await tester.tap(find.text('Discard'));
    await _pumpUntilGone(tester, find.text('Discard Unsaved Changes?'));
    await _pumpUntilFound(tester, find.text('Start a Network Lab'));

    expect(find.text('Start a Network Lab'), findsOneWidget);
    expect(find.text('Browse Starter Labs'), findsOneWidget);
    expect(find.byKey(const ValueKey('device_node_sw0')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
