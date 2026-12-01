import 'package:android_packet_tracer/simulation/simulation_bar.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('simple_pdu_rejects_device_without_ip_gracefully', () {
    final ctrl = WorkspaceController();
    final pc0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'generic_pc',
      const Offset(100, 100),
    );
    final r0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_1941',
      const Offset(300, 100),
    );
    expect(
      ctrl.triggerSimplePdu(pc0.id, r0.id),
      contains('no functional IP address'),
    );
    ctrl.dispose();
  });

  testWidgets('switching_mode_mid_animation_resets_cleanly', (tester) async {
    final ctrl = WorkspaceController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SimulationBar(controller: ctrl, onOpenEvents: () {}),
        ),
      ),
    );
    await tester.tap(find.text('Simulation'));
    await tester.pumpAndSettle();
    ctrl.setAutoPlay(true);
    await tester.tap(find.text('Realtime'));
    await tester.pumpAndSettle();
    expect(ctrl.isAutoPlaying, isFalse);
    expect(ctrl.activeEnvelopes, isEmpty);
    expect(tester.takeException(), isNull);
    ctrl.dispose();
  });

  testWidgets('simulation_bar_cycles_speed_and_toggles_constant_delay', (tester) async {
    final ctrl = WorkspaceController(startTicker: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: SimulationBar(
            controller: ctrl,
            onOpenEvents: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('Simulation'));
    await tester.pumpAndSettle();

    expect(ctrl.playbackSpeed, 1.0);
    expect(find.text('1.0×'), findsOneWidget);
    await tester.tap(find.text('1.0×'));
    await tester.pumpAndSettle();
    expect(ctrl.playbackSpeed, 2.0);
    await tester.tap(find.text('2.0×'));
    await tester.pumpAndSettle();
    expect(ctrl.playbackSpeed, 3.0);
    await tester.tap(find.text('3.0×'));
    await tester.pumpAndSettle();
    expect(ctrl.playbackSpeed, 0.5);
    await tester.tap(find.text('0.5×'));
    await tester.pumpAndSettle();
    expect(ctrl.playbackSpeed, 1.0);

    final initialDelay = ctrl.constantDelay;
    await tester.tap(find.byTooltip('Constant Delay'));
    await tester.pumpAndSettle();
    expect(ctrl.constantDelay, !initialDelay);

    await tester.tap(find.byTooltip('Constant Delay'));
    await tester.pumpAndSettle();
    expect(ctrl.constantDelay, initialDelay);

    expect(tester.takeException(), isNull);
    ctrl.dispose();
  });
}
