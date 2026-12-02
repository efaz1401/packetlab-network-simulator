import 'dart:io';
import 'dart:typed_data';

import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

void main() {
  test('autosave_written_on_pause_and_offered_on_launch', () async {
    final tmp = await Directory.systemTemp.createTemp('apt_autosave_');
    addTearDown(() => tmp.delete(recursive: true));
    final storage = LabStorageService(tmp);
    final ctrl = WorkspaceController();
    ctrl.addDeviceFromTemplate(
      'cisco',
      'cisco_1941',
      const Offset(120, 140),
    );
    await storage.writeAutosave(ctrl);
    expect(await storage.hasAutosave(), isTrue);

    final ctrl2 = WorkspaceController();
    final raw = await storage.readAutosave();
    final err = storage.loadFromJsonString(ctrl2, raw!);
    expect(err, isNull);
    expect(ctrl2.topology.devices.length, 1);
    expect(ctrl2.topology.devices.values.single.x, 120);
    ctrl.dispose();
    ctrl2.dispose();
  });

  test('corrupt_import_preserves_current_topology', () async {
    final tmp = await Directory.systemTemp.createTemp('apt_corrupt_');
    addTearDown(() => tmp.delete(recursive: true));
    final storage = LabStorageService(tmp);
    final ctrl = WorkspaceController();
    ctrl.addDeviceFromTemplate('cisco', 'cisco_1941', const Offset(50, 50));
    final err = storage.loadFromJsonString(
      ctrl,
      '{"format":"bad","schemaVersion":99}',
    );
    expect(err, isNotNull);
    expect(ctrl.topology.devices.length, 1);
    ctrl.dispose();
  });

  test('adding_note_after_loading_lab_preserves_loaded_notes', () async {
    final tmp = await Directory.systemTemp.createTemp('apt_notes_');
    addTearDown(() => tmp.delete(recursive: true));
    final storage = LabStorageService(tmp);
    final ctrl = WorkspaceController(startTicker: false);
    ctrl.addNote(const Offset(40, 40), 'Existing Note');
    final saved = storage.encodeController(ctrl, title: 'NoteLab');

    final ctrl2 = WorkspaceController(startTicker: false);
    expect(storage.loadFromJsonString(ctrl2, saved), isNull);
    final added = ctrl2.addNote(const Offset(120, 120), 'Second Note');
    expect(ctrl2.topology.notes.length, 2);
    expect(added.id, 'note_2');
    ctrl.dispose();
    ctrl2.dispose();
  });

  test(
    'lab_storage_restores_saved_scenarios_and_rejects_binary_or_oversized_files',
    () async {
      final tmp = await Directory.systemTemp.createTemp('apt_scenario_');
      addTearDown(() => tmp.delete(recursive: true));
      final storage = LabStorageService(tmp);
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);

      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(80, 100),
      );
      final pc1 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(240, 100),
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
      ctrl.topology.recomputeLinkStates();
      expect(ctrl.triggerSimplePdu(pc0.id, pc1.id), isNull);
      expect(ctrl.engine.simplePdus.length, 1);

      final saved = storage.encodeController(ctrl, title: 'ScenarioLab');

      final ctrl2 = WorkspaceController(startTicker: false);
      addTearDown(ctrl2.dispose);
      expect(storage.loadFromJsonString(ctrl2, saved), isNull);
      expect(ctrl2.engine.simplePdus.length, 1);
      expect(ctrl2.engine.simplePdus.single.sourceDeviceId, pc0.id);
      expect(ctrl2.engine.simplePdus.single.destDeviceId, pc1.id);
      expect(ctrl2.engine.simplePdus.single.type, ProtocolType.icmp);

      // Binary (.pkt/image) bytes fail cleanly without throwing FormatException.
      final binErr = storage.loadFromBytes(
        ctrl2,
        Uint8List.fromList([0xFF, 0xFE, 0x00, 0x80]),
      );
      expect(
        binErr,
        'Unsupported or corrupted file (only .apt.json labs are supported).',
      );
      expect(ctrl2.topology.devices.length, 2);

      // Oversized payloads (> 10 MB) are rejected before decode.
      final huge = Uint8List(10 * 1024 * 1024 + 1);
      final sizeErr = storage.loadFromBytes(ctrl2, huge);
      expect(sizeErr, 'Lab file is too large (max 10 MB).');
      expect(ctrl2.topology.devices.length, 2);

      // saveWithPicker gracefully falls back to exportToFile in non-SAF test env.
      final savedPath = await storage.saveWithPicker(ctrl2, 'Fallback Lab');
      expect(savedPath, isNotNull);
      expect(File(savedPath!).existsSync(), isTrue);
    },
  );

  test(
    'lab_storage_round_trips_complex_pdu_fields_custom_ip_and_legacy_scenarios',
    () async {
      final tmp = await Directory.systemTemp.createTemp('apt_complex_pdu_');
      addTearDown(() => tmp.delete(recursive: true));
      final storage = LabStorageService(tmp);
      final ctrl = WorkspaceController(startTicker: false);
      addTearDown(ctrl.dispose);

      final pc0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_pc',
        const Offset(80, 100),
      );
      final srv0 = ctrl.addDeviceFromTemplate(
        'cisco',
        'generic_server',
        const Offset(260, 100),
      );
      ctrl.connectPorts(
        PortRef(pc0.id, 'FastEthernet0'),
        PortRef(srv0.id, 'FastEthernet0'),
        CableType.copperCross,
      );
      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.10')
        ..mask = SubnetMask.fromPrefixLength(24);
      srv0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.0.20')
        ..mask = SubnetMask.fromPrefixLength(24);
      srv0.config.services = ServerServicesConfig(
        httpEnabled: true,
        httpPages: {'/about.html': '<h1>About</h1>'},
      );
      ctrl.topology.recomputeLinkStates();

      // 1. Successful HTTP Complex PDU with custom ports & path
      expect(
        ctrl.triggerComplexPdu(
          srcId: pc0.id,
          dstId: srv0.id,
          protocol: ProtocolType.http,
          srcPort: 50300,
          dstPort: 80,
          httpPath: 'about.html',
          periodicIntervalMs: 1500,
        ),
        isNull,
      );
      ctrl.engine.runUntil(
        () =>
            ctrl.engine.simplePdus.first.status != PduDeliveryStatus.inProgress,
        maxMs: 6000,
      );
      expect(
        ctrl.engine.simplePdus.first.status,
        PduDeliveryStatus.successful,
      );

      // 2. Custom-IP destination PDU where dstId is an IP string (no device node)
      expect(
        ctrl.triggerComplexPdu(
          srcId: pc0.id,
          dstId: null,
          dstIp: Ipv4Address.parse('10.99.99.99'),
          protocol: ProtocolType.udp,
          srcPort: 50400,
          dstPort: 9000,
        ),
        isNull,
      );
      ctrl.fastForward(5000);
      expect(ctrl.engine.simplePdus[1].status, PduDeliveryStatus.failed);

      final encoded = storage.encodeController(ctrl, title: 'ComplexPduLab');

      final ctrl2 = WorkspaceController(startTicker: false);
      addTearDown(ctrl2.dispose);
      var notifications = 0;
      ctrl2.addListener(() => notifications++);
      expect(storage.loadFromJsonString(ctrl2, encoded), isNull);
      expect(notifications, greaterThanOrEqualTo(2));

      expect(ctrl2.engine.simplePdus.length, 2);
      final restoredHttp = ctrl2.engine.simplePdus[0];
      expect(restoredHttp.type, ProtocolType.http);
      expect(restoredHttp.destIp, Ipv4Address.parse('10.0.0.20'));
      expect(restoredHttp.srcPort, 50300);
      expect(restoredHttp.dstPort, 80);
      expect(restoredHttp.periodicIntervalMs, 1500);
      expect(restoredHttp.customLabel, '/about.html');
      expect(restoredHttp.status, PduDeliveryStatus.successful);

      final restoredUdp = ctrl2.engine.simplePdus[1];
      expect(restoredUdp.type, ProtocolType.udp);
      expect(restoredUdp.destDeviceId, '10.99.99.99');
      expect(restoredUdp.destIp, Ipv4Address.parse('10.99.99.99'));
      expect(restoredUdp.srcPort, 50400);
      expect(restoredUdp.dstPort, 9000);
      expect(restoredUdp.status, PduDeliveryStatus.failed);

      // 3. Legacy v1.0.0-beta scenario JSON (no destIp/ports/status) loads cleanly without spinning hourglass.
      final legacyJson = encoded
          .replaceAll(RegExp(r'"destIp":\s*"[^"]+",?\s*'), '')
          .replaceAll(RegExp(r'"srcPort":\s*\d+,?\s*'), '')
          .replaceAll(RegExp(r'"dstPort":\s*\d+,?\s*'), '')
          .replaceAll(RegExp(r'"periodicIntervalMs":\s*\d+,?\s*'), '')
          .replaceAll(RegExp(r'"customLabel":\s*"[^"]+",?\s*'), '')
          .replaceAll(RegExp(r',?\s*"status":\s*"[^"]+"'), '');
      final ctrl3 = WorkspaceController(startTicker: false);
      addTearDown(ctrl3.dispose);
      expect(storage.loadFromJsonString(ctrl3, legacyJson), isNull);
      // Only the device-targeted PDU survives when destIp is stripped; status defaults to failed (not spinning).
      expect(ctrl3.engine.simplePdus.length, 1);
      expect(ctrl3.engine.simplePdus.single.status, PduDeliveryStatus.failed);
      expect(ctrl3.engine.simplePdus.single.destIp, isNull);
    },
  );
}
