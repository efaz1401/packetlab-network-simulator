import 'package:android_packet_tracer/desktop/pc_desktop_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'PC Web Browser resolves DNS and renders Server-PT HTTP page',
    (tester) async {
      final ctrl = WorkspaceController();
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(100, 100),
      );
      final srv0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_server',
        const Offset(300, 100),
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(srv0.id, 'FastEthernet0'),
        CableType.autoChoose,
      );
      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.2')
        ..mask = SubnetMask.fromPrefixLength(24);
      pc0.config.host!.dns = Ipv4Address.parse('10.0.0.5');
      srv0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.5')
        ..mask = SubnetMask.fromPrefixLength(24);
      srv0.config.services!
        ..dnsEnabled = true
        ..httpEnabled = true
        ..dnsRecords.add(
          DnsRecord(
            name: 'site.local',
            type: DnsRecordType.a,
            value: '10.0.0.5',
          ),
        )
        ..httpPages['/index.html'] = '<h1>Hello Android PT</h1>';
      ctrl.topology.recomputeLinkStates();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0)),
        ),
      );
      await tester.tap(find.text('Web Browser'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('browser_url_field')),
        'http://site.local/index.html',
      );
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hello Android PT'), findsOneWidget);
      ctrl.dispose();
    },
  );

  testWidgets(
    'web_browser_updates_reactively_in_simulation_mode_and_host_prompt_marks_dirty',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(100, 100),
      );
      final srv0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_server',
        const Offset(300, 100),
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(srv0.id, 'FastEthernet0'),
        CableType.autoChoose,
      );
      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.2')
        ..mask = SubnetMask.fromPrefixLength(24);
      pc0.config.host!.dns = Ipv4Address.parse('10.0.0.5');
      srv0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.5')
        ..mask = SubnetMask.fromPrefixLength(24);
      srv0.config.services!
        ..dnsEnabled = true
        ..httpEnabled = true
        ..dnsRecords.add(
          DnsRecord(
            name: 'web.lab.local',
            type: DnsRecordType.a,
            value: '10.0.0.5',
          ),
        )
        ..httpPages['/index.html'] = '<h1>Reactive Sim Page</h1>';
      ctrl.topology.recomputeLinkStates();

      // Server desktop displays all 5 tiles including Terminal.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: srv0)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('IP Configuration'), findsOneWidget);
      expect(find.text('Command Prompt'), findsOneWidget);
      expect(find.text('Web Browser'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Services'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Terminal'), findsOneWidget);
      expect(find.text('Services'), findsOneWidget);

      // Command Prompt submission marks controller dirty.
      ctrl.setMode(SimMode.simulation);
      ctrl.markClean();
      expect(ctrl.isDirty, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Command Prompt'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('host_cmd_field')),
        'ipconfig',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(ctrl.isDirty, isTrue);

      // Web Browser updates reactively in Simulation Mode as steps advance.
      await tester.tap(find.byTooltip('Back to Desktop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Web Browser'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('browser_url_field')),
        'http://web.lab.local/index.html',
      );
      await tester.tap(find.text('Go'));
      await tester.pump();
      expect(find.text('Waiting for HTTP response...'), findsOneWidget);

      for (var i = 0; i < 40; i++) {
        ctrl.stepForward();
        await tester.pump();
        if (find.textContaining('Reactive Sim Page').evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.textContaining('Reactive Sim Page'), findsOneWidget);
    },
  );

  testWidgets(
    'pc_ip_config_displays_ip_conflict_warning_and_catches_overload_in_dhcp_and_browser',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);
      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(100, 100),
      );
      final hub0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_hub',
        const Offset(250, 100),
      );
      final hub1 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_hub',
        const Offset(400, 100),
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(hub0.id, 'FastEthernet0'),
        CableType.copperStraight,
      );
      ctrl.connectPorts(
        PortRef(hub0.id, 'FastEthernet1'),
        PortRef(hub1.id, 'FastEthernet0'),
        CableType.copperCross,
      );
      ctrl.connectPorts(
        PortRef(hub0.id, 'FastEthernet2'),
        PortRef(hub1.id, 'FastEthernet1'),
        CableType.copperCross,
      );
      pc0.runtime.ipConflictWarning =
          'IP address conflict detected for 192.168.1.10 (other MAC 0000.1111.2222)';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PcDesktopSheet(controller: ctrl, device: pc0)),
        ),
      );
      await tester.pumpAndSettle();

      // IP Configuration displays ipConflictWarning strip when non-null.
      await tester.tap(find.text('IP Configuration'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('IP address conflict detected for 192.168.1.10'),
        findsOneWidget,
      );

      // Triggering DHCP on a broadcast-storm loop catches SimulationOverloadException.
      await tester.tap(find.text('DHCP'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'Simulation paused due to high traffic (possible broadcast storm).',
        ),
        findsOneWidget,
      );

      // Web Browser Go on a broadcast-storm loop also catches SimulationOverloadException.
      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.2')
        ..mask = SubnetMask.fromPrefixLength(24);
      ctrl.topology.recomputeLinkStates();
      await tester.tap(find.byTooltip('Back to Desktop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Web Browser'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('browser_url_field')),
        'http://10.0.0.99/index.html',
      );
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'Simulation paused due to high traffic (possible broadcast storm).',
        ),
        findsOneWidget,
      );
    },
  );
}
