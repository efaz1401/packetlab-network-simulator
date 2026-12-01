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

  factory Link.fromJson(Map<String, Object?> json) => Link(
        id: json['id']! as String,
        cable: CableType.values.byName(json['cable']! as String),
        a: PortRef.parse(json['a']! as String),
        b: PortRef.parse(json['b']! as String),
        dce: json['dce'] == null ? null : PortRef.parse(json['dce']! as String),
      );
}
