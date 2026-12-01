import 'dart:io';

import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
