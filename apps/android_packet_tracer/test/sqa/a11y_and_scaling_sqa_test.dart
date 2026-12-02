import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/desktop/server_services_sheet.dart';
import 'package:android_packet_tracer/labs/starter_labs_sheet.dart';
import 'package:android_packet_tracer/main.dart';
import 'package:android_packet_tracer/sheets/component_drawer_sheet.dart';
import 'package:android_packet_tracer/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/sheets/device_tables_sheet.dart';
import 'package:android_packet_tracer/sheets/workspace_list_sheet.dart';
import 'package:android_packet_tracer/simulation/complex_pdu_sheet.dart';
import 'package:android_packet_tracer/simulation/event_list_drawer.dart';
import 'package:android_packet_tracer/simulation/pdu_inspector_sheet.dart';
import 'package:android_packet_tracer/simulation/scenario_dock.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/terminal/ios_terminal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  const seedColor = Color(0xFF0077B6);

  ThemeData buildTheme(Brightness brightness) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    ),
  );

  ({
    WorkspaceController emptyCtrl,
    WorkspaceController populatedCtrl,
    DeviceNode r0,
    DeviceNode sw0,
    DeviceNode pc0,
    DeviceNode srv0,
    FrameEvent sampleEvent,
  }) buildFixture() {
    final emptyCtrl = WorkspaceController(startTicker: false);
    final ctrl = WorkspaceController(startTicker: false);

    final r0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_1941',
      const Offset(120, 140),
    );
    r0.config.interfaces['GigabitEthernet0/0']!
      ..ip = Ipv4Address.parse('192.168.1.1')
      ..mask = SubnetMask.parse('255.255.255.0')
      ..adminUp = true;

    final sw0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_2960',
      const Offset(240, 140),
    );

    final pc0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'generic_pc',
      const Offset(360, 140),
    );
    pc0.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('192.168.1.10')
      ..mask = SubnetMask.parse('255.255.255.0')
      ..adminUp = true;
    pc0.config.host?.gateway = Ipv4Address.parse('192.168.1.1');

    final srv0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'generic_server',
      const Offset(480, 140),
    );
    srv0.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('192.168.1.20')
      ..mask = SubnetMask.parse('255.255.255.0')
      ..adminUp = true;
    srv0.config.services
      ?..dhcpEnabled = true
      ..dnsEnabled = true
      ..httpEnabled = true
      ..dnsRecords.add(
        DnsRecord(
          name: 'web.lab.local',
          type: DnsRecordType.a,
          value: '192.168.1.20',
        ),
      );
    srv0.config.dhcpPools.add(
      DhcpPoolConfig(
        name: 'lanPool',
        network: Ipv4Address.parse('192.168.1.0'),
        mask: SubnetMask.parse('255.255.255.0'),
        startIp: Ipv4Address.parse('192.168.1.100'),
        defaultRouter: Ipv4Address.parse('192.168.1.1'),
      ),
    );

    ctrl.connectPorts(
      PortRef(r0.id, 'GigabitEthernet0/0'),
      PortRef(sw0.id, 'GigabitEthernet0/1'),
      CableType.copperStraight,
    );
    ctrl.connectPorts(
      PortRef(pc0.id, 'FastEthernet0'),
      PortRef(sw0.id, 'FastEthernet0/1'),
      CableType.copperStraight,
    );
    ctrl.connectPorts(
      PortRef(srv0.id, 'FastEthernet0'),
      PortRef(sw0.id, 'FastEthernet0/2'),
      CableType.copperStraight,
    );
    ctrl.connectPorts(
      PortRef(pc0.id, 'RS232'),
      PortRef(r0.id, 'Console0'),
      CableType.console,
    );

    ctrl.triggerSimplePdu(pc0.id, srv0.id);
    ctrl.fastForward(4000);
    ctrl.engine.tick(216000);

    final sampleFrame = EthernetFrame(
      srcMac: MacAddress.forPort(pc0.id, 'FastEthernet0'),
      dstMac: MacAddress.forPort(srv0.id, 'FastEthernet0'),
      etherType: 0x0800,
      payload: Ipv4Packet(
        srcIp: Ipv4Address.parse('192.168.1.10'),
        dstIp: Ipv4Address.parse('192.168.1.20'),
        ttl: 128,
        protocol: 1,
        payload: const IcmpPacket(
          type: IcmpPacket.typeEchoRequest,
          identifier: 1,
          sequence: 1,
        ),
      ),
    );
    final sampleEvent = FrameEvent(
      id: 'sqa_ev_1',
      timestampMs: 216000,
      protocol: ProtocolType.icmp,
      lastDeviceId: sw0.id,
      atDeviceId: r0.id,
      ingressPortName: 'GigabitEthernet0/0',
      egressPortNames: const ['GigabitEthernet0/1'],
      inboundFrame: sampleFrame,
      outboundFrame: sampleFrame,
      inLayers: const [
        OsiLayerStep(
          layerNumber: 2,
          summary: 'Ethernet II Header',
          details: ['Frame received on GigabitEthernet0/0'],
          action: OsiAction.deEncapsulate,
        ),
        OsiLayerStep(
          layerNumber: 3,
          summary: 'IP Header Src: 192.168.1.10 -> Dst: 192.168.1.20',
          details: ['ICMP Echo Request inspected'],
          action: OsiAction.accept,
        ),
      ],
      outLayers: const [
        OsiLayerStep(
          layerNumber: 1,
          summary: 'Port GigabitEthernet0/1',
          details: ['Transmitting frame out GigabitEthernet0/1'],
          action: OsiAction.transmit,
        ),
      ],
    );

    ctrl.selectDevice(null);

    return (
      emptyCtrl: emptyCtrl,
      populatedCtrl: ctrl,
      r0: r0,
      sw0: sw0,
      pc0: pc0,
      srv0: srv0,
      sampleEvent: sampleEvent,
    );
  }

  Future<void> pumpScaledScreen(
    WidgetTester tester, {
    required Size size,
    required double textScale,
    required Brightness brightness,
    required Widget child,
    bool wrapInScaffold = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;

    final body = wrapInScaffold ? Scaffold(body: child) : child;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          theme: buildTheme(brightness),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          home: body,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'all_12_major_screens_render_without_overflow_across_1x_to_2x_light_and_dark_themes',
    (tester) async {
      final f = buildFixture();
      final capturedErrors = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        capturedErrors.add(details);
        previousOnError?.call(details);
      };

      addTearDown(() {
        FlutterError.onError = previousOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        f.emptyCtrl.dispose();
        f.populatedCtrl.dispose();
      });

      const scales = [1.0, 1.3, 1.5, 2.0];
      const brightnesses = [Brightness.light, Brightness.dark];
      const sizes = [Size(360, 800), Size(800, 360)];

      final screens = <({
        String name,
        bool wrapInScaffold,
        Widget Function(Size size) builder,
      })>[
        (
          name: 'WorkspaceScreen (empty onboarding)',
          wrapInScaffold: false,
          builder: (_) => WorkspaceScreen(controller: f.emptyCtrl),
        ),
        (
          name: 'WorkspaceScreen (populated + ScenarioDock + DeviceActionPill)',
          wrapInScaffold: false,
          builder: (_) {
            f.populatedCtrl.selectDevice(f.r0.id);
            f.populatedCtrl.setMode(SimMode.simulation);
            return WorkspaceScreen(controller: f.populatedCtrl);
          },
        ),
        (
          name: 'ComponentDrawerSheet',
          wrapInScaffold: true,
          builder: (_) => ComponentDrawerSheet(
            controller: f.populatedCtrl,
            onPicked: () {},
          ),
        ),
        (
          name: 'IosTerminalSheet',
          wrapInScaffold: true,
          builder: (s) => FractionallySizedBox(
            heightFactor: s.width >= 600 ? 0.98 : 0.88,
            child: IosTerminalSheet(
              controller: f.populatedCtrl,
              device: f.r0,
              autoFocus: false,
            ),
          ),
        ),
        (
          name: 'DeviceConfigSheet (Router)',
          wrapInScaffold: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.85,
            child: DeviceConfigSheet(
              controller: f.populatedCtrl,
              device: f.r0,
            ),
          ),
        ),
        (
          name: 'DeviceConfigSheet (Switch)',
          wrapInScaffold: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.85,
            child: DeviceConfigSheet(
              controller: f.populatedCtrl,
              device: f.sw0,
            ),
          ),
        ),
        (
          name: 'DeviceTablesSheet',
          wrapInScaffold: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.8,
            child: DeviceTablesSheet(
              controller: f.populatedCtrl,
              device: f.r0,
            ),
          ),
        ),
        (
          name: 'PcDesktopSheet',
          wrapInScaffold: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.85,
            child: PcDesktopSheet(
              controller: f.populatedCtrl,
              device: f.pc0,
            ),
          ),
        ),
        (
          name: 'ServerServicesSheet',
          wrapInScaffold: true,
          builder: (_) => ServerServicesSheet(
            controller: f.populatedCtrl,
            device: f.srv0,
          ),
        ),
        (
          name: 'EventListDrawer',
          wrapInScaffold: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.78,
            child: EventListDrawer(
              controller: f.populatedCtrl,
              onInspectEvent: (_) {},
            ),
          ),
        ),
        (
          name: 'PduInspectorSheet',
          wrapInScaffold: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.85,
            child: PduInspectorSheet(
              event: f.sampleEvent,
              topology: f.populatedCtrl.topology,
            ),
          ),
        ),
        (
          name: 'StarterLabsSheet',
          wrapInScaffold: true,
          builder: (_) => StarterLabsSheet(onSelectAsset: (_) {}),
        ),
        (
          name: 'ComplexPduSheet',
          wrapInScaffold: true,
          builder: (_) => ComplexPduSheet(controller: f.populatedCtrl),
        ),
        (
          name: 'WorkspaceListSheet',
          wrapInScaffold: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.78,
            child: WorkspaceListSheet(controller: f.populatedCtrl),
          ),
        ),
        (
          name: 'ScenarioDock',
          wrapInScaffold: true,
          builder: (_) => Align(
            alignment: Alignment.bottomCenter,
            child: ScenarioDock(
              controller: f.populatedCtrl,
              expanded: true,
              onToggleExpanded: () {},
              onOpenComplexPdu: () {},
            ),
          ),
        ),
      ];

      final failures = <String>[];

      for (final screen in screens) {
        for (final size in sizes) {
          for (final brightness in brightnesses) {
            for (final scale in scales) {
              capturedErrors.clear();
              await pumpScaledScreen(
                tester,
                size: size,
                textScale: scale,
                brightness: brightness,
                wrapInScaffold: screen.wrapInScaffold,
                child: screen.builder(size),
              );
              final pending = tester.takeException();
              if (pending != null || capturedErrors.isNotEmpty) {
                final msg = capturedErrors.isNotEmpty
                    ? capturedErrors.map((e) => e.toString()).join('\n')
                    : pending.toString();
                failures.add(
                  '${screen.name} @ ${size.width.toInt()}x${size.height.toInt()} '
                  '${brightness.name} ${scale}x:\n$msg',
                );
              }
            }
          }
        }
      }

      await tester.pumpWidget(const SizedBox.shrink());
      expect(
        failures,
        isEmpty,
        reason: 'Overflow/FlutterErrors found:\n${failures.join('\n---\n')}',
      );
    },
  );

  testWidgets(
    'pc_desktop_subviews_and_telnet_ssh_client_render_without_overflow_at_2x_scaling',
    (tester) async {
      final f = buildFixture();
      final capturedErrors = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        capturedErrors.add(details);
        previousOnError?.call(details);
      };

      addTearDown(() {
        FlutterError.onError = previousOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        f.emptyCtrl.dispose();
        f.populatedCtrl.dispose();
      });

      final failures = <String>[];
      const subviews = [
        'IP Configuration',
        'Command Prompt',
        'Web Browser',
        'Telnet / SSH Client',
        'Terminal',
      ];

      for (final size in const [Size(360, 800), Size(800, 360)]) {
        for (final brightness in Brightness.values) {
          for (final scale in const [1.0, 1.5, 2.0]) {
            for (final subview in subviews) {
              capturedErrors.clear();
              await pumpScaledScreen(
                tester,
                size: size,
                textScale: scale,
                brightness: brightness,
                child: FractionallySizedBox(
                  heightFactor: 0.85,
                  child: PcDesktopSheet(
                    controller: f.populatedCtrl,
                    device: f.pc0,
                  ),
                ),
              );

              await tester.ensureVisible(find.text(subview));
              await tester.tap(find.text(subview));
              await tester.pumpAndSettle();

              final pending = tester.takeException();
              if (pending != null || capturedErrors.isNotEmpty) {
                final msg = capturedErrors.isNotEmpty
                    ? capturedErrors.map((e) => e.toString()).join('\n')
                    : pending.toString();
                failures.add(
                  'PcDesktopSheet->$subview @ ${size.width.toInt()}x${size.height.toInt()} '
                  '${brightness.name} ${scale}x:\n$msg',
                );
              }
            }
          }
        }
      }

      await tester.pumpWidget(const SizedBox.shrink());
      expect(
        failures,
        isEmpty,
        reason: 'PcDesktop subview overflows:\n${failures.join('\n---\n')}',
      );
    },
  );

  testWidgets(
    'primary_workspace_and_component_drawer_buttons_meet_48dp_tap_target_and_semantics_guidelines',
    (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final f = buildFixture();

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        f.emptyCtrl.dispose();
        f.populatedCtrl.dispose();
      });

      try {
        // 1. Empty WorkspaceScreen (Light & Dark): onboarding CTAs, FAB, AppBar actions, SimulationBar
        for (final brightness in Brightness.values) {
          await pumpScaledScreen(
            tester,
            size: const Size(360, 800),
            textScale: 1.0,
            brightness: brightness,
            wrapInScaffold: false,
            child: WorkspaceScreen(controller: f.emptyCtrl),
          );

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

          for (final finder in [
            find.byType(FloatingActionButton),
            find.widgetWithText(FilledButton, 'Browse Starter Labs'),
            find.widgetWithText(FilledButton, 'Add First Device'),
            find.ancestor(
              of: find.byTooltip('Add Note'),
              matching: find.byType(IconButton),
            ),
            find.ancestor(
              of: find.byTooltip('Toggle Port Labels'),
              matching: find.byType(IconButton),
            ),
            find.ancestor(
              of: find.byTooltip('Power Cycle Devices'),
              matching: find.byType(IconButton),
            ),
            find.byType(PopupMenuButton<String>),
            find.widgetWithText(ActionChip, 'Simple PDU'),
            find.ancestor(
              of: find.text('+30s'),
              matching: find.byType(OutlinedButton),
            ),
          ]) {
            final rect = tester.getRect(finder);
            expect(
              rect.width,
              greaterThanOrEqualTo(48.0),
              reason: '$finder width ${rect.width} < 48dp in ${brightness.name}',
            );
            expect(
              rect.height,
              greaterThanOrEqualTo(48.0),
              reason: '$finder height ${rect.height} < 48dp in ${brightness.name}',
            );
          }
        }

        // 2. Populated WorkspaceScreen in Simulation Mode with ScenarioDock & selected device pill
        f.populatedCtrl.selectDevice(f.r0.id);
        f.populatedCtrl.setMode(SimMode.simulation);
        for (final brightness in Brightness.values) {
          await pumpScaledScreen(
            tester,
            size: const Size(360, 800),
            textScale: 1.0,
            brightness: brightness,
            wrapInScaffold: false,
            child: WorkspaceScreen(controller: f.populatedCtrl),
          );
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

          final eventsBtnRect = tester.getRect(
            find.ancestor(
              of: find.text('Events'),
              matching: find.byType(OutlinedButton),
            ),
          );
          expect(eventsBtnRect.height, greaterThanOrEqualTo(48.0));
        }

        // 3. ComponentDrawerSheet primary interactive controls >= 48dp & semantics
        for (final brightness in Brightness.values) {
          await pumpScaledScreen(
            tester,
            size: const Size(360, 800),
            textScale: 1.0,
            brightness: brightness,
            child: ComponentDrawerSheet(
              controller: f.populatedCtrl,
              onPicked: () {},
            ),
          );

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

          for (final cat in ['All', 'Cables', 'Routers', 'Switches']) {
            final chipRect = tester.getRect(find.widgetWithText(ChoiceChip, cat));
            expect(
              chipRect.height,
              greaterThanOrEqualTo(48.0),
              reason: 'ChoiceChip $cat height ${chipRect.height} < 48dp',
            );
          }
          final searchRect = tester.getRect(find.byType(TextField));
          expect(searchRect.height, greaterThanOrEqualTo(48.0));
          final firstTileRect = tester.getRect(find.byType(ListTile).first);
          expect(firstTileRect.height, greaterThanOrEqualTo(48.0));
        }

        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'all_remaining_sheets_meet_labeled_tap_target_and_contrast_guidelines',
    (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final f = buildFixture();

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        f.emptyCtrl.dispose();
        f.populatedCtrl.dispose();
      });

      try {
        final sheets = <({String name, Widget widget, bool checkContrast})>[
          (
            name: 'IosTerminalSheet',
            widget: IosTerminalSheet(
              controller: f.populatedCtrl,
              device: f.r0,
              autoFocus: false,
            ),
            checkContrast: true,
          ),
          (
            name: 'DeviceConfigSheet',
            widget: DeviceConfigSheet(controller: f.populatedCtrl, device: f.r0),
            checkContrast: true,
          ),
          (
            name: 'DeviceTablesSheet',
            widget: DeviceTablesSheet(controller: f.populatedCtrl, device: f.r0),
            checkContrast: true,
          ),
          (
            name: 'PcDesktopSheet',
            widget: PcDesktopSheet(controller: f.populatedCtrl, device: f.pc0),
            checkContrast: true,
          ),
          (
            name: 'ServerServicesSheet',
            widget: ServerServicesSheet(
              controller: f.populatedCtrl,
              device: f.srv0,
            ),
            checkContrast: true,
          ),
          (
            name: 'EventListDrawer',
            widget: EventListDrawer(
              controller: f.populatedCtrl,
              onInspectEvent: (_) {},
            ),
            checkContrast: true,
          ),
          (
            name: 'PduInspectorSheet',
            widget: PduInspectorSheet(
              event: f.sampleEvent,
              topology: f.populatedCtrl.topology,
            ),
            checkContrast: true,
          ),
          (
            name: 'StarterLabsSheet',
            widget: StarterLabsSheet(onSelectAsset: (_) {}),
            checkContrast: true,
          ),
          (
            name: 'ComplexPduSheet',
            widget: ComplexPduSheet(controller: f.populatedCtrl),
            checkContrast: true,
          ),
          (
            name: 'WorkspaceListSheet',
            widget: WorkspaceListSheet(controller: f.populatedCtrl),
            checkContrast: true,
          ),
        ];

        for (final sheet in sheets) {
          for (final brightness in Brightness.values) {
            await pumpScaledScreen(
              tester,
              size: const Size(360, 800),
              textScale: 1.0,
              brightness: brightness,
              child: sheet.widget,
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
              reason: '${sheet.name} (${brightness.name}) labeledTapTarget',
            );
            if (sheet.checkContrast) {
              await expectLater(
                tester,
                meetsGuideline(textContrastGuideline),
                reason: '${sheet.name} (${brightness.name}) textContrast',
              );
            }
          }
        }

        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        handle.dispose();
      }
    },
  );
}
