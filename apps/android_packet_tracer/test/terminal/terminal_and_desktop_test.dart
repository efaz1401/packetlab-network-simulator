import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/terminal/ios_terminal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'IOS accessory bar triggers Tab completion, quick macros, and multi-line paste',
    (tester) async {
      final ctrl = WorkspaceController();
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: IosTerminalSheet(controller: ctrl, device: r0)),
        ),
      );

      await tester.enterText(find.byKey(const ValueKey('cli_input_field')), 'en');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('conf t'));
      await tester.pumpAndSettle();
      expect(ctrl.terminalFor(r0.id).prompt, 'Router(config)#');

      await tester.enterText(find.byKey(const ValueKey('cli_input_field')), 'ho');
      await tester.tap(find.text('Tab'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('cli_input_field')),
      );
      expect(field.controller!.text, 'hostname ');

      ctrl.terminalFor(r0.id).pasteLines(
        'hostname LAB1\nint g0/0\nip add 10.0.0.1 255.255.255.0\nno shut\nend',
      );
      expect(r0.config.hostname, 'LAB1');
      ctrl.dispose();
    },
  );

  testWidgets('PC Console Terminal requires a Console cable on RS232', (
    tester,
  ) async {
    final ctrl = WorkspaceController();
    final pc0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'generic_pc',
      const Offset(100, 100),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0)),
      ),
    );
    await tester.tap(find.text('Terminal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Connect a Console cable'), findsOneWidget);

    // Connect a console cable to r0 -> Console Terminal now opens r0 CLI
    final r0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_1941',
      const Offset(250, 100),
    );
    ctrl.connectPorts(
      PortRef(pc0.id, 'RS232'),
      PortRef(r0.id, 'Console0'),
      CableType.console,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cli_input_field')), findsOneWidget);
    ctrl.dispose();
  });
}
