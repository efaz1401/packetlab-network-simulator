import 'package:sim_core/sim_core.dart';

/// Argument validation kinds for [CommandNode.arg].
enum ArgKind {
  word,
  ipv4,
  subnetMask,
  integer,
  restOfLine,
  custom,
}

/// Validates a single CLI token against an [ArgKind].
bool validateArgToken(
  String token, {
  required ArgKind kind,
  int? minInt,
  int? maxInt,
  bool Function(String token)? customValidator,
}) {
  if (token.isEmpty) return false;
  switch (kind) {
    case ArgKind.word:
    case ArgKind.restOfLine:
      return true;
    case ArgKind.ipv4:
      return Ipv4Address.tryParse(token) != null;
    case ArgKind.subnetMask:
      return SubnetMask.tryParse(token) != null;
    case ArgKind.integer:
      final v = int.tryParse(token);
      if (v == null) return false;
      if (minInt != null && v < minInt) return false;
      if (maxInt != null && v > maxInt) return false;
      return true;
    case ArgKind.custom:
      return customValidator?.call(token) ?? false;
  }
}

/// Default placeholder token shown in `?` context help for argument nodes.
String defaultDisplayToken(String name, ArgKind kind) {
  switch (kind) {
    case ArgKind.ipv4:
      return 'A.B.C.D';
    case ArgKind.subnetMask:
      return 'A.B.C.D';
    case ArgKind.integer:
      return '<$name>';
    case ArgKind.word:
      return '<$name>';
    case ArgKind.restOfLine:
      return '<$name>';
    case ArgKind.custom:
      return '<$name>';
  }
}
