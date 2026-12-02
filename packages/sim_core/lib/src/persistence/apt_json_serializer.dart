import 'dart:convert';

import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../model/link.dart';
import '../model/topology.dart';
import '../net/network_types.dart';

/// Thrown when `.apt.json` input is malformed, uses an unsupported schema
/// version, or contains dangling links/references.
final class AptFormatException implements Exception {
  const AptFormatException(this.message);

  final String message;

  @override
  String toString() => 'AptFormatException: $message';
}

/// Single saved Simple or Complex PDU entry stored in a [SavedScenario].
final class SavedPduSpec {
  const SavedPduSpec({
    required this.srcId,
    required this.dstId,
    required this.type,
    this.colorHex = '#4CAF50',
    this.destIp,
    this.srcPort,
    this.dstPort,
    this.periodicIntervalMs,
    this.customLabel,
    this.status,
  });

  final String srcId;
  final String dstId;
  final ProtocolType type;
  final String colorHex;
  final String? destIp;
  final int? srcPort;
  final int? dstPort;
  final int? periodicIntervalMs;
  final String? customLabel;
  final String? status;

  Map<String, Object?> toJson() => {
        'srcId': srcId,
        'dstId': dstId,
        'type': type.name,
        'colorHex': colorHex,
        if (destIp != null) 'destIp': destIp,
        if (srcPort != null) 'srcPort': srcPort,
        if (dstPort != null) 'dstPort': dstPort,
        if (periodicIntervalMs != null)
          'periodicIntervalMs': periodicIntervalMs,
        if (customLabel != null) 'customLabel': customLabel,
        if (status != null) 'status': status,
      };

  static int? _optPort(Map<String, Object?> map, String key) {
    final raw = map[key];
    if (raw == null) return null;
    if (raw is! int || raw < 1 || raw > 65535) {
      throw AptFormatException(
        'PDU entry "$key" must be an integer between 1 and 65535',
      );
    }
    return raw;
  }

