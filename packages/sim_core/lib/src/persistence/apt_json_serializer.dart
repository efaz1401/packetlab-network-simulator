import 'dart:convert';

import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../model/link.dart';
import '../model/topology.dart';

/// Thrown when `.apt.json` input is malformed, uses an unsupported schema
/// version, or contains dangling links/references.
final class AptFormatException implements Exception {
  const AptFormatException(this.message);

  final String message;

  @override
  String toString() => 'AptFormatException: $message';
}

typedef SavedPduSpec = ({
  String srcId,
  String dstId,
  ProtocolType type,
  String colorHex,
});

/// A saved Simulation Mode PDU scenario stored inside `.apt.json`.
final class SavedScenario {
  const SavedScenario({
    required this.name,
    required this.pdus,
  });

  final String name;
  final List<SavedPduSpec> pdus;

  Map<String, Object?> toJson() => {
        'name': name,
        'pdus': [
          for (final p in pdus)
            {
              'srcId': p.srcId,
              'dstId': p.dstId,
              'type': p.type.name,
              'colorHex': p.colorHex,
            },
        ],
      };

  factory SavedScenario.fromJson(Map<String, Object?> json) {
    final name = json['name'];
    if (name is! String || name.isEmpty) {
      throw const AptFormatException('Scenario missing valid "name"');
    }
    final rawPdus = json['pdus'];
    if (rawPdus is! List) {
      throw const AptFormatException('Scenario missing "pdus" list');
    }
    final pdus = <SavedPduSpec>[];
    for (final item in rawPdus) {
      if (item is! Map) {
        throw const AptFormatException('Invalid PDU entry in scenario');
      }
      final map = item.cast<String, Object?>();
      final srcId = map['srcId'];
      final dstId = map['dstId'];
      final typeName = map['type'];
      final colorHex = map['colorHex'];
      if (srcId is! String || dstId is! String || typeName is! String) {
        throw const AptFormatException('PDU entry missing srcId/dstId/type');
      }
      final ProtocolType type;
      try {
        type = ProtocolType.values.byName(typeName);
      } on ArgumentError {
        throw AptFormatException('Unknown protocol type "$typeName"');
      }
      pdus.add((
        srcId: srcId,
        dstId: dstId,
        type: type,
        colorHex: colorHex is String ? colorHex : '#4CAF50',
      ));
    }
    return SavedScenario(name: name, pdus: pdus);
  }
}

/// Complete open `.apt.json` v1 lab document.
final class AptDocument {
  const AptDocument({
    required this.title,
    required this.topology,
    this.scenarios = const <SavedScenario>[],
    this.instructions,
  });

  final String title;
  final Topology topology;
  final List<SavedScenario> scenarios;
  final String? instructions;
}

/// Encodes and decodes `.apt.json` v1 documents (never persists volatile `DeviceRuntime`).
final class AptJsonSerializer {
  AptJsonSerializer._();

  static const String formatName = 'android-packet-tracer';
  static const int currentSchemaVersion = 1;

