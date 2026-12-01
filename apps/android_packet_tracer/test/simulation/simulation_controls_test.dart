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
}
