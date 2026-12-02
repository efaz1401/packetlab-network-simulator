import 'package:android_packet_tracer/canvas/topology_canvas.dart';
import 'package:android_packet_tracer/main.dart';
import 'package:android_packet_tracer/simulation/simulation_bar.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  testWidgets(
    'idle_rebuild_budget_empty_workspace_has_at_most_one_scaffold_build_over_1000ms',
    (tester) async {
      final ctrl = WorkspaceController(startTicker: true);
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

      final seenScaffolds = Set<Scaffold>.identity()
        ..add(tester.widget<Scaffold>(find.byType(Scaffold)));
      final initialCanvas = tester.widget<TopologyCanvas>(
        find.byType(TopologyCanvas),
      );
      final initialBar = tester.widget<SimulationBar>(
        find.byType(SimulationBar),
      );

      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        seenScaffolds.add(tester.widget<Scaffold>(find.byType(Scaffold)));
      }

      expect(
        seenScaffolds.length,
        lessThanOrEqualTo(1),
        reason: 'Expected <= 1 full-scaffold build over 1,000ms of idle ticks',
      );
      expect(notifications, 0);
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
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      disposed = true;
      ctrl.dispose();
    },
  );

  test(
    'fifty_device_multi_protocol_stress_benchmark_runs_under_500ms',
    () {
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);

      // 2 OSPF routers
      final r0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(300, 120),
      );
      r0.config.interfaces['Serial0/0/0']!
        ..ip = Ipv4Address.parse('10.0.12.1')
        ..mask = SubnetMask.parse('255.255.255.252')
        ..clockRate = 64000
        ..adminUp = true;
      r0.config.interfaces['GigabitEthernet0/0']!
        ..ip = Ipv4Address.parse('192.168.10.1')
        ..mask = SubnetMask.parse('255.255.255.0')
        ..adminUp = true;
      r0.config.ospf = OspfConfig(
        processId: 1,
        routerId: Ipv4Address.parse('1.1.1.1'),
        networks: [
          OspfNetworkStatement(
            network: Ipv4Address.parse('10.0.12.0'),
            wildcard: Ipv4Address.parse('0.0.0.3'),
            area: 0,
          ),
          OspfNetworkStatement(
            network: Ipv4Address.parse('192.168.10.0'),
            wildcard: Ipv4Address.parse('0.0.0.255'),
            area: 0,
          ),
        ],
      );

      final r1 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_1941',
        const Offset(600, 120),
      );
      r1.config.interfaces['Serial0/0/0']!
        ..ip = Ipv4Address.parse('10.0.12.2')
        ..mask = SubnetMask.parse('255.255.255.252')
        ..adminUp = true;
      r1.config.interfaces['GigabitEthernet0/0']!
        ..ip = Ipv4Address.parse('192.168.20.1')
        ..mask = SubnetMask.parse('255.255.255.0')
        ..adminUp = true;
      r1.config.ospf = OspfConfig(
        processId: 1,
        routerId: Ipv4Address.parse('2.2.2.2'),
        networks: [
          OspfNetworkStatement(
            network: Ipv4Address.parse('10.0.12.0'),
            wildcard: Ipv4Address.parse('0.0.0.3'),
            area: 0,
          ),
          OspfNetworkStatement(
            network: Ipv4Address.parse('192.168.20.0'),
            wildcard: Ipv4Address.parse('0.0.0.255'),
            area: 0,
          ),
        ],
      );

      ctrl.connectPorts(
        PortRef(r0.id, 'Serial0/0/0'),
        PortRef(r1.id, 'Serial0/0/0'),
        CableType.serialDce,
      );

      // 2 STP switches
      final sw0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(300, 260),
      );
      final sw1 = ctrl.addDeviceFromTemplate(
        'cisco',
        'cisco_2960',
        const Offset(600, 260),
      );

      ctrl.connectPorts(
        PortRef(r0.id, 'GigabitEthernet0/0'),
        PortRef(sw0.id, 'GigabitEthernet0/1'),
        CableType.copperStraight,
      );
      ctrl.connectPorts(
        PortRef(r1.id, 'GigabitEthernet0/0'),
        PortRef(sw1.id, 'GigabitEthernet0/1'),
        CableType.copperStraight,
      );
      sw0.config.interfaces['GigabitEthernet0/1']!.portFast = true;
      sw1.config.interfaces['GigabitEthernet0/1']!.portFast = true;
      ctrl.topology.recomputeLinkStates();

      // 46 PCs wired across sw0 and sw1 access ports (23 each)
      final lan10Pcs = <DeviceNode>[];
      final lan20Pcs = <DeviceNode>[];
      for (var i = 0; i < 23; i++) {
        final pcA = ctrl.addDeviceFromTemplate(
          'cisco',
          'generic_pc',
          Offset(60.0 + (i % 6) * 80, 400.0 + (i ~/ 6) * 80),
        );
        pcA.config.interfaces['FastEthernet0']!
          ..ip = Ipv4Address.parse('192.168.10.${11 + i}')
          ..mask = SubnetMask.parse('255.255.255.0')
          ..adminUp = true;
        pcA.config.host?.gateway = Ipv4Address.parse('192.168.10.1');
        final portA = 'FastEthernet0/${i + 1}';
        sw0.config.interfaces[portA]!.portFast = true;
        ctrl.connectPorts(
          PortRef(pcA.id, 'FastEthernet0'),
          PortRef(sw0.id, portA),
          CableType.copperStraight,
        );
        lan10Pcs.add(pcA);

        final pcB = ctrl.addDeviceFromTemplate(
          'cisco',
          'generic_pc',
          Offset(560.0 + (i % 6) * 80, 400.0 + (i ~/ 6) * 80),
        );
        pcB.config.interfaces['FastEthernet0']!
          ..ip = Ipv4Address.parse('192.168.20.${11 + i}')
          ..mask = SubnetMask.parse('255.255.255.0')
          ..adminUp = true;
        pcB.config.host?.gateway = Ipv4Address.parse('192.168.20.1');
        final portB = 'FastEthernet0/${i + 1}';
        sw1.config.interfaces[portB]!.portFast = true;
        ctrl.connectPorts(
          PortRef(pcB.id, 'FastEthernet0'),
          PortRef(sw1.id, portB),
          CableType.copperStraight,
        );
        lan20Pcs.add(pcB);
      }

      expect(ctrl.topology.devices.length, 50);

      final stopwatch = Stopwatch()..start();
      for (var t = 0; t < 100; t++) {
        ctrl.engine.tick(50);
      }

      final ping = ctrl.engine.startPing(
        lan10Pcs.first.id,
        Ipv4Address.parse('192.168.20.11'),
        count: 4,
      );
      ctrl.engine.runUntil(() => ping.isDone, maxMs: 10000);
      stopwatch.stop();

      expect(r0.runtime.ospf.neighbors, isNotEmpty);
      expect(r1.runtime.ospf.neighbors, isNotEmpty);
      expect(
        sw0.runtime.stp.portStates['FastEthernet0/1'],
        StpPortState.forwarding,
      );
      expect(
        sw1.runtime.stp.portStates['FastEthernet0/1'],
        StpPortState.forwarding,
      );
      expect(ping.isDone, isTrue);
      expect(ping.result.received, greaterThanOrEqualTo(3));
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(500),
        reason:
            '50-device multi-protocol benchmark took ${stopwatch.elapsedMilliseconds}ms (>= 500ms)',
      );
    },
  );

  test(
    'thousand_event_ring_buffer_ceiling_caps_at_1000_and_flags_buffer_full',
    () {
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);

      for (var i = 0; i < 1600; i++) {
        ctrl.engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc1');
      }

      expect(ctrl.engine.historyLog.length, 1000);
      expect(ctrl.engine.bufferFull, isTrue);
      expect(ctrl.engine.historyLog.first.id, 'ev_601');
      expect(ctrl.engine.historyLog.last.id, 'ev_1600');
    },
  );
}
