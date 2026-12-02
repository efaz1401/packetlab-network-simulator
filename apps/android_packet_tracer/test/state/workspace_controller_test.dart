import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('delete_device_can_be_undone_restoring_links', () {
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
      CableType.autoChoose,
    );
    expect(ctrl.topology.links.length, 1);

    ctrl.deleteDeviceWithUndo(r0.id);
    expect(ctrl.topology.devices.containsKey(r0.id), isFalse);
    expect(ctrl.topology.links, isEmpty);

    ctrl.undoLastDelete();
    expect(ctrl.topology.devices.containsKey(r0.id), isTrue);
    expect(ctrl.topology.links.length, 1);
    ctrl.dispose();
  });

  test('realtime tick pauses and surfaces overloadWarning on broadcast storm', () {
    final ctrl = WorkspaceController(startTicker: false);
    final h0 = ctrl.addDeviceFromTemplate('cisco', 'generic_hub', const Offset(50, 50));
    final h1 = ctrl.addDeviceFromTemplate('cisco', 'generic_hub', const Offset(150, 50));
    ctrl.connectPorts(PortRef(h0.id, 'FastEthernet0'), PortRef(h1.id, 'FastEthernet0'), CableType.copperCross);
    ctrl.connectPorts(PortRef(h0.id, 'FastEthernet1'), PortRef(h1.id, 'FastEthernet1'), CableType.copperCross);
    ctrl.engine.transmit(
      h0,
      'FastEthernet0',
      EthernetFrame(
        srcMac: h0.macFor('FastEthernet0'),
        dstMac: MacAddress.broadcast,
        etherType: 0x0806,
        payload: const RawPayload('storm'),
      ),
    );
    ctrl.tickOnce(6000);
    expect(ctrl.overloadWarning, isNotNull);
    expect(ctrl.overloadWarning, contains('Simulation paused'));
    ctrl.dispose();
  });

  test('empty_workspace_does_not_rebuild_scaffold_on_realtime_ticks', () {
    final emptyCtrl = WorkspaceController(startTicker: false);
    var emptyNotifications = 0;
    var emptyClockUpdates = 0;
    emptyCtrl.addListener(() => emptyNotifications++);
    emptyCtrl.clockMsNotifier.addListener(() => emptyClockUpdates++);
    for (var i = 0; i < 20; i++) {
      emptyCtrl.tickOnce(50);
    }
    expect(emptyNotifications, 0);
    expect(emptyClockUpdates, 0);
    expect(emptyCtrl.engine.clockMs, 0);
    expect(emptyCtrl.clockMsNotifier.value, 0);
    emptyCtrl.dispose();

    final ctrl = WorkspaceController(startTicker: false);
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
    pc0.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.1')
      ..mask = SubnetMask.fromPrefixLength(24);
    pc1.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.2')
      ..mask = SubnetMask.fromPrefixLength(24);

    var notifications = 0;
    final clockUpdates = <int>[];
    ctrl.addListener(() => notifications++);
    ctrl.clockMsNotifier.addListener(() => clockUpdates.add(ctrl.clockMsNotifier.value));
    final initialStateRev = ctrl.engine.stateRevision;
    final initialPaintRev = ctrl.paintRevision;
    for (var i = 0; i < 20; i++) {
      ctrl.tickOnce(50);
    }
    expect(notifications, 0);
    expect(ctrl.engine.stateRevision, initialStateRev);
    expect(ctrl.paintRevision, initialPaintRev);
    expect(ctrl.engine.clockMs, 1000);
    expect(ctrl.clockMsNotifier.value, 1000);
    expect(clockUpdates, [200, 400, 600, 800, 1000]);

    expect(ctrl.triggerSimplePdu(pc0.id, pc1.id), isNull);
    expect(notifications, 1);
    expect(ctrl.paintRevision, initialPaintRev + 1);
    final beforeEventTick = notifications;
    final beforeEventRev = ctrl.engine.stateRevision;
    ctrl.tickOnce(50);
    expect(ctrl.engine.stateRevision, greaterThan(beforeEventRev));
    expect(notifications, greaterThan(beforeEventTick));
    expect(ctrl.engine.simplePdus.single.status, PduDeliveryStatus.successful);
    ctrl.dispose();
  });

  test('clockMsNotifier_stays_synced_across_simulation_and_reset_controls', () {
    final ctrl = WorkspaceController(startTicker: false);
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
    pc0.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.1')
      ..mask = SubnetMask.fromPrefixLength(24);
    pc1.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.2')
      ..mask = SubnetMask.fromPrefixLength(24);

    ctrl.fastForward(5000);
    expect(ctrl.clockMsNotifier.value, 5000);

    ctrl.setMode(SimMode.simulation);
    expect(ctrl.triggerSimplePdu(pc0.id, pc1.id), isNull);
    ctrl.stepForward();
    expect(ctrl.clockMsNotifier.value, ctrl.engine.clockMs);

    ctrl.stepBackward();
    expect(ctrl.clockMsNotifier.value, ctrl.engine.clockMs);

    ctrl.resetSimulation();
    expect(ctrl.clockMsNotifier.value, ctrl.engine.clockMs);

    ctrl.powerCycleAll();
    expect(ctrl.clockMsNotifier.value, 0);

    ctrl.fastForward(3000);
    expect(ctrl.clockMsNotifier.value, 3000);

    ctrl.replaceTopology(Topology());
    expect(ctrl.clockMsNotifier.value, 0);
    ctrl.dispose();
  });

  test('viewportFitGeneration_and_friendly_device_and_cable_names', () {
    final ctrl = WorkspaceController(startTicker: false);
    expect(ctrl.viewportFitGeneration, 0);

    ctrl.requestFitToScreen();
    expect(ctrl.viewportFitGeneration, 1);

    ctrl.replaceTopology(Topology());
    expect(ctrl.viewportFitGeneration, 2);

    final sw0 = ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_2960',
      const Offset(100, 100),
    );
    expect(ctrl.friendlyDeviceName(sw0.id), 'Switch0');
    ctrl.terminalFor(sw0.id).pasteLines('en\nconf t\nhostname SW0-Root\nend');
    expect(ctrl.friendlyDeviceName(sw0.id), 'SW0-Root');
    expect(ctrl.friendlyDeviceName('missing_id'), 'missing_id');

    expect(
      WorkspaceController.friendlyCableName(CableType.autoChoose),
      'Auto-Choose',
    );
    expect(
      WorkspaceController.friendlyCableName(CableType.copperStraight),
      'Copper Straight-Through',
    );
    expect(
      WorkspaceController.friendlyCableName(CableType.copperCross),
      'Copper Cross-Over',
    );
    expect(
      WorkspaceController.friendlyCableName(CableType.serialDce),
      'Serial DCE',
    );
    expect(
      WorkspaceController.friendlyCableName(CableType.serialDte),
      'Serial DTE',
    );
    expect(
      WorkspaceController.friendlyCableName(CableType.console),
      'Console',
    );
    ctrl.dispose();
  });

  test('deleting_device_or_disconnecting_cable_mid_simulation_clears_dangling_envelopes_without_crash', () {
    // Case 1: Deleting destination device mid-SimplePDU in Simulation Mode.
    final ctrl1 = WorkspaceController(startTicker: false);
    final pc0 = ctrl1.addDeviceFromTemplate(
      'cisco',
      'generic_pc',
      const Offset(100, 100),
    );
    final sw0 = ctrl1.addDeviceFromTemplate(
      'cisco',
      'cisco_2960',
      const Offset(250, 100),
    );
    final pc1 = ctrl1.addDeviceFromTemplate(
      'cisco',
      'generic_pc',
      const Offset(400, 100),
    );
    ctrl1.connectPorts(
      PortRef(pc0.id, 'FastEthernet0'),
      PortRef(sw0.id, 'FastEthernet0/1'),
      CableType.copperStraight,
    );
    ctrl1.connectPorts(
      PortRef(sw0.id, 'FastEthernet0/2'),
      PortRef(pc1.id, 'FastEthernet0'),
      CableType.copperStraight,
    );
    pc0.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.1')
      ..mask = SubnetMask.fromPrefixLength(24);
    pc1.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.2')
      ..mask = SubnetMask.fromPrefixLength(24);

    // Converge STP so sw0 forwards toward pc1.
    ctrl1.fastForward(35000);
    ctrl1.setMode(SimMode.simulation);

    expect(ctrl1.triggerSimplePdu(pc0.id, pc1.id), isNull);
    ctrl1.stepForward();
    expect(ctrl1.activeEnvelopes, isNotEmpty);
    const pc1Pos = Offset(400, 100);
    expect(
      ctrl1.activeEnvelopes.any(
        (e) =>
            e.toPos == pc1Pos ||
            e.fromPos == pc1Pos ||
            e.event.atDeviceId == pc1.id ||
            e.event.lastDeviceId == pc1.id,
      ),
      isTrue,
    );

    ctrl1.pendingPduSourceId = pc1.id;
    final genBeforeDelete = ctrl1.envelopeGeneration;
    ctrl1.deleteDeviceWithUndo(pc1.id);

    expect(ctrl1.pendingPduSourceId, isNull);
    expect(ctrl1.envelopeGeneration, greaterThan(genBeforeDelete));
    expect(
      ctrl1.activeEnvelopes.any(
        (e) =>
            e.fromPos == pc1Pos ||
            e.toPos == pc1Pos ||
            e.event.atDeviceId == pc1.id ||
            e.event.lastDeviceId == pc1.id,
      ),
      isFalse,
    );
    expect(() {
      for (var i = 0; i < 10; i++) {
        ctrl1.stepForward();
      }
    }, returnsNormally);
    ctrl1.dispose();

    // Case 2: Disconnecting active cable mid-SimplePDU in Simulation Mode.
    final ctrl2 = WorkspaceController(startTicker: false);
    final hostA = ctrl2.addDeviceFromTemplate(
      'cisco',
      'generic_pc',
      const Offset(100, 100),
    );
    final hostB = ctrl2.addDeviceFromTemplate(
      'cisco',
      'generic_pc',
      const Offset(300, 100),
    );
    final link = ctrl2.connectPorts(
      PortRef(hostA.id, 'FastEthernet0'),
      PortRef(hostB.id, 'FastEthernet0'),
      CableType.copperCross,
    );
    hostA.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.1')
      ..mask = SubnetMask.fromPrefixLength(24);
    hostB.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.0.2')
      ..mask = SubnetMask.fromPrefixLength(24);

    ctrl2.setMode(SimMode.simulation);
    expect(ctrl2.triggerSimplePdu(hostA.id, hostB.id), isNull);
    ctrl2.stepForward();
    expect(ctrl2.activeEnvelopes, isNotEmpty);

    final genBeforeDisconnect = ctrl2.envelopeGeneration;
    ctrl2.disconnectLink(link.id);

    expect(ctrl2.envelopeGeneration, greaterThan(genBeforeDisconnect));
    expect(ctrl2.activeEnvelopes, isEmpty);
    expect(() {
      for (var i = 0; i < 10; i++) {
        ctrl2.stepForward();
      }
    }, returnsNormally);
    ctrl2.dispose();
  });
}
