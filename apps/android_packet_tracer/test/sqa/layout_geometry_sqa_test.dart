import 'dart:io';

import 'package:android_packet_tracer/canvas/topology_canvas.dart';
import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/main.dart';
import 'package:android_packet_tracer/sheets/workspace_list_sheet.dart';
import 'package:android_packet_tracer/simulation/complex_pdu_sheet.dart';
import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/simulation/scenario_dock.dart';
import 'package:android_packet_tracer/simulation/simulation_bar.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

final class _FakeLabStorageService extends LabStorageService {
  _FakeLabStorageService() : super(Directory.systemTemp);

  int saveWithPickerCalls = 0;
  int exportToFileCalls = 0;
  int pickAndImportCalls = 0;
  String? lastSaveTitle;
  String? nextSaveResult = '/storage/emulated/0/Download/Lab_Export.apt.json';
  String? nextImportError;

  @override
  Future<bool> hasAutosave() async => false;

  @override
  Future<void> writeAutosave(WorkspaceController controller) async {}

  @override
  Future<void> clearAutosave() async {}

  @override
  Future<File> exportToFile(
    WorkspaceController controller,
    String title,
  ) async {
    exportToFileCalls++;
    return File('${appDir.path}${Platform.pathSeparator}$title.apt.json');
  }

  @override
  Future<String?> saveWithPicker(
    WorkspaceController controller,
    String title,
  ) async {
    saveWithPickerCalls++;
    lastSaveTitle = title;
    return nextSaveResult;
  }

  @override
  Future<String?> pickAndImportLab(WorkspaceController controller) async {
    pickAndImportCalls++;
    return nextImportError;
  }
}

