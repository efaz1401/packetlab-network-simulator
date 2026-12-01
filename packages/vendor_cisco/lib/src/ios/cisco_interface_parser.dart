import 'package:sim_core/sim_core.dart';

/// Parses abbreviated Cisco interface names (`g0/0`, `fa0/1`, `s0/0/0`,
/// `vl10`, `g0/0.10`) and `interface range` expressions into canonical port names.
class CiscoInterfaceParser {
  CiscoInterfaceParser._();

  static const Map<String, String> _prefixMap = {
    'gi': 'GigabitEthernet',
    'gig': 'GigabitEthernet',
    'g': 'GigabitEthernet',
    'gigabitethernet': 'GigabitEthernet',
    'fa': 'FastEthernet',
    'f': 'FastEthernet',
    'fastethernet': 'FastEthernet',
    'se': 'Serial',
    's': 'Serial',
    'serial': 'Serial',
    'vl': 'Vlan',
    'vlan': 'Vlan',
    'lo': 'Loopback',
    'loopback': 'Loopback',
    'con': 'Console',
    'console': 'Console',
  };

  /// Resolves [raw] (e.g. `g0/0`, `Gig 0/0`, `s0/0/0`, `vl 10`, `g0/0.10`)
  /// against [device]. If [allowCreateLogical] is true, allows creating new
  /// router sub-interfaces (`GigabitEthernet0/0.10`), switch SVIs (`Vlan10`),
  /// and `LoopbackN` interfaces even if not yet present in `config.interfaces`.
  static String? resolve(
    DeviceNode device,
    String raw, {
    bool allowCreateLogical = false,
  }) {
    final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), '');
    if (cleaned.isEmpty) return null;

    // Direct case-insensitive exact match against existing interfaces or ports.
    final lower = cleaned.toLowerCase();
    for (final name in device.config.interfaces.keys) {
      if (name.toLowerCase() == lower) return name;
    }
    for (final p in device.ports) {
      if (p.name.toLowerCase() == lower ||
          p.shortName.toLowerCase() == lower) {
        return p.name;
      }
    }

    // Split alpha prefix and numeric suffix (e.g. "g" + "0/0.10").
    final m = RegExp(r'^([a-zA-Z]+)(\d+(?:/\d+)*(?:\.\d+)?)$').firstMatch(cleaned);
    if (m == null) return null;
    final rawPrefix = m.group(1)!.toLowerCase();
    final suffix = m.group(2)!;

    final canonicalPrefix = _expandPrefix(rawPrefix);
    if (canonicalPrefix == null) return null;
    final candidate = '$canonicalPrefix$suffix';

    if (device.config.interfaces.containsKey(candidate)) return candidate;
    if (device.tryPort(candidate) != null) return candidate;

    // Logical interfaces allowed on demand in `interface <spec>` config mode.
    if (allowCreateLogical) {
      if (canonicalPrefix == 'Vlan' &&
          (device.role == DeviceRole.l2Switch ||
              device.role == DeviceRole.l3Switch)) {
        final vid = int.tryParse(suffix);
        if (vid != null && vid >= 1 && vid <= 4094) return 'Vlan$vid';
      }
      if (canonicalPrefix == 'Loopback' &&
          (device.role == DeviceRole.router ||
              device.role == DeviceRole.l3Switch)) {
        final lid = int.tryParse(suffix);
        if (lid != null && lid >= 0 && lid <= 2147483647) {
          return 'Loopback$lid';
        }
      }
      if (suffix.contains('.') &&
          (device.role == DeviceRole.router ||
              device.role == DeviceRole.l3Switch)) {
        final dot = candidate.indexOf('.');
        final parentName = candidate.substring(0, dot);
        final subStr = candidate.substring(dot + 1);
        final subId = int.tryParse(subStr);
        if (subId != null &&
            subId >= 1 &&
            subId <= 4294967295 &&
            device.tryPort(parentName) != null) {
          return candidate;
        }
      }
    }
    return null;
  }

  /// Resolves Cisco `interface range` expressions like `'fa0/1 - 4, g0/1-2'`.
  /// Returns an empty list if any part is malformed or references a missing port.
  static List<String> resolveRange(DeviceNode device, String rangeExpr) {
    final trimmed = rangeExpr.trim();
    if (trimmed.isEmpty) return const [];
    final results = <String>[];
    final seen = <String>{};

    for (final segment in trimmed.split(',')) {
      final part = segment.trim();
      if (part.isEmpty) return const [];

      final dashIdx = part.indexOf('-');
      if (dashIdx < 0) {
        final single = resolve(device, part);
        if (single == null) return const [];
        if (seen.add(single)) results.add(single);
        continue;
      }

      final startRaw = part.substring(0, dashIdx).trim();
      final endRaw = part.substring(dashIdx + 1).trim();
      final startResolved = resolve(device, startRaw);
      if (startResolved == null) return const [];

      // Parse start prefix + last number (e.g. FastEthernet0/ + 1).
      final startMatch = RegExp(r'^(.*?/)(\d+)$').firstMatch(startResolved);
      if (startMatch == null) return const [];
      final base = startMatch.group(1)!;
      final startNum = int.parse(startMatch.group(2)!);

      int? endNum = int.tryParse(endRaw);
      if (endNum == null) {
        final endResolved = resolve(device, endRaw);
        if (endResolved == null || !endResolved.startsWith(base)) {
          return const [];
        }
        endNum = int.tryParse(endResolved.substring(base.length));
      }
      if (endNum == null || endNum < startNum) return const [];

      for (var n = startNum; n <= endNum; n++) {
        final portName = '$base$n';
        if (device.tryPort(portName) == null) return const [];
        if (seen.add(portName)) results.add(portName);
      }
    }
    return results;
  }

  /// Returns a compact short label (`Gig0/0`, `Fa0/1`, `Se0/0/0`, `Vlan10`).
  static String abbreviate(String canonical) {
    if (canonical.startsWith('GigabitEthernet')) {
      return 'Gig${canonical.substring('GigabitEthernet'.length)}';
    }
    if (canonical.startsWith('FastEthernet')) {
      return 'Fa${canonical.substring('FastEthernet'.length)}';
    }
    if (canonical.startsWith('Serial')) {
      return 'Se${canonical.substring('Serial'.length)}';
    }
    if (canonical.startsWith('Loopback')) {
      return 'Lo${canonical.substring('Loopback'.length)}';
    }
    return canonical;
  }

  static String? _expandPrefix(String lowerPrefix) {
    final direct = _prefixMap[lowerPrefix];
    if (direct != null) return direct;
    const targets = [
      'GigabitEthernet',
      'FastEthernet',
      'Serial',
      'Vlan',
      'Loopback',
      'Console',
    ];
    final matches = targets
        .where((t) => t.toLowerCase().startsWith(lowerPrefix))
        .toList();
    return matches.length == 1 ? matches.single : null;
  }
}
