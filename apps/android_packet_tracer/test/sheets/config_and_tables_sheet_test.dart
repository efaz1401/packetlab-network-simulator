import 'package:android_packet_tracer/sheets/device_config_sheet.dart';
import 'package:android_packet_tracer/sheets/device_tables_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'gui_config_sheet_logs_and_applies_equivalent_ios_commands',
    (tester) async {
      final ctrl = WorkspaceController();
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: r0)),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('config_hostname_field')),
        'EdgeR1',
      );
      await tester.tap(find.text('Apply Hostname'));
      await tester.pumpAndSettle();
      expect(r0.config.hostname, 'EdgeR1');
      expect(find.textContaining('hostname EdgeR1'), findsOneWidget);

      final r1 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(260, 100),
      );
      ctrl.connectPorts(
        PortRef(r0.id, 'GigabitEthernet0/0'),
        PortRef(r1.id, 'GigabitEthernet0/0'),
        CableType.copperCross,
      );
      for (final cmd in [
        'en',
        'conf t',
        'int g0/0',
        'ip add 10.0.0.1 255.255.255.252',
        'no shut',
        'router ospf 1',
        'router-id 1.1.1.1',
        'network 10.0.0.0 0.0.0.3 area 0',
        'end',
      ]) {
        ctrl.terminalFor(r0.id).executeLine(cmd);
      }
      for (final cmd in [
        'en',
        'conf t',
        'int g0/0',
        'ip add 10.0.0.2 255.255.255.252',
        'no shut',
        'int g0/1',
        'ip add 192.168.50.1 255.255.255.0',
        'no shut',
        'router ospf 1',
        'router-id 2.2.2.2',
        'network 10.0.0.0 0.0.0.3 area 0',
        'network 192.168.50.0 0.0.0.255 area 0',
        'end',
      ]) {
        ctrl.terminalFor(r1.id).executeLine(cmd);
      }
      ctrl.fastForward(25000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceTablesSheet(controller: ctrl, device: r0)),
        ),
      );
      expect(find.text('ARP'), findsOneWidget);
      expect(find.text('Routing'), findsOneWidget);
      expect(find.text('OSPF'), findsOneWidget);

      await tester.tap(find.text('Routing'));
      await tester.pumpAndSettle();
      expect(find.text('O'), findsOneWidget);
      expect(find.text('192.168.50.0/24'), findsOneWidget);

      await tester.tap(find.text('OSPF'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2.2.2.2'), findsOneWidget);
      ctrl.dispose();
    },
  );

  testWidgets(
    'catalyst_2960_tables_sheet_omits_routing_opens_on_mac_table_and_uses_tab_alignment_start',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final sw0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(100, 100),
      );
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceTablesSheet(controller: ctrl, device: sw0)),
        ),
      );
      await tester.pumpAndSettle();

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.tabAlignment, TabAlignment.start);
      expect(find.text('Routing'), findsNothing);
      expect(find.text('OSPF'), findsNothing);

      final tabTexts = tabBar.tabs
          .map((t) => (t as Tab).text)
          .toList();
      expect(tabTexts, ['MAC Table', 'STP', 'VLANs', 'CDP', 'ARP']);
      expect(find.text('MAC address table is empty.'), findsOneWidget);

      // Catalyst 3560 includes full L3 + L2 tabs; PC omits switch/OSPF/CDP tabs.
      final sw3560 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_3560',
        const Offset(260, 100),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DeviceTablesSheet(controller: ctrl, device: sw3560),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l3Tabs = tester
          .widget<TabBar>(find.byType(TabBar))
          .tabs
          .map((t) => (t as Tab).text)
          .toList();
      expect(l3Tabs, [
        'Routing',
        'MAC Table',
        'VLANs',
        'STP',
        'ARP',
        'OSPF',
        'CDP',
        'NAT',
      ]);

      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(420, 100),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceTablesSheet(controller: ctrl, device: pc0)),
        ),
      );
      await tester.pumpAndSettle();
      final pcTabs = tester
          .widget<TabBar>(find.byType(TabBar))
          .tabs
          .map((t) => (t as Tab).text)
          .toList();
      expect(pcTabs, ['ARP', 'Routing']);
    },
  );

  testWidgets(
    'catalyst_2960_config_sheet_supports_access_trunk_vlans_and_vlan_chips_with_delete',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final sw0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(100, 100),
      );
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ctrl.dispose();
      });
      tester.view.physicalSize = const Size(412, 860);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 860),
            padding: EdgeInsets.only(bottom: 24),
          ),
          child: MaterialApp(
            home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: sw0)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Physical L2 switchport must not display IPv4 Address fields.
      expect(find.text('IPv4 Address'), findsNothing);
      expect(find.text('Routed Port (no switchport)'), findsNothing);

      // Existing default VLAN 1 chip is visible and cannot be deleted.
      final vlan1Chip = find.widgetWithText(Chip, 'VLAN 1 (default)');
      await tester.scrollUntilVisible(
        vlan1Chip,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(vlan1Chip, findsOneWidget);
      expect(
        find.descendant(of: vlan1Chip, matching: find.byIcon(Icons.cancel)),
        findsNothing,
      );

      // Create VLAN 10 SALES via VLAN Database controls.
      await tester.enterText(find.widgetWithText(TextField, 'ID'), '10');
      await tester.enterText(
        find.widgetWithText(TextField, 'VLAN Name'),
        'SALES',
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      final vlan10Chip = find.widgetWithText(Chip, 'VLAN 10 (SALES)');
      expect(vlan10Chip, findsOneWidget);
      expect(
        find.descendant(of: vlan10Chip, matching: find.byIcon(Icons.cancel)),
        findsOneWidget,
      );

      // Switch port to Access mode and assign Access VLAN 10.
      await tester.scrollUntilVisible(
        find.text('Access'),
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Access'));
      await tester.pumpAndSettle();

      expect(find.text('Access VLAN'), findsOneWidget);
      await tester.tap(find.widgetWithText(DropdownButtonFormField<int>, 'Access VLAN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('VLAN 10 (SALES)').last);
      await tester.pumpAndSettle();

      expect(sw0.config.interfaces['FastEthernet0/1']!.accessVlan, 10);
      expect(find.textContaining('switchport access vlan 10'), findsOneWidget);

      // Switch port to Trunk mode -> Native VLAN dropdown + Allowed VLANs summary.
      await tester.tap(find.text('Trunk'));
      await tester.pumpAndSettle();
      expect(find.text('Native VLAN'), findsOneWidget);
      expect(find.textContaining('Allowed VLANs:'), findsOneWidget);

      await tester.tap(find.widgetWithText(DropdownButtonFormField<int>, 'Native VLAN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('VLAN 10 (SALES)').last);
      await tester.pumpAndSettle();
      expect(sw0.config.interfaces['FastEthernet0/1']!.nativeVlan, 10);
      expect(
        find.textContaining('switchport trunk native vlan 10'),
        findsOneWidget,
      );

      // Delete VLAN 10 using chip delete button -> dispatches `no vlan 10`.
      final deleteVlan10 = find.descendant(
        of: vlan10Chip,
        matching: find.byIcon(Icons.cancel),
      );
      await tester.scrollUntilVisible(
        deleteVlan10,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(deleteVlan10);
      await tester.pumpAndSettle();
      await tester.tap(deleteVlan10);
      await tester.pumpAndSettle();
      expect(sw0.config.vlans.containsKey(10), isFalse);
      expect(find.textContaining('no vlan 10'), findsOneWidget);

      // Bottom dark Equivalent IOS Commands container fills down to bottom inset.
      final footerContainer = find.ancestor(
        of: find.text('Equivalent IOS Commands'),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.color == const Color(0xFF0D1117),
        ),
      );
      expect(tester.getRect(footerContainer).bottom, closeTo(860.0, 0.5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'catalyst_3560_config_sheet_toggles_routed_port_and_gates_ipv4_fields',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final sw3560 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_3560',
        const Offset(100, 100),
      );
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DeviceConfigSheet(controller: ctrl, device: sw3560),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Routed Port (no switchport)'), findsOneWidget);
      expect(find.text('IPv4 Address'), findsNothing);
      expect(find.text('Access'), findsOneWidget);

      await tester.tap(find.text('Routed Port (no switchport)'));
      await tester.pumpAndSettle();

      expect(sw3560.config.interfaces['FastEthernet0/1']!.isRoutedPort, isTrue);
      expect(find.textContaining('no switchport'), findsAtLeastNWidgets(1));
      expect(find.text('IPv4 Address'), findsOneWidget);
      expect(find.text('Subnet Mask'), findsOneWidget);
      expect(find.text('Access'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'IPv4 Address'),
        '10.10.1.1',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Subnet Mask'),
        '255.255.255.0',
      );
      await tester.tap(find.text('Apply IP'));
      await tester.pumpAndSettle();

      expect(
        sw3560.config.interfaces['FastEthernet0/1']!.ip,
        Ipv4Address.parse('10.10.1.1'),
      );
    },
  );

  testWidgets(
    'catalyst_3560_loopback_interface_shows_ipv4_fields_and_hides_switchport_controls',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final sw3560 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_3560',
        const Offset(100, 100),
      );
      ctrl.terminalFor(sw3560.id).pasteLines('en\nconf t\nint lo0\nend');
      expect(sw3560.config.interfaces.containsKey('Loopback0'), isTrue);
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DeviceConfigSheet(controller: ctrl, device: sw3560),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      final lo0Item = find.text('Loopback0');
      await tester.scrollUntilVisible(
        lo0Item,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(lo0Item.last);
      await tester.pumpAndSettle();

      expect(find.text('Routed Port (no switchport)'), findsNothing);
      expect(find.text('Access'), findsNothing);
      expect(find.text('Trunk'), findsNothing);
      expect(find.text('PortFast'), findsNothing);
      expect(find.text('IPv4 Address'), findsOneWidget);
      expect(find.text('Subnet Mask'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'IPv4 Address'),
        '1.1.1.1',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Subnet Mask'),
        '255.255.255.255',
      );
      await tester.tap(find.text('Apply IP'));
      await tester.pumpAndSettle();

      expect(
        sw3560.config.interfaces['Loopback0']!.ip,
        Ipv4Address.parse('1.1.1.1'),
      );
    },
  );

  testWidgets(
    'quick_config_succeeds_even_when_console_line_password_is_enabled',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      addTearDown(ctrl.dispose);

      final session = ctrl.terminalFor(r0.id);
      for (final cmd in [
        'en',
        'conf t',
        'line con 0',
        'password cisco',
        'login',
        'end',
      ]) {
        session.executeLine(cmd);
      }
      session.reset();
      expect(session.isAwaitingPassword, isTrue);
      expect(session.prompt, 'Password: ');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: r0)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('config_hostname_field')),
        'R-LOCKED',
      );
      await tester.tap(find.text('Apply Hostname'));
      await tester.pumpAndSettle();
      expect(r0.config.hostname, 'R-LOCKED');

      // Also verify _dispatchExec works when terminal is locked at console Password:.
      session.reset();
      expect(session.isAwaitingPassword, isTrue);
      await tester.tap(find.text('Save NVRAM'));
      await tester.pumpAndSettle();
      expect(r0.startupConfig?.hostname, 'R-LOCKED');
    },
  );

  testWidgets(
    'nat_config_round_trips_through_apt_json_and_router_tables_sheet_displays_nat_tab',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);

      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(60, 120),
      );
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(220, 120),
      );
      final srv0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_server',
        const Offset(380, 120),
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(r0.id, 'GigabitEthernet0/0'),
        CableType.copperCross,
      );
      ctrl.connectPorts(
        PortRef(r0.id, 'GigabitEthernet0/1'),
        PortRef(srv0.id, 'FastEthernet0'),
        CableType.copperCross,
      );

      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('192.168.1.10')
        ..mask = SubnetMask.fromPrefixLength(24)
        ..adminUp = true;
      pc0.config.host = HostIpConfig(gateway: Ipv4Address.parse('192.168.1.1'));

      srv0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('203.0.113.10')
        ..mask = SubnetMask.fromPrefixLength(24)
        ..adminUp = true;
      srv0.config.host = HostIpConfig();
      ctrl.topology.recomputeLinkStates();

      final r0Term = ctrl.terminalFor(r0.id);
      for (final cmd in [
        'en',
        'conf t',
        'int g0/0',
        'ip add 192.168.1.1 255.255.255.0',
        'ip nat inside',
        'no shut',
        'exit',
        'int g0/1',
        'ip add 203.0.113.1 255.255.255.0',
        'ip nat outside',
        'no shut',
        'exit',
        'access-list 1 permit 192.168.1.0 0.0.0.255',
        'ip nat inside source static 192.168.1.50 203.0.113.50',
        'ip nat inside source list 1 interface g0/1 overload',
        'end',
      ]) {
        r0Term.executeLine(cmd);
      }

      // Trigger PAT translation via ping from pc0 to srv0.
      final ping = ctrl.engine.startPing(
        pc0.id,
        Ipv4Address.parse('203.0.113.10'),
        count: 3,
      );
      ctrl.engine.runUntil(() => ping.isDone);
      expect(ping.result.received, greaterThanOrEqualTo(2));

      // Verify .apt.json round-trip preserves NAT roles, static NAT, and PAT overload rules.
      final encoded = AptJsonSerializer.encode(
        AptDocument(title: 'NAT Sheet Lab', topology: ctrl.topology),
      );
      final decoded = AptJsonSerializer.decode(
        encoded,
        deviceFactory: (m) => ctrl.registry.byId(m['vendorId']! as String)!.instantiate(
          m['modelId']! as String,
          id: m['id']! as String,
          displayName: (m['displayName'] as String?) ?? (m['id']! as String),
          x: ((m['x'] as num?) ?? 0).toDouble(),
          y: ((m['y'] as num?) ?? 0).toDouble(),
        ),
      );
      final decodedR0 = decoded.topology.devices[r0.id]!;
      expect(decodedR0.config.interfaces['GigabitEthernet0/0']?.natRole, NatRole.inside);
      expect(decodedR0.config.interfaces['GigabitEthernet0/1']?.natRole, NatRole.outside);
      expect(decodedR0.config.staticNatRules, hasLength(1));
      expect(decodedR0.config.patRules, hasLength(1));

      // Verify Router DeviceTablesSheet exposes NAT tab with static + live PAT entries.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceTablesSheet(controller: ctrl, device: r0)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NAT'), findsOneWidget);
      await tester.tap(find.text('NAT'));
      await tester.pumpAndSettle();

      expect(find.textContaining('192.168.1.50'), findsAtLeastNWidgets(1));
      expect(find.textContaining('203.0.113.50'), findsAtLeastNWidgets(1));
      expect(find.textContaining('192.168.1.10:'), findsAtLeastNWidgets(1));
      expect(find.textContaining('203.0.113.1:'), findsAtLeastNWidgets(1));
      expect(find.textContaining('Hits:'), findsOneWidget);
    },
  );

  testWidgets(
    'device_config_sheet_resets_interface_dropdown_when_reused_across_devices',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);

      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(100, 100),
      );
      final sw0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(260, 100),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: r0)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Router0 — Quick Config'), findsOneWidget);
      expect(find.text('GigabitEthernet0/0'), findsOneWidget);
      expect(
        find.byKey(ValueKey('iface_${r0.id}')),
        findsOneWidget,
      );

      // Change dropdown selection to Serial0/0/0 before swapping to a switch.
      await tester.tap(find.byKey(ValueKey('iface_${r0.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Serial0/0/0').last);
      await tester.pumpAndSettle();
      expect(find.text('Serial0/0/0'), findsOneWidget);

      // Update the exact same DeviceConfigSheet slot from Router0 -> Switch0.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeviceConfigSheet(controller: ctrl, device: sw0)),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Switch0 — Quick Config'), findsOneWidget);
      expect(find.text('FastEthernet0/1'), findsOneWidget);
      expect(
        find.byKey(ValueKey('iface_${sw0.id}')),
        findsOneWidget,
      );
    },
  );
}
