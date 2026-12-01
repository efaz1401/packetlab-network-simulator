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
}
