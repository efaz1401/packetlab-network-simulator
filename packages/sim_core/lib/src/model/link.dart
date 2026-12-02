import 'device_config.dart';
import 'enums.dart';

/// A point-to-point cable connecting two physical ports.
final class Link {
  final String id;
  final CableType cable;
  final PortRef a;
  final PortRef b;
  final PortRef? dce;

  const Link({
    required this.id,
    required this.cable,
    required this.a,
    required this.b,
    this.dce,
  });

  bool connects(PortRef ref) => a == ref || b == ref;

  PortRef otherEnd(PortRef ref) {
    if (ref == a) return b;
    if (ref == b) return a;
    throw ArgumentError('PortRef $ref is not part of link $id');
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'cable': cable.name,
        'a': a.toString(),
        'b': b.toString(),
        if (dce != null) 'dce': dce.toString(),
      };

  factory Link.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Link missing non-empty "id"');
    }
    final cableRaw = json['cable'];
    if (cableRaw is! String) {
      throw const FormatException('Link missing string "cable"');
    }
    final CableType cable;
    try {
      cable = CableType.values.byName(cableRaw);
    } on ArgumentError {
      throw FormatException('Unknown cable type "$cableRaw"');
    }
    final aRaw = json['a'];
    final bRaw = json['b'];
    if (aRaw is! String || bRaw is! String) {
      throw const FormatException('Link endpoints "a" and "b" must be strings');
    }
    final dceRaw = json['dce'];
    PortRef? dce;
    if (dceRaw != null) {
      if (dceRaw is! String) {
        throw const FormatException('Link "dce" must be a string when present');
      }
      dce = PortRef.parse(dceRaw);
    }
    return Link(
      id: id,
      cable: cable,
      a: PortRef.parse(aRaw),
      b: PortRef.parse(bRaw),
      dce: dce,
    );
  }
}
