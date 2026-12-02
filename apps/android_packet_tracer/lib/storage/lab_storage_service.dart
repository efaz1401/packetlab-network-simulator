import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Persists `.apt.json` lab files, handles background autosave/restore, and
/// integrates Android file picking & sharing.
class LabStorageService {
  LabStorageService(this.appDir);

  static const int maxLabFileBytes = 10 * 1024 * 1024;
  static const String unsupportedFileError =
      'Unsupported or corrupted file (only .apt.json labs are supported).';
  static const String fileTooLargeError = 'Lab file is too large (max 10 MB).';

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
                SavedPduSpec(
                  srcId: p.sourceDeviceId,
                  dstId: p.destDeviceId,
                  type: p.type,
                  colorHex: p.colorHex,
                  destIp: p.destIp?.toString(),
                  srcPort: p.srcPort,
                  dstPort: p.dstPort,
                  periodicIntervalMs:
                      p.periodicIntervalMs > 0 ? p.periodicIntervalMs : null,
                  customLabel: p.customLabel,
                  status: p.status.name,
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
      var pduSeq = 1;
      final restoredPdus = <SimplePduStatus>[];
      for (final scenario in doc.scenarios) {
        for (final p in scenario.pdus) {
          if (!controller.topology.devices.containsKey(p.srcId)) {
            continue;
          }
          final parsedDestIp =
              p.destIp != null ? Ipv4Address.tryParse(p.destIp!) : null;
          if (!controller.topology.devices.containsKey(p.dstId) &&
              parsedDestIp == null) {
            continue;
          }
          final restoredStatus = switch (p.status) {
            'successful' => PduDeliveryStatus.successful,
            _ => PduDeliveryStatus.failed,
          };
          restoredPdus.add(
            SimplePduStatus(
              id: 'restored_pdu_${pduSeq++}',
              sourceDeviceId: p.srcId,
              destDeviceId: p.dstId,
              type: p.type,
              status: restoredStatus,
              colorHex: p.colorHex,
              createdAtMs: controller.engine.clockMs,
              destIp: parsedDestIp,
              srcPort: p.srcPort,
              dstPort: p.dstPort,
              periodicIntervalMs: p.periodicIntervalMs ?? 0,
              customLabel: p.customLabel,
            ),
          );
        }
      }
      if (restoredPdus.isNotEmpty) {
        controller.restoreScenarios(restoredPdus);
      }
      return null;
    } on AptFormatException catch (e) {
      return e.message;
    } catch (e) {
      return 'Failed to open lab: $e';
    }
  }

  /// Validates payload size (<= 10 MB) and UTF-8 decoding before parsing `.apt.json`.
  String? loadFromBytes(WorkspaceController controller, List<int> bytes) {
    if (bytes.length > maxLabFileBytes) {
      return fileTooLargeError;
    }
    final String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      return unsupportedFileError;
    }
    return loadFromJsonString(controller, raw);
  }

  static String _safeFileName(String title) {
    final safeName = title
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '${safeName.isEmpty ? 'lab' : safeName}.apt.json';
  }

  Future<File> exportToFile(
    WorkspaceController controller,
    String title,
  ) async {
    if (!await appDir.exists()) {
      await appDir.create(recursive: true);
    }
    final fileName = _safeFileName(title);
    final file = File('${appDir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsString(encodeController(controller, title: title));
    controller.labTitle = title;
    controller.markClean();
    return file;
  }

  /// Saves the lab via platform SAF (`FilePicker.saveFile`) with graceful
  /// fallback to [exportToFile] in private app storage when unavailable.
  Future<String?> saveWithPicker(
    WorkspaceController controller,
    String title,
  ) async {
    final fileName = _safeFileName(title);
    final bytes = Uint8List.fromList(
      utf8.encode(encodeController(controller, title: title)),
    );
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Save Lab (.apt.json)',
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (uri == null) return null;
      controller.labTitle = title;
      controller.markClean();
      return uri.toString();
    } catch (_) {
      final file = await exportToFile(controller, title);
      return file.path;
    }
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
    final file = picked.first;
    final knownLen = file.lengthSync() ?? await file.length();
    if (knownLen != null && knownLen > maxLabFileBytes) {
      return fileTooLargeError;
    }
    final bytes = await file.readAsBytes();
    return loadFromBytes(controller, bytes);
  }
}
