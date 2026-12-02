import 'package:android_packet_tracer/app/about_dialog.dart';
import 'package:android_packet_tracer/canvas/topology_canvas.dart';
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
    expect(find.text('Version 1.1.0-beta'), findsOneWidget);
    expect(
      find.textContaining('not affiliated with Cisco Systems, Inc.'),
      findsOneWidget,
    );
    expect(find.textContaining('IEEE 802.3/LLC/SNAP'), findsOneWidget);
    expect(find.textContaining('IPv4 ACLs'), findsOneWidget);
    expect(find.textContaining('Static NAT & PAT'), findsOneWidget);
    expect(find.textContaining('Port Security'), findsOneWidget);
    expect(find.textContaining('DHCP Relay'), findsOneWidget);
    expect(find.textContaining('SSHv2'), findsOneWidget);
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

  testWidgets(
    'empty_workspace_screen_does_not_rebuild_on_idle_realtime_ticks',
    (tester) async {
      final ctrl = WorkspaceController();
      var disposed = false;
      addTearDown(() {
        if (!disposed) ctrl.dispose();
      });
      var notifications = 0;
      ctrl.addListener(() => notifications++);

      await tester.pumpWidget(
        MaterialApp(home: WorkspaceScreen(controller: ctrl)),
      );
      await tester.pump();

      final initialScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      final initialCanvas = tester.widget<TopologyCanvas>(
        find.byType(TopologyCanvas),
      );
      final initialBar = tester.widget<SimulationBar>(
        find.byType(SimulationBar),
      );

      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(notifications, 0);
      expect(
        identical(tester.widget<Scaffold>(find.byType(Scaffold)), initialScaffold),
        isTrue,
      );
      expect(
        identical(
          tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)),
          initialCanvas,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<SimulationBar>(find.byType(SimulationBar)),
          initialBar,
        ),
        isTrue,
      );
      expect(find.text('0.0s'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      disposed = true;
      ctrl.dispose();
    },
  );

  testWidgets(
    'idle_non_empty_workspace_updates_clock_without_rebuilding_scaffold',
    (tester) async {
      final ctrl = WorkspaceController();
      var disposed = false;
      addTearDown(() {
        if (!disposed) ctrl.dispose();
      });
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(100, 100),
      );
      final pc1 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(300, 100),
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(pc1.id, 'FastEthernet0'),
        CableType.copperCross,
      );

      await tester.pumpWidget(
        MaterialApp(home: WorkspaceScreen(controller: ctrl)),
      );
      await tester.pump();
      expect(find.text('0.0s'), findsOneWidget);

      var notifications = 0;
      ctrl.addListener(() => notifications++);

      final initialScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      final initialCanvas = tester.widget<TopologyCanvas>(
        find.byType(TopologyCanvas),
      );
      final initialBar = tester.widget<SimulationBar>(
        find.byType(SimulationBar),
      );

      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(notifications, 0);
      expect(
        identical(tester.widget<Scaffold>(find.byType(Scaffold)), initialScaffold),
        isTrue,
      );
      expect(
        identical(
          tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)),
          initialCanvas,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<SimulationBar>(find.byType(SimulationBar)),
          initialBar,
        ),
        isTrue,
      );
      expect(find.text('1.0s'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      disposed = true;
      ctrl.dispose();
    },
  );
}