  factory SavedPduSpec.fromJson(Map<String, Object?> map) {
    final srcId = map['srcId'];
    final dstId = map['dstId'];
    final typeName = map['type'];
    final colorHex = map['colorHex'];
    if (srcId is! String ||
        srcId.trim().isEmpty ||
        dstId is! String ||
        dstId.trim().isEmpty ||
        typeName is! String) {
      throw const AptFormatException('PDU entry missing valid srcId/dstId/type');
    }
    if (colorHex != null && colorHex is! String) {
      throw const AptFormatException('PDU entry "colorHex" must be a string');
    }
    final ProtocolType type;
    try {
      type = ProtocolType.values.byName(typeName);
    } on ArgumentError {
      throw AptFormatException('Unknown protocol type "$typeName"');
    }

    final rawDestIp = map['destIp'];
    String? destIp;
    if (rawDestIp != null) {
      if (rawDestIp is! String || Ipv4Address.tryParse(rawDestIp) == null) {
        throw const AptFormatException(
          'PDU entry "destIp" must be a valid IPv4 string',
        );
      }
      destIp = rawDestIp;
    }

    final srcPort = _optPort(map, 'srcPort');
    final dstPort = _optPort(map, 'dstPort');

    final rawInterval = map['periodicIntervalMs'];
    int? periodicIntervalMs;
    if (rawInterval != null) {
      if (rawInterval is! int || rawInterval < 0) {
        throw const AptFormatException(
          'PDU entry "periodicIntervalMs" must be a non-negative integer',
        );
      }
      periodicIntervalMs = rawInterval;
    }

    final rawLabel = map['customLabel'];
    String? customLabel;
    if (rawLabel != null) {
      if (rawLabel is! String) {
        throw const AptFormatException(
          'PDU entry "customLabel" must be a string',
        );
      }
      customLabel = rawLabel;
    }

    final rawStatus = map['status'];
    String? status;
    if (rawStatus != null) {
      if (rawStatus is! String) {
        throw const AptFormatException('PDU entry "status" must be a string');
      }
      try {
        PduDeliveryStatus.values.byName(rawStatus);
      } on ArgumentError {
        throw AptFormatException('Unknown PDU status "$rawStatus"');
      }
      status = rawStatus;
    }

    return SavedPduSpec(
      srcId: srcId,
      dstId: dstId,
      type: type,
      colorHex: colorHex is String ? colorHex : '#4CAF50',
      destIp: destIp,
      srcPort: srcPort,
      dstPort: dstPort,
      periodicIntervalMs: periodicIntervalMs,
      customLabel: customLabel,
      status: status,
    );
  }
}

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
        'pdus': [for (final p in pdus) p.toJson()],
      };

  factory SavedScenario.fromJson(Map<String, Object?> json) {
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const AptFormatException('Scenario missing valid "name"');
    }
    final rawPdus = json['pdus'];
    if (rawPdus is! List) {
      throw const AptFormatException('Scenario missing "pdus" list');
    }
    if (rawPdus.length > AptJsonSerializer.maxPdusPerScenario) {
      throw AptFormatException(
        'Scenario "$name" exceeds max ${AptJsonSerializer.maxPdusPerScenario} PDUs',
      );
    }
    final pdus = <SavedPduSpec>[];
    for (final item in rawPdus) {
      if (item is! Map) {
        throw const AptFormatException('Invalid PDU entry in scenario');
      }
      pdus.add(
        SavedPduSpec.fromJson(
          AptJsonSerializer._stringKeyedMap(item, 'scenario PDU'),
        ),
      );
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
  static const int maxScenarios = 64;
  static const int maxPdusPerScenario = 500;
  static const double maxCoordinate = 100000.0;

  static Map<String, Object?> _stringKeyedMap(
    Map<Object?, Object?> raw,
    String label,
  ) {
    final out = <String, Object?>{};
    for (final e in raw.entries) {
      final k = e.key;
      if (k is! String) {
        throw AptFormatException('Expected string keys in $label');
      }
      out[k] = e.value;
    }
    return out;
  }

  static void _validateOptionalCoord(
    Object? raw,
    String axis,
    String deviceId,
  ) {
    if (raw == null) return;
    if (raw is! num || !raw.isFinite || raw < 0 || raw > maxCoordinate) {
      throw AptFormatException(
        'Invalid "$axis" coordinate ($raw) on device "$deviceId"',
      );
    }
  }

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
    final root = _stringKeyedMap(parsed, 'root document');
    if (root['format'] != formatName) {
      throw AptFormatException(
        'Unsupported format "${root['format']}" (expected "$formatName")',
      );
    }
    final rawVersion = root['schemaVersion'];
    if (rawVersion is! int || rawVersion != currentSchemaVersion) {
      throw AptFormatException(
        'Unsupported schemaVersion "$rawVersion" (expected $currentSchemaVersion)',
      );
    }

    final rawTitle = root['title'];
    if (rawTitle != null && rawTitle is! String) {
      throw const AptFormatException('Field "title" must be a string');
    }
    final rawInstructions = root['instructions'];
    if (rawInstructions != null && rawInstructions is! String) {
      throw const AptFormatException('Field "instructions" must be a string');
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
      final map = _stringKeyedMap(entry, 'device entry');
      final id = map['id'];
      if (id is! String || id.trim().isEmpty) {
        throw const AptFormatException('Device entry missing non-empty "id"');
      }
      if (topo.devices.containsKey(id)) {
        throw AptFormatException('Duplicate device id "$id"');
      }
      final vendorId = map['vendorId'];
      if (vendorId != null && (vendorId is! String || vendorId.trim().isEmpty)) {
        throw AptFormatException('Invalid "vendorId" on device "$id"');
      }
      final modelId = map['modelId'];
      if (modelId is! String || modelId.trim().isEmpty) {
        throw AptFormatException('Device "$id" missing non-empty "modelId"');
      }
      final displayName = map['displayName'];
      if (displayName != null && displayName is! String) {
        throw AptFormatException('Invalid "displayName" on device "$id"');
      }
      _validateOptionalCoord(map['x'], 'x', id);
      _validateOptionalCoord(map['y'], 'y', id);

      final poweredOn = map['poweredOn'];
      if (poweredOn != null && poweredOn is! bool) {
        throw AptFormatException('Invalid "poweredOn" on device "$id"');
      }
      final rawConfig = map['config'];
      if (rawConfig != null && rawConfig is! Map) {
        throw AptFormatException('Invalid "config" on device "$id"');
      }
      final rawStartup = map['startupConfig'];
      if (rawStartup != null && rawStartup is! Map) {
        throw AptFormatException('Invalid "startupConfig" on device "$id"');
      }

      final DeviceNode node;
      try {
        node = deviceFactory(map);
      } on FormatException catch (e) {
        throw AptFormatException('Failed to reconstruct device "$id": ${e.message}');
      } on ArgumentError catch (e) {
        throw AptFormatException('Failed to reconstruct device "$id": $e');
      } on StateError catch (e) {
        throw AptFormatException('Failed to reconstruct device "$id": $e');
      }
      if (rawConfig is Map) {
        try {
          node.config = DeviceConfig.fromJson(
            _stringKeyedMap(rawConfig, 'device "$id" config'),
          );
        } on FormatException catch (e) {
          throw AptFormatException('Invalid config on device "$id": ${e.message}');
        }
      }
      if (rawStartup is Map) {
        try {
          node.startupConfig = DeviceConfig.fromJson(
            _stringKeyedMap(rawStartup, 'device "$id" startupConfig'),
          );
        } on FormatException catch (e) {
          throw AptFormatException(
            'Invalid startupConfig on device "$id": ${e.message}',
          );
        }
      }
      if (poweredOn is bool) {
        node.poweredOn = poweredOn;
      }
      topo.addDevice(node);
    }

    for (final entry in rawLinks) {
      if (entry is! Map) {
        throw const AptFormatException('Link entry must be an object');
      }
      final Link link;
      try {
        link = Link.fromJson(_stringKeyedMap(entry, 'link entry'));
      } on FormatException catch (e) {
        throw AptFormatException('Malformed link entry: ${e.message}');
      }
      if (topo.links.containsKey(link.id)) {
        throw AptFormatException('Duplicate link id "${link.id}"');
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
      } on FormatException catch (e) {
        throw AptFormatException('Invalid link "${link.id}": ${e.message}');
      } on ArgumentError catch (e) {
        throw AptFormatException('Invalid link "${link.id}": $e');
      } on StateError catch (e) {
        throw AptFormatException('Invalid link "${link.id}": $e');
      }
    }

    final rawNotes = root['notes'];
    if (rawNotes != null) {
      if (rawNotes is! List) {
        throw const AptFormatException('Field "notes" must be a list');
      }
      for (final entry in rawNotes) {
        if (entry is! Map) {
          throw const AptFormatException('Note entry must be an object');
        }
        try {
          topo.notes.add(
            CanvasNote.fromJson(_stringKeyedMap(entry, 'note entry')),
          );
        } on FormatException catch (e) {
          throw AptFormatException('Malformed note entry: ${e.message}');
        }
      }
    }

    final scenarios = <SavedScenario>[];
    final rawScenarios = root['scenarios'];
    if (rawScenarios != null) {
      if (rawScenarios is! List) {
        throw const AptFormatException('Field "scenarios" must be a list');
      }
      if (rawScenarios.length > maxScenarios) {
        throw const AptFormatException(
          'Document exceeds maximum of $maxScenarios saved scenarios',
        );
      }
      for (final entry in rawScenarios) {
        if (entry is! Map) {
          throw const AptFormatException('Scenario entry must be an object');
        }
        scenarios.add(
          SavedScenario.fromJson(_stringKeyedMap(entry, 'scenario entry')),
        );
      }
    }

    topo.recomputeLinkStates();
    final title = rawTitle is String && rawTitle.isNotEmpty
        ? rawTitle
        : 'Untitled Lab';

    return AptDocument(
      title: title,
      topology: topo,
      scenarios: scenarios,
      instructions: rawInstructions is String ? rawInstructions : null,
    );
  }
}
