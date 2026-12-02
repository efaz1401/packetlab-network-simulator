import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/terminal/ios_terminal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  testWidgets('IosTerminalSheet auto-focuses cli_input_field on open', (
    tester,
  ) async {
    final ctrl = WorkspaceController(startTicker: false);
    final r0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_1941',
      const Offset(100, 100),
    );
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: IosTerminalSheet(controller: ctrl, device: r0)),
      ),
    );
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('cli_input_field')),
    );
    expect(field.focusNode!.hasFocus, isTrue);

    // Explicit autoFocus: false opts out cleanly without requesting focus.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IosTerminalSheet(
            key: const ValueKey('terminal_no_autofocus'),
            controller: ctrl,
            device: r0,
            autoFocus: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final optedOutField = tester.widget<TextField>(
      find.byKey(const ValueKey('cli_input_field')),
    );
    expect(optedOutField.focusNode!.hasFocus, isFalse);
  });

  testWidgets('IosTerminalSheet A- and A+ adjust terminal scrollback font size', (
    tester,
  ) async {
    final ctrl = WorkspaceController(startTicker: false);
    final r0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_1941',
      const Offset(100, 100),
    );
    ctrl.terminalFor(r0.id).executeLine('show ip interface brief');
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: IosTerminalSheet(controller: ctrl, device: r0)),
      ),
    );
    await tester.pumpAndSettle();

    double currentFontSize() {
      final text = tester.widget<Text>(
        find
            .byWidgetPredicate(
              (w) =>
                  w is Text &&
                  (w.data?.contains('GigabitEthernet0/0') ?? false),
            )
            .first,
      );
      return text.style!.fontSize!;
    }

    expect(find.byTooltip('Increase font size'), findsOneWidget);
    expect(find.byTooltip('Decrease font size'), findsOneWidget);
    expect(currentFontSize(), 11.5);

    await tester.tap(find.byTooltip('Increase font size'));
    await tester.pumpAndSettle();
    expect(currentFontSize(), 12.5);

    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('Increase font size'));
      await tester.pumpAndSettle();
    }
    expect(currentFontSize(), 16.0);

    await tester.tap(find.byTooltip('Decrease font size'));
    await tester.pumpAndSettle();
    expect(currentFontSize(), 15.0);

    for (var i = 0; i < 10; i++) {
      await tester.tap(find.byTooltip('Decrease font size'));
      await tester.pumpAndSettle();
    }
    expect(currentFontSize(), 9.0);
  });

  testWidgets(
    'IosTerminalSheet preserves unwrapped horizontal-scroll alignment by default and toggles wrap',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;

      final ctrl = WorkspaceController(startTicker: false);
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      ctrl.terminalFor(r0.id).executeLine('show ip interface brief');
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: IosTerminalSheet(controller: ctrl, device: r0)),
        ),
      );
      await tester.pumpAndSettle();

      // Default mode: unwrapped with horizontal scroll viewport.
      final horizScroll = find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      );
      expect(horizScroll, findsOneWidget);
      final unwrappedText = tester.widget<Text>(
        find
            .byWidgetPredicate(
              (w) =>
                  w is Text &&
                  (w.data?.contains('GigabitEthernet0/0') ?? false),
            )
            .first,
      );
      expect(unwrappedText.softWrap, isFalse);

      // Tapping wrap toggle enables soft wrapping and updates tooltip.
      await tester.tap(find.byTooltip('Wrap long lines'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Disable line wrap'), findsOneWidget);
      expect(horizScroll, findsNothing);
      final wrappedText = tester.widget<Text>(
        find
            .byWidgetPredicate(
              (w) =>
                  w is Text &&
                  (w.data?.contains('GigabitEthernet0/0') ?? false),
            )
            .first,
      );
      expect(wrappedText.softWrap, isTrue);
    },
  );

  testWidgets('IosTerminalSheet Copy button copies scrollback cleanly', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = (call.arguments as Map).cast<String, Object?>();
          copied.add(args['text']! as String);
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    final ctrl = WorkspaceController(startTicker: false);
    final r0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_1941',
      const Offset(100, 100),
    );
    ctrl.terminalFor(r0.id).executeLine('show ip interface brief');
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: IosTerminalSheet(controller: ctrl, device: r0)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Copy output'));
    await tester.pumpAndSettle();

    expect(copied, hasLength(1));
    expect(copied.single, contains('GigabitEthernet0/0'));
    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets(
    'IosTerminalSheet header actions fit 360dp portrait at 1.4x text scale without overflow',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      const viewport = Size(360, 800);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;

      final ctrl = WorkspaceController(startTicker: false);
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: viewport,
            padding: EdgeInsets.only(top: 24, bottom: 24),
            textScaler: TextScaler.linear(1.4),
          ),
          child: MaterialApp(
            home: Scaffold(
              body: IosTerminalSheet(
                controller: ctrl,
                device: r0,
                autoFocus: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