void main() {
  Future<void> pumpWorkspace(
    WidgetTester tester,
    WorkspaceController ctrl,
    Size size, {
    double textScale = 1.0,
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          padding: padding,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(home: WorkspaceScreen(controller: ctrl)),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectInsideViewport(
    WidgetTester tester,
    Finder finder,
    Size viewport, {
    required String label,
  }) {
    expect(finder, findsOneWidget, reason: '$label should exist');
    final rect = tester.getRect(finder);
    expect(
      rect.left,
      greaterThanOrEqualTo(-0.5),
      reason: '$label left (${rect.left}) clipped outside [0..${viewport.width}]',
    );
    expect(
      rect.right,
      lessThanOrEqualTo(viewport.width + 0.5),
      reason: '$label right (${rect.right}) clipped outside [0..${viewport.width}]',
    );
    expect(
      rect.top,
      greaterThanOrEqualTo(0.0),
      reason: '$label top (${rect.top}) clipped above viewport',
    );
    expect(
      rect.bottom,
      lessThanOrEqualTo(viewport.height + 0.5),
      reason: '$label bottom (${rect.bottom}) clipped below viewport',
    );
    expect(
      finder.hitTestable(),
      findsOneWidget,
      reason: '$label should be hittable without scrolling',
    );
  }

  testWidgets(
    'fab_never_overlaps_simulation_bar_in_realtime_or_simulation_mode',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const sizes = [Size(360, 800), Size(412, 915), Size(800, 360)];
      for (final size in sizes) {
        final ctrl = WorkspaceController(startTicker: false);
        await pumpWorkspace(tester, ctrl, size);

        for (final mode in [SimMode.realtime, SimMode.simulation]) {
          ctrl.setMode(mode);
          await tester.pumpAndSettle();

          final fabFinder = find.byType(FloatingActionButton);
          final barFinder = find.byType(SimulationBar);
          expect(fabFinder, findsOneWidget, reason: 'FAB missing at $size $mode');
          expect(barFinder, findsOneWidget, reason: 'Bar missing at $size $mode');

          final fabRect = tester.getRect(fabFinder);
          final barRect = tester.getRect(barFinder);

          expect(
            fabRect.overlaps(barRect),
            isFalse,
            reason: 'FAB $fabRect overlaps SimulationBar $barRect at $size $mode',
          );
          expect(
            barRect.width,
            closeTo(size.width, 1.0),
            reason: 'SimulationBar width ${barRect.width} != ${size.width} at $size $mode',
          );
          expect(tester.takeException(), isNull);
        }

        await tester.pumpWidget(const SizedBox.shrink());
        ctrl.dispose();
      }
    },
  );

  testWidgets(
    'simulation_mode_events_and_step_buttons_are_visible_and_hittable_without_scrolling',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      final ctrl = WorkspaceController(startTicker: false);
      await pumpWorkspace(tester, ctrl, viewport);

      await tester.tap(find.text('Simulation'));
      await tester.pumpAndSettle();

      final fabRect = tester.getRect(find.byType(FloatingActionButton));
      final requiredControls = <(String, Finder)>[
        ('Step Back', find.byTooltip('Step Back')),
        ('Play', find.byTooltip('Play')),
        ('Step Forward', find.byTooltip('Step Forward')),
        ('Reset Simulation', find.byTooltip('Reset Simulation')),
        ('Playback Speed', find.text('1.0×')),
        ('Constant Delay', find.byTooltip('Constant Delay')),
        ('Events', find.text('Events')),
        ('Simple PDU', find.text('Simple PDU')),
      ];

      for (final (label, finder) in requiredControls) {
        expectInsideViewport(tester, finder, viewport, label: label);
        final rect = tester.getRect(finder);
        expect(
          rect.overlaps(fabRect),
          isFalse,
          reason: '$label $rect overlaps FAB $fabRect',
        );
      }

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'selected_device_action_pill_never_overlaps_fab_and_delete_button_is_visible',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final viewport in const [Size(360, 800), Size(800, 360)]) {
        final ctrl = WorkspaceController(startTicker: false);
        ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(180, 220));
        await pumpWorkspace(tester, ctrl, viewport);

        expect(
          find.byType(FloatingActionButton),
          findsNothing,
          reason: 'FAB must hide while a device is selected at $viewport',
        );

        final pillButtons = <(String, Finder)>[
          ('CLI', find.text('CLI')),
          ('Config', find.text('Config')),
          ('Tables', find.text('Tables')),
          ('Connect', find.text('Connect')),
          ('Delete Device', find.byTooltip('Delete Device')),
          ('Close', find.byTooltip('Close')),
        ];

        for (final (label, finder) in pillButtons) {
          expectInsideViewport(tester, finder, viewport, label: label);
        }

        // Dismissing the pill restores the + Devices FAB cleanly.
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(ctrl.selectedDeviceId, isNull);
        expect(find.byType(FloatingActionButton), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        ctrl.dispose();
      }
    },
  );

  testWidgets(
    'snackbar_uses_floating_behavior_and_never_overlaps_simulation_bar',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      final ctrl = WorkspaceController(startTicker: false);
      ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(180, 220));
      await pumpWorkspace(tester, ctrl, viewport);

      await tester.tap(find.byTooltip('Delete Device'));
      await tester.pumpAndSettle();

      final snackFinder = find.byType(SnackBar);
      final barFinder = find.byType(SimulationBar);
      final fabFinder = find.byType(FloatingActionButton);
      expect(snackFinder, findsOneWidget);
      expect(fabFinder, findsOneWidget);

      final snackWidget = tester.widget<SnackBar>(snackFinder);
      expect(snackWidget.behavior, SnackBarBehavior.floating);

      final snackRect = tester.getRect(snackFinder);
      final barRect = tester.getRect(barFinder);
      final fabRect = tester.getRect(fabFinder);
      expect(
        snackRect.overlaps(barRect),
        isFalse,
        reason: 'SnackBar $snackRect overlaps SimulationBar $barRect',
      );
      expect(
        snackRect.overlaps(fabRect),
        isFalse,
        reason: 'SnackBar $snackRect overlaps FAB $fabRect',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'landscape_appbar_is_compact_and_simulation_bar_fits_all_controls_full_width',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(800, 360);
      final ctrl = WorkspaceController(startTicker: false);
      await pumpWorkspace(tester, ctrl, viewport);

      final appBarRect = tester.getRect(find.byType(AppBar));
      expect(appBarRect.height, lessThanOrEqualTo(48.0));

      ctrl.setMode(SimMode.simulation);
      await tester.pumpAndSettle();

      final barRect = tester.getRect(find.byType(SimulationBar));
      final canvasRect = tester.getRect(find.byType(TopologyCanvas));
      expect(barRect.width, closeTo(viewport.width, 1.0));
      expect(canvasRect.height, greaterThanOrEqualTo(250.0));
      expect(
        tester.getRect(find.byType(FloatingActionButton)).overlaps(barRect),
        isFalse,
      );
      expectInsideViewport(tester, find.text('Events'), viewport, label: 'Events');
      expectInsideViewport(
        tester,
        find.byTooltip('Constant Delay'),
        viewport,
        label: 'Constant Delay',
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'scaled_accessibility_text_renders_without_overflow_in_portrait_and_landscape',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final viewport in const [Size(360, 800), Size(800, 360)]) {
        final emptyCtrl = WorkspaceController(startTicker: false);
        await pumpWorkspace(tester, emptyCtrl, viewport, textScale: 1.4);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        emptyCtrl.dispose();

        final ctrl = WorkspaceController(startTicker: false);
        ctrl.addDeviceFromTemplate('cisco', 'cisco_2960', const Offset(180, 220));
        await pumpWorkspace(tester, ctrl, viewport, textScale: 1.4);
        expect(tester.takeException(), isNull);

        ctrl.selectDevice(null);
        ctrl.setMode(SimMode.simulation);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        ctrl.dispose();
      }
    },
  );

  testWidgets(
    'component_drawer_respects_top_status_bar_safe_area',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      final ctrl = WorkspaceController(startTicker: false);
      await pumpWorkspace(
        tester,
        ctrl,
        viewport,
        padding: const EdgeInsets.only(top: 48, bottom: 24),
      );

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      final headerFinder = find.text('Add Device or Cable');
      expect(headerFinder, findsOneWidget);
      final headerRect = tester.getRect(headerFinder);
      expect(
        headerRect.top,
        greaterThanOrEqualTo(48.0),
        reason: 'Header $headerRect collides under 48dp Android status bar',
      );

      // 'Cables' filter chip must be immediately visible without horizontal scrolling.
      expectInsideViewport(
        tester,
        find.text('Cables'),
        viewport,
        label: 'Cables filter chip',
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'empty_workspace_shows_onboarding_cta_and_opens_starter_labs',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      final ctrl = WorkspaceController(startTicker: false);
      await pumpWorkspace(tester, ctrl, viewport);

      expect(find.text('Start a Network Lab'), findsOneWidget);
      expect(find.text('Browse Starter Labs'), findsOneWidget);
      expect(find.text('Add First Device'), findsOneWidget);

      await tester.tap(find.text('Browse Starter Labs'));
      await tester.pumpAndSettle();
      expect(find.text('Starter Labs'), findsOneWidget);
      expect(find.text('01 — Basic Switched LAN'), findsOneWidget);

      await tester.tap(find.byTooltip('Close Starter Labs'));
      await tester.pumpAndSettle();

      ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(160, 200));
      await tester.pumpAndSettle();

      expect(find.text('Start a Network Lab'), findsNothing);
      expect(find.text('Browse Starter Labs'), findsNothing);
      expect(find.text('Add First Device'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'new_lab_and_starter_labs_prompt_before_discarding_dirty_topology',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      final ctrl = WorkspaceController(startTicker: false);
      ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(160, 200));
      expect(ctrl.isDirty, isTrue);
      await pumpWorkspace(tester, ctrl, viewport);

      // New Lab shows Cancel/Discard confirmation and preserves devices on Cancel.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Lab'));
      await tester.pumpAndSettle();

      expect(find.text('Discard'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ctrl.topology.devices.length, 1);

      // Starter Labs also prompts before discarding a dirty topology.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Starter Labs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('01 — Basic Switched LAN'));
      await tester.pumpAndSettle();

      expect(find.text('Discard'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ctrl.topology.devices.length, 1);

      // Confirming Discard on New Lab clears the dirty topology cleanly.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Lab'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(ctrl.topology.devices, isEmpty);
      expect(ctrl.isDirty, isFalse);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'workspace_list_sheet_shows_devices_and_links',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      final ctrl = WorkspaceController(startTicker: false);
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(120, 180),
      );
      r0.config.interfaces['GigabitEthernet0/0']!
        ..ip = Ipv4Address.parse('10.1.1.1')
        ..mask = SubnetMask.parse('255.255.255.0')
        ..adminUp = true;
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(280, 180),
      );
      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.1.1.2')
        ..mask = SubnetMask.parse('255.255.255.0')
        ..adminUp = true;
      ctrl.connectPorts(
        PortRef(r0.id, 'GigabitEthernet0/0'),
        PortRef(pc0.id, 'FastEthernet0'),
        CableType.copperCross,
      );
      ctrl.selectDevice(null);

      await pumpWorkspace(tester, ctrl, viewport);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Workspace List'));
      await tester.pumpAndSettle();

      final sheetFinder = find.byType(WorkspaceListSheet);
      expect(sheetFinder, findsOneWidget);
      expect(find.text('Workspace List'), findsOneWidget);
      expect(
        find.descendant(of: sheetFinder, matching: find.text('Router0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetFinder, matching: find.text('PC0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetFinder, matching: find.textContaining('Cisco 1941')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetFinder, matching: find.textContaining('10.1.1.1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetFinder, matching: find.textContaining('10.1.1.2')),
        findsOneWidget,
      );

      await tester.tap(find.text('Links'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetFinder, matching: find.textContaining('Router0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetFinder, matching: find.textContaining('PC0')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheetFinder,
          matching: find.textContaining('Copper Cross-Over'),
        ),
        findsOneWidget,
      );

      // Tapping a device in Devices tab selects it and dismisses the sheet.
      await tester.tap(
        find.descendant(of: sheetFinder, matching: find.text('Devices')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: sheetFinder, matching: find.text('PC0')),
      );
      await tester.pumpAndSettle();

      expect(ctrl.selectedDeviceId, pc0.id);
      expect(find.byType(WorkspaceListSheet), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'theme_toggle_cycles_system_light_dark_and_appbar_title_fits_360dp',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(size: viewport),
          child: AndroidPacketTracerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // AppBar title is concise and does not truncate with ellipsis.
      expect(find.text('Packet Tracer Beta'), findsOneWidget);
      var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.system);

      // Cycle System -> Light -> Dark -> System via overflow menu.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theme: System'));
      await tester.pumpAndSettle();
      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.light);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theme: Light'));
      await tester.pumpAndSettle();
      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theme: Dark'));
      await tester.pumpAndSettle();
      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.system);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'scenario_dock_never_overlaps_simulation_bar_fab_or_action_pill_on_portrait_and_landscape',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final viewport in const [Size(360, 800), Size(800, 360)]) {
        final ctrl = WorkspaceController(startTicker: false);
        final pc0 = ctrl.addDeviceFromTemplate(
          'cisco',
          'generic_pc',
          const Offset(100, 180),
        );
        pc0.config.interfaces['FastEthernet0']!
          ..ip = Ipv4Address.parse('10.0.0.10')
          ..mask = SubnetMask.parse('255.255.255.0')
          ..adminUp = true;
        final srv0 = ctrl.addDeviceFromTemplate(
          'cisco',
          'generic_server',
          const Offset(260, 180),
        );
        srv0.config.interfaces['FastEthernet0']!
          ..ip = Ipv4Address.parse('10.0.0.20')
          ..mask = SubnetMask.parse('255.255.255.0')
          ..adminUp = true;
        ctrl.connectPorts(
          PortRef(pc0.id, 'FastEthernet0'),
          PortRef(srv0.id, 'FastEthernet0'),
          CableType.copperCross,
        );
        ctrl.selectDevice(null);

        // Send two PDUs (ICMP + TCP:80) so ScenarioDock renders with entries.
        expect(ctrl.triggerSimplePdu(pc0.id, srv0.id), isNull);
        expect(
          ctrl.triggerComplexPdu(
            srcId: pc0.id,
            dstId: srv0.id,
            protocol: ProtocolType.tcp,
            dstPort: 80,
          ),
          isNull,
        );
        ctrl.fastForward(4000);

        for (final mode in [SimMode.realtime, SimMode.simulation]) {
          ctrl.setMode(mode);
          await pumpWorkspace(tester, ctrl, viewport);

          final dockFinder = find.byType(ScenarioDock);
          final barFinder = find.byType(SimulationBar);
          final fabFinder = find.byType(FloatingActionButton);
          expect(dockFinder, findsOneWidget);
          expect(barFinder, findsOneWidget);
          expect(fabFinder, findsOneWidget);

          final dockRect = tester.getRect(dockFinder);
          final barRect = tester.getRect(barFinder);
          final fabRect = tester.getRect(fabFinder);

          expect(
            dockRect.overlaps(barRect),
            isFalse,
            reason: 'ScenarioDock $dockRect overlaps SimulationBar $barRect at $viewport $mode',
          );
          expect(
            dockRect.overlaps(fabRect),
            isFalse,
            reason: 'ScenarioDock $dockRect overlaps FAB $fabRect at $viewport $mode',
          );
          expect(
            fabRect.overlaps(barRect),
            isFalse,
            reason: 'FAB $fabRect overlaps SimulationBar $barRect at $viewport $mode',
          );
          expectInsideViewport(tester, dockFinder, viewport, label: 'ScenarioDock');
          expect(tester.takeException(), isNull);
        }

        // With a device selected, _DeviceActionPill hides FAB and must not overlap ScenarioDock.
        ctrl.selectDevice(pc0.id);
        await tester.pumpAndSettle();
        final dockRect = tester.getRect(find.byType(ScenarioDock));
        final desktopBtnRect = tester.getRect(find.text('Desktop'));
        expect(
          desktopBtnRect.overlaps(dockRect),
          isFalse,
          reason: 'DeviceActionPill Desktop $desktopBtnRect overlaps ScenarioDock $dockRect at $viewport',
        );
        expect(tester.takeException(), isNull);

        // Opening ComplexPduSheet via '+ Complex' creates a new UDP PDU cleanly.
        await tester.tap(find.text('+ Complex'));
        await tester.pumpAndSettle();
        expect(find.byType(ComplexPduSheet), findsOneWidget);
        expect(find.text('Create & Send PDU'), findsOneWidget);
        await tester.tap(find.byTooltip('Close Complex PDU'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Collapse & expand ScenarioDock, Fire PDU, and Delete PDU cleanly.
        await tester.tap(find.byTooltip('Collapse Scenario Dock'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Expand Scenario Dock'), findsOneWidget);
        await tester.tap(find.byTooltip('Expand Scenario Dock'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Fire PDU').first);
        await tester.pumpAndSettle();
        final pduCountBefore = ctrl.engine.simplePdus.length;
        await tester.tap(find.byTooltip('Delete PDU').first);
        await tester.pumpAndSettle();
        expect(ctrl.engine.simplePdus.length, pduCountBefore - 1);
        expect(tester.takeException(), isNull);

        // Verify 1.4x accessibility text scaling has zero overflow with ScenarioDock visible.
        await pumpWorkspace(tester, ctrl, viewport, textScale: 1.4);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        ctrl.dispose();
      }
    },
  );

  testWidgets(
    'pc_desktop_telnet_ssh_client_and_rs232_terminal_settings_work_cleanly',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      final ctrl = WorkspaceController(startTicker: false);
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(100, 180),
      );
      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.1.1.10')
        ..mask = SubnetMask.parse('255.255.255.0')
        ..adminUp = true;
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(260, 180),
      );
      r0.config
        ..hostname = 'R-SSH'
        ..domainName = 'lab.local'
        ..rsaKeyBits = 1024
        ..sshVersion = 2
        ..localUsers['admin'] = 'cisco123'
        ..vtyTransportInput = 'ssh'
        ..vtyLoginLocal = true;
      r0.config.interfaces['GigabitEthernet0/0']!
        ..ip = Ipv4Address.parse('10.1.1.1')
        ..mask = SubnetMask.parse('255.255.255.0')
        ..adminUp = true;

      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(r0.id, 'GigabitEthernet0/0'),
        CableType.copperCross,
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'RS232'),
        PortRef(r0.id, 'Console0'),
        CableType.console,
      );

      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0)),
        ),
      );
      await tester.pumpAndSettle();

      // Verify RS-232 9600-8-N-1 confirmation card in Terminal view.
      await tester.tap(find.text('Terminal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('9600'), findsWidgets);
      expect(find.textContaining('8 Data Bits'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to Desktop'));
      await tester.pumpAndSettle();

      // Open Telnet / SSH Client and connect via SSH to R-SSH.
      await tester.tap(find.text('Telnet / SSH Client'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('ssh_host_field')), '10.1.1.1');
      await tester.enterText(find.byKey(const ValueKey('ssh_user_field')), 'admin');
      await tester.enterText(find.byKey(const ValueKey('ssh_pass_field')), 'cisco123');
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('cli_input_field')), findsOneWidget);
      expect(find.textContaining('R-SSH'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'event_list_drawer_time_column_separates_three_digit_seconds_from_last_at',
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
        const Offset(100, 160),
      );
      final sw0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(260, 160),
      );
      ctrl.engine.tick(216000);
      ctrl.engine.recordFrameEvent(
        protocol: ProtocolType.icmp,
        lastDeviceId: r0.id,
        atDeviceId: sw0.id,
        ingressPortName: 'FastEthernet0/1',
      );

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

      final headerTimeRect = tester.getRect(find.text('Time'));
      final headerLastAtRect = tester.getRect(find.text('Last -> At'));
      expect(
        headerLastAtRect.left - headerTimeRect.right,
        greaterThanOrEqualTo(6.0),
        reason: 'Header Time and Last -> At need >= 6dp separation',
      );
      expect(
        headerLastAtRect.left - headerTimeRect.left,
        greaterThanOrEqualTo(58.0),
        reason: 'Time column should be at least 58dp wide',
      );

      final timeFinder = find.text('216.000');
      final routeFinder = find.text('Router0 -> Switch0');
      expect(timeFinder, findsOneWidget);
      expect(routeFinder, findsOneWidget);

      final timeRect = tester.getRect(timeFinder);
      final routeRect = tester.getRect(routeFinder);
      expect(
        timeRect.overlaps(routeRect),
        isFalse,
        reason: '216.000 $timeRect overlaps $routeRect',
      );
      expect(
        routeRect.left - timeRect.right,
        greaterThanOrEqualTo(6.0),
        reason: '216.000 $timeRect should have >= 6dp gap before $routeRect',
      );
      expect(
        routeRect.left - timeRect.left,
        greaterThanOrEqualTo(58.0),
        reason: 'Row Time column should be at least 58dp wide',
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'open_apt_json_prompts_before_discarding_dirty_topology',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;

      final ctrl = WorkspaceController(startTicker: false);
      ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(160, 200));
      expect(ctrl.isDirty, isTrue);
      final fakeStorage = _FakeLabStorageService();

      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceScreen(
            controller: ctrl,
            storageService: fakeStorage,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open .apt.json'));
      await tester.pumpAndSettle();

      // Must prompt before discarding dirty topology and not call picker yet.
      expect(find.text('Discard Unsaved Changes?'), findsOneWidget);
      expect(fakeStorage.pickAndImportCalls, 0);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fakeStorage.pickAndImportCalls, 0);
      expect(ctrl.topology.devices.length, 1);

      // Confirming Discard proceeds to invoke pickAndImportLab.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open .apt.json'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(fakeStorage.pickAndImportCalls, 1);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );

  testWidgets(
    'save_lab_dialog_invokes_saveWithPicker_and_respects_cancel',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const viewport = Size(360, 800);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;

      final ctrl = WorkspaceController(startTicker: false);
      ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(160, 200));
      final fakeStorage = _FakeLabStorageService();

      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceScreen(
            controller: ctrl,
            storageService: fakeStorage,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. User saves and SAF returns a destination path -> SnackBar shown.
      fakeStorage.nextSaveResult =
          '/storage/emulated/0/Download/Lab_Export.apt.json';
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save .apt.json'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(fakeStorage.saveWithPickerCalls, 1);
      expect(fakeStorage.exportToFileCalls, 0);
      expect(find.text('Saved Lab_Export.apt.json'), findsOneWidget);

      // Dismiss SnackBar before testing cancellation.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 2. User cancels SAF picker (returns null) -> no SnackBar shown.
      fakeStorage.nextSaveResult = null;
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save .apt.json'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(fakeStorage.saveWithPickerCalls, 2);
      expect(fakeStorage.exportToFileCalls, 0);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      ctrl.dispose();
    },
  );
}