  static String encode(AptDocument doc) {
    final devices = <Map<String, Object?>>[
      for (final dev in doc.topology.devices.values)
        {
          'id': dev.id,
          'vendorId': dev.vendorId,
          'modelId': dev.modelId,
          'displayName': dev.displayName,
          'x': dev.x,
          'y': dev.y,
          'poweredOn': dev.poweredOn,
          'config': dev.config.toJson(),
          if (dev.startupConfig != null)
            'startupConfig': dev.startupConfig!.toJson(),
        },
    ];

    final payload = <String, Object?>{
      'format': formatName,
      'schemaVersion': currentSchemaVersion,
      'title': doc.title,
      if (doc.instructions != null) 'instructions': doc.instructions,
      'devices': devices,
      'links': [for (final l in doc.topology.links.values) l.toJson()],
      'notes': [for (final n in doc.topology.notes) n.toJson()],
      'scenarios': [for (final s in doc.scenarios) s.toJson()],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static AptDocument decode(
    String raw, {
    required DeviceNode Function(Map<String, Object?> deviceJson) deviceFactory,
  }) {
    final Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } on FormatException catch (e) {
      throw AptFormatException('Invalid JSON: ${e.message}');
    }
    if (parsed is! Map) {
      throw const AptFormatException('Root JSON value must be an object');
    }
    final root = parsed.cast<String, Object?>();
    if (root['format'] != formatName) {
      throw AptFormatException(
        'Unsupported format "${root['format']}" (expected "$formatName")',
      );
    }
    if (root['schemaVersion'] != currentSchemaVersion) {
      throw AptFormatException(
        'Unsupported schemaVersion "${root['schemaVersion']}" (expected $currentSchemaVersion)',
      );
    }

    final rawDevices = root['devices'];
    final rawLinks = root['links'];
    if (rawDevices is! List || rawLinks is! List) {
      throw const AptFormatException('Missing "devices" or "links" arrays');
    }

    final topo = Topology();
    for (final entry in rawDevices) {
      if (entry is! Map) {
        throw const AptFormatException('Device entry must be an object');
      }
      final map = entry.cast<String, Object?>();
      final id = map['id'];
      if (id is! String || id.trim().isEmpty) {
        throw const AptFormatException('Device entry missing non-empty "id"');
      }
      if (topo.devices.containsKey(id)) {
        throw AptFormatException('Duplicate device id "$id"');
      }
      final DeviceNode node;
      try {
        node = deviceFactory(map);
      } catch (e) {
        throw AptFormatException('Failed to reconstruct device "$id": $e');
      }
      if (map['config'] is Map) {
        try {
          node.config = DeviceConfig.fromJson(
            (map['config']! as Map).cast<String, Object?>(),
          );
        } catch (e) {
          throw AptFormatException('Invalid config on device "$id": $e');
        }
      }
      if (map['startupConfig'] is Map) {
        try {
          node.startupConfig = DeviceConfig.fromJson(
            (map['startupConfig']! as Map).cast<String, Object?>(),
          );
        } catch (e) {
          throw AptFormatException('Invalid startupConfig on device "$id": $e');
        }
      }
      if (map['poweredOn'] is bool) {
        node.poweredOn = map['poweredOn']! as bool;
      }
      topo.addDevice(node);
    }

    for (final entry in rawLinks) {
      if (entry is! Map) {
        throw const AptFormatException('Link entry must be an object');
      }
      final Link link;
      try {
        link = Link.fromJson(entry.cast<String, Object?>());
      } catch (e) {
        throw AptFormatException('Malformed link entry: $e');
      }
      final devA = topo.devices[link.a.deviceId];
      final devB = topo.devices[link.b.deviceId];
      if (devA == null || devB == null) {
        throw AptFormatException(
          'Dangling link "${link.id}" referencing missing device(s): ${link.a} <-> ${link.b}',
        );
      }
      if (devA.tryPort(link.a.port) == null ||
          devB.tryPort(link.b.port) == null) {
        throw AptFormatException(
          'Dangling link "${link.id}" referencing missing port(s): ${link.a} <-> ${link.b}',
        );
      }
      try {
        topo.connect(
          link.a,
          link.b,
          link.cable,
          id: link.id,
          explicitDce: link.dce,
        );
      } catch (e) {
        throw AptFormatException('Invalid link "${link.id}": $e');
      }
    }

    final rawNotes = root['notes'];
    if (rawNotes is List) {
      for (final entry in rawNotes) {
        if (entry is! Map) {
          throw const AptFormatException('Note entry must be an object');
        }
        try {
          topo.notes.add(CanvasNote.fromJson(entry.cast<String, Object?>()));
        } catch (e) {
          throw AptFormatException('Malformed note entry: $e');
        }
      }
    }

    final scenarios = <SavedScenario>[];
    final rawScenarios = root['scenarios'];
    if (rawScenarios is List) {
      for (final entry in rawScenarios) {
        if (entry is! Map) {
          throw const AptFormatException('Scenario entry must be an object');
        }
        scenarios.add(SavedScenario.fromJson(entry.cast<String, Object?>()));
      }
    }

    topo.recomputeLinkStates();
    final title = root['title'] is String && (root['title']! as String).isNotEmpty
        ? root['title']! as String
        : 'Untitled Lab';
    final instructions = root['instructions'] as String?;

    return AptDocument(
      title: title,
      topology: topo,
      scenarios: scenarios,
      instructions: instructions,
    );
  }
}
