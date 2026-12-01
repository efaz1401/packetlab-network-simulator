import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Persists `.apt.json` lab files, handles background autosave/restore, and
/// integrates Android file picking & sharing.
class LabStorageService {
  LabStorageService(this.appDir);

  final Directory appDir;

  static Future<LabStorageService> createDefault() async {
    final dir = await getApplicationDocumentsDirectory();
    return LabStorageService(dir);
  }

  File get _autosaveFile =>
      File('${appDir.path}${Platform.pathSeparator}autosave.apt.json');

  String encodeController(WorkspaceController controller, {String? title}) {
    final doc = AptDocument(
      title: title ?? controller.labTitle ?? 'Untitled Lab',
      topology: controller.topology,
      instructions: controller.labInstructions,
      scenarios: [
        if (controller.engine.simplePdus.isNotEmpty)
          SavedScenario(
            name: 'Scenario 0',
            pdus: [
              for (final p in controller.engine.simplePdus)
                (
                  srcId: p.sourceDeviceId,
                  dstId: p.destDeviceId,
                  type: p.type,
                  colorHex: p.colorHex,
                ),
            ],
          ),
      ],
    );
    return AptJsonSerializer.encode(doc);
  }

  Future<void> writeAutosave(WorkspaceController controller) async {
    if (!await appDir.exists()) {
      await appDir.create(recursive: true);
    }
    final json = encodeController(controller, title: controller.labTitle ?? 'Autosaved Lab');
    await _autosaveFile.writeAsString(json);
  }

  Future<bool> hasAutosave() => _autosaveFile.exists();

  Future<String?> readAutosave() async {
    if (!await _autosaveFile.exists()) return null;
    return _autosaveFile.readAsString();
  }

  Future<void> clearAutosave() async {
    if (await _autosaveFile.exists()) {
      await _autosaveFile.delete();
    }
  }

  /// Validates and loads `.apt.json` [raw] into [controller].
  /// Returns `null` on success, or an error string while leaving the current
  /// topology completely untouched on failure.
  String? loadFromJsonString(WorkspaceController controller, String raw) {
    try {
      final doc = AptJsonSerializer.decode(
        raw,
        deviceFactory: (map) {
          final id = map['id']! as String;
          final vendorId = (map['vendorId'] as String?) ?? 'cisco';
          final modelId = (map['modelId'] as String?) ?? 'generic_pc';
          final displayName = (map['displayName'] as String?) ?? id;
          final x = ((map['x'] as num?) ?? 100).toDouble();
          final y = ((map['y'] as num?) ?? 100).toDouble();
          return controller.registry.instantiate(
            vendorId,
            modelId,
            id: id,
            displayName: displayName,
            x: x,
            y: y,
          );
        },
      );
      controller.replaceTopology(
        doc.topology,
        title: doc.title,
        instructions: doc.instructions,
      );
      return null;
    } on AptFormatException catch (e) {
      return e.message;
    } catch (e) {
      return 'Failed to open lab: $e';
    }
  }

  Future<File> exportToFile(
    WorkspaceController controller,
    String title,
  ) async {
    if (!await appDir.exists()) {
      await appDir.create(recursive: true);
    }
    final safeName = title
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName = '${safeName.isEmpty ? 'lab' : safeName}.apt.json';
    final file = File('${appDir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsString(encodeController(controller, title: title));
    controller.labTitle = title;
    controller.markClean();
    return file;
  }

  Future<void> shareLab(WorkspaceController controller, String title) async {
    final file = await exportToFile(controller, title);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Android Packet Tracer Beta Lab: $title',
      ),
    );
  }

  /// Opens platform file picker to import a `.apt.json` file.
  /// Returns `null` if imported or cancelled, or an error string on corrupt file.
  Future<String?> pickAndImportLab(WorkspaceController controller) async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty) return null;
    final bytes = await picked.first.readAsBytes();
    final raw = utf8.decode(bytes);
    return loadFromJsonString(controller, raw);
  }
}
