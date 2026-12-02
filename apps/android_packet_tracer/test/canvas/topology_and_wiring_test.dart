import 'dart:io';
import 'dart:ui' as ui;

import 'package:android_packet_tracer/canvas/device_icons_painter.dart';
import 'package:android_packet_tracer/canvas/topology_canvas.dart';
import 'package:android_packet_tracer/main.dart';
import 'package:android_packet_tracer/sheets/cable_inspect_sheet.dart';
import 'package:android_packet_tracer/sheets/component_drawer_sheet.dart';
import 'package:android_packet_tracer/sheets/port_picker_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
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

  testWidgets(
    'topology_canvas_auto_fits_loaded_lab_into_portrait_viewport',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;

      final ctrl = WorkspaceController(startTicker: false);
      final raw = File('assets/labs/05_stp_and_web_dns.apt.json').readAsStringSync();
      final err = LabStorageService(Directory.systemTemp).loadFromJsonString(ctrl, raw);
      expect(err, isNull);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: viewport),
          child: MaterialApp(home: WorkspaceScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      for (final label in ['PC0', 'SW0-Root', 'SW1', 'Web-DNS']) {
        final dev = ctrl.topology.devices.values.firstWhere(
          (d) => d.displayName == label || d.config.hostname == label,
        );
        final finder = find.byKey(ValueKey('device_node_${dev.id}'));
        expect(finder, findsOneWidget, reason: '$label node should render');
        final rect = tester.getRect(finder);
        expect(
          rect.left >= 0 &&
              rect.right <= viewport.width &&
              rect.top >= 0 &&
              rect.bottom <= viewport.height,
          isTrue,
          reason: '$label rect $rect clipped outside $viewport',
        );
      }

      // Zoom Mini-Bar controls must exist and zoom in/out/fit properly.
      final fitBtn = find.byTooltip('Fit to Screen');
      final zoomInBtn = find.byTooltip('Zoom In');
      final zoomOutBtn = find.byTooltip('Zoom Out');
      expect(fitBtn, findsOneWidget);
      expect(zoomInBtn, findsOneWidget);
      expect(zoomOutBtn, findsOneWidget);

      final pcFinder = find.byKey(const ValueKey('device_node_pc0'));
      final initialWidth = tester.getRect(pcFinder).width;

      await tester.tap(zoomInBtn);
      await tester.pumpAndSettle();
      final zoomedInWidth = tester.getRect(pcFinder).width;
      expect(zoomedInWidth, greaterThan(initialWidth + 1.0));

      await tester.tap(zoomOutBtn);
      await tester.pumpAndSettle();
      final zoomedOutWidth = tester.getRect(pcFinder).width;
      expect(zoomedOutWidth, lessThan(zoomedInWidth - 1.0));

      // Zoom out again, then Fit to Screen restores all 4 devices cleanly inside viewport.
      await tester.tap(zoomOutBtn);
      await tester.pumpAndSettle();
      await tester.tap(fitBtn);
      await tester.pumpAndSettle();
      expect(tester.getRect(pcFinder).width, closeTo(initialWidth, 1.0));
      for (final dev in ctrl.topology.devices.values) {
        final rect = tester.getRect(find.byKey(ValueKey('device_node_${dev.id}')));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(viewport.width));
      }

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'cable_inspect_port_picker_and_wiring_prompt_use_friendly_names',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final raw = File('assets/labs/05_stp_and_web_dns.apt.json').readAsStringSync();
      LabStorageService(Directory.systemTemp).loadFromJsonString(ctrl, raw);
      final sw0 = ctrl.topology.devices['sw0']!;
      final link = ctrl.topology.links.values.firstWhere(
        (l) =>
            (l.a.deviceId == 'sw0' && l.b.deviceId == 'sw1') ||
            (l.a.deviceId == 'sw1' && l.b.deviceId == 'sw0'),
      );

      // 1. CableInspectSheet uses friendly cable & device hostnames
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CableInspectSheet(
              link: link,
              topology: ctrl.topology,
              onDisconnect: () {},
            ),
          ),
        ),
      );
      expect(find.textContaining('SW0-Root'), findsWidgets);
      expect(find.textContaining('SW1'), findsWidgets);
      expect(find.textContaining('Copper'), findsOneWidget);
      expect(find.textContaining('copperStraight'), findsNothing);
      expect(find.textContaining('autoChoose'), findsNothing);

      // 2. PortPickerSheet uses friendly peer hostname in In use (...)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PortPickerSheet(
              device: sw0,
              topology: ctrl.topology,
              cableType: CableType.copperStraight,
            ),
          ),
        ),
      );
      expect(find.text('Select Port on SW0-Root'), findsOneWidget);
      expect(find.textContaining('In use (SW1:'), findsWidgets);
      expect(find.textContaining('sw1:'), findsNothing);

      // 3. TopologyCanvas wiring prompt uses friendly device:port
      ctrl.pendingWireStart = const PortRef('sw0', 'FastEthernet0/4');
      ctrl.setActiveTool(WorkspaceTool.wire);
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
      expect(find.textContaining('SW0-Root:Fa0/4'), findsOneWidget);
      expect(find.textContaining('sw0:FastEthernet0/4'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'dark_mode_sticky_notes_and_pc_icon_use_high_contrast_colors',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      ctrl.addNote(const Offset(120, 120), 'Dark Mode Note');

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: TopologyCanvas(
                    controller: ctrl,
                    onOpenCli: (_) {},
                    onOpenDesktop: (_) {},
                    onStartWire: (_) {},
                    onTapCable: (_) {},
                  ),
                ),
                const Positioned(
                  left: 10,
                  top: 10,
                  child: DeviceRoleIcon(role: DeviceRole.pc, size: 44),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final noteContainer = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('Dark Mode Note'),
              matching: find.byType(Container),
            )
            .first,
      );
      final deco = noteContainer.decoration! as BoxDecoration;
      expect(deco.color, const Color(0xFF3A3316));
      expect((deco.border! as Border).top.color, const Color(0xFFC9A227));
      final noteText = tester.widget<Text>(find.text('Dark Mode Note'));
      expect(noteText.style?.color, const Color(0xFFFFF5CC));

      final iconPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(DeviceRoleIcon),
          matching: find.byType(CustomPaint),
        ),
      );
      final bytes = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        iconPaint.painter!.paint(Canvas(recorder), const Size(44, 44));
        final img = await recorder.endRecording().toImage(44, 44);
        return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      });
      // Sample top bezel at (22, 7): inside [5.3..38.7] x [5.3..29.0], above inner screen [9.7..]
      final offset = (7 * 44 + 22) * 4;
      final r = bytes!.getUint8(offset);
      final g = bytes.getUint8(offset + 1);
      final b = bytes.getUint8(offset + 2);
      expect(Color.fromARGB(255, r, g, b), const Color(0xFF607D8B));

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'parallel_link_port_labels_offset_outward_without_colliding',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final sw0 = ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(200, 200));
      final sw1 = ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(400, 200));
      ctrl.connectPorts(
        PortRef(sw0.id, 'FastEthernet0/1'),
        PortRef(sw1.id, 'FastEthernet0/1'),
        CableType.copperCross,
      );
      ctrl.connectPorts(
        PortRef(sw0.id, 'FastEthernet0/2'),
        PortRef(sw1.id, 'FastEthernet0/2'),
        CableType.copperCross,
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
      await tester.pumpAndSettle();

      // Find the CustomPaint whose painter paints the topology links (size 2400x1600)
      final canvasPaint = tester.widget<CustomPaint>(
        find
            .descendant(
              of: find.byType(InteractiveViewer),
              matching: find.byType(CustomPaint),
            )
            .first,
      );
      final bytes = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        canvasPaint.painter!.paint(Canvas(recorder), const Size(600, 400));
        final img = await recorder.endRecording().toImage(600, 400);
        return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      });

      bool hasInkNear(int cx, int cy, {int dyRange = 4}) {
        for (var dy = -dyRange; dy <= dyRange; dy++) {
          for (var dx = -8; dx <= 8; dx++) {
            final idx = ((cy + dy) * 600 + (cx + dx)) * 4;
            final a = bytes!.getUint8(idx + 3);
            final r = bytes.getUint8(idx);
            final g = bytes.getUint8(idx + 1);
            final b = bytes.getUint8(idx + 2);
            // Non-transparent text/background ink (grid dots are faint outlineVariant)
            if (a > 160 && (r < 120 || g < 120 || b < 120)) {
              return true;
            }
          }
        }
        return false;
      }

      // Upper link is at y=190 (label above at y=176); lower link is at y=210 (label below at y=224).
      // Gap between cables at y=198..202 should have NO label ink colliding with upper cable's dot.
      expect(hasInkNear(248, 176), isTrue, reason: 'Upper link label should be above at y=176');
      expect(hasInkNear(248, 224), isTrue, reason: 'Lower link label should be outward below at y=224');
      expect(hasInkNear(248, 200, dyRange: 2), isFalse, reason: 'Inter-cable gap must remain clear');

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );
}
