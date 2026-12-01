import 'package:android_packet_tracer/app/about_dialog.dart';
import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/desktop/server_services_sheet.dart';
import 'package:android_packet_tracer/labs/starter_labs_sheet.dart';
import 'package:android_packet_tracer/main.dart';
import 'package:android_packet_tracer/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/sheets/device_tables_sheet.dart';
import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/simulation/simulation_bar.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/terminal/ios_terminal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'all_major_sheets_render_without_overflow_in_portrait_and_landscape',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(250, 100),
      );
      final srv0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_server',
        const Offset(400, 100),
      );
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ctrl.dispose();
      });

      for (final size in const [Size(360, 800), Size(800, 360)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        for (final widget in <Widget>[
          WorkspaceScreen(controller: ctrl),
          SimulationBar(controller: ctrl, onOpenEvents: () {}),
          IosTerminalSheet(controller: ctrl, device: r0),
          DeviceConfigSheet(controller: ctrl, device: r0),
          DeviceTablesSheet(controller: ctrl, device: r0),
          PcDesktopSheet(controller: ctrl, device: pc0),
          ServerServicesSheet(controller: ctrl, device: srv0),
          EventListDrawer(controller: ctrl, onInspectEvent: (_) {}),
          StarterLabsSheet(onSelectAsset: (_) {}),
        ]) {
          await tester.pumpWidget(MaterialApp(home: Scaffold(body: widget)));
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '${widget.runtimeType} overflowed at $size',
          );
        }
      }
    },
  );

  testWidgets('About dialog shows clean-room educational notice', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showAptAboutDialog(context),
                child: const Text('Open About'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open About'));
    await tester.pumpAndSettle();
    expect(find.text('Android Packet Tracer Beta'), findsOneWidget);
    expect(
      find.textContaining('not affiliated with Cisco Systems, Inc.'),
      findsOneWidget,
    );
  });

  testWidgets('IosTerminalSheet renders cleanly in landscape with active soft keyboard', (
    tester,
  ) async {
    final ctrl = WorkspaceController(startTicker: false);
    final r0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(100, 100));
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      ctrl.dispose();
    });
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(800, 360),
          viewInsets: EdgeInsets.only(bottom: 220),
        ),
        child: MaterialApp(
          home: Scaffold(
            body: FractionallySizedBox(
              heightFactor: 0.88,
              child: IosTerminalSheet(controller: ctrl, device: r0),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('twenty_device_topology_ticks_under_250ms', () {
    final ctrl = WorkspaceController(startTicker: false);
    final sw = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_2960',
      const Offset(200, 200),
    );
    for (var i = 0; i < 19; i++) {
      final pc = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        Offset(50.0 * i, 350),
      );
      ctrl.connectPorts(
        PortRef(pc.id, 'FastEthernet0'),
        PortRef(sw.id, 'FastEthernet0/${i + 1}'),
        CableType.copperStraight,
      );
    }
    final swWatch = Stopwatch()..start();
    for (var t = 0; t < 100; t++) {
      ctrl.engine.tick(50);
    }
    swWatch.stop();
    expect(swWatch.elapsedMilliseconds, lessThan(250));
    ctrl.dispose();
  });
}
