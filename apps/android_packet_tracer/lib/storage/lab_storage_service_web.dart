import 'dart:convert';

import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Web-compatible in-memory [LabStorageService] implementation (no `dart:io`).
class LabStorageService {
  LabStorageService([this.appDir]);

  static const int maxLabFileBytes = 10 * 1024 * 1024;
  static const String unsupportedFileError =
      'Unsupported or corrupted file (only .apt.json labs are supported).';
  static const String fileTooLargeError = 'Lab file is too large (max 10 MB).';

  final Object? appDir;
  String? _autosaveJson;

  static Future<LabStorageService> createDefault() async => LabStorageService();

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
    if (controller.topology.devices.isEmpty) return;
    _autosaveJson = encodeController(
      controller,
      title: controller.labTitle ?? 'Autosaved Lab',
    );
  }

  Future<bool> hasAutosave() async => _autosaveJson != null;

  Future<String?> readAutosave() async => _autosaveJson;

  Future<void> clearAutosave() async {
    _autosaveJson = null;
  }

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
    } catch (_) {
      return unsupportedFileError;
    }
  }

  String? loadFromBytes(WorkspaceController controller, List<int> bytes) {
    if (bytes.length > maxLabFileBytes) return fileTooLargeError;
    final String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      return unsupportedFileError;
    }
    return loadFromJsonString(controller, raw);
  }

  Future<Object?> exportToFile(
    WorkspaceController controller,
    String title,
  ) async {
    _autosaveJson = encodeController(controller, title: title);
    return null;
  }

  Future<String?> saveWithPicker(
    WorkspaceController controller,
    String title,
  ) async {
    _autosaveJson = encodeController(controller, title: title);
    return '$title.apt.json';
  }

  Future<void> shareLab(WorkspaceController controller, String title) async {}

  Future<String?> pickAndImportLab(WorkspaceController controller) async =>
      'File import is only available on Android.';
}
