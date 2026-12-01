/// Immutable IPv4 address backed by an unsigned 32-bit integer.
final class Ipv4Address implements Comparable<Ipv4Address> {
  final int raw;

  const Ipv4Address._(this.raw);

  factory Ipv4Address(int raw) => Ipv4Address._(raw & 0xFFFFFFFF);

  factory Ipv4Address.fromOctets(int a, int b, int c, int d) {
    if (a < 0 || a > 255 || b < 0 || b > 255 || c < 0 || c > 255 || d < 0 || d > 255) {
      throw FormatException('Invalid IPv4 octets: $a.$b.$c.$d');
    }
    return Ipv4Address._(((a & 0xFF) << 24) | ((b & 0xFF) << 16) | ((c & 0xFF) << 8) | (d & 0xFF));
  }

  factory Ipv4Address.parse(String input) {
    final trimmed = input.trim();
    final parts = trimmed.split('.');
    if (parts.length != 4) {
      throw FormatException('Invalid IPv4 address: "$input"');
    }
    final octets = <int>[];
    for (final p in parts) {
      if (p.isEmpty || (p.length > 1 && p.startsWith('0'))) {
        // Allow '0' alone; reject leading zeros like '01' or empty segments.
        if (p != '0' && int.tryParse(p) == null) {
          throw FormatException('Invalid IPv4 octet "$p" in "$input"');
        }
      }
      final v = int.tryParse(p);
      if (v == null || v < 0 || v > 255) {
        throw FormatException('Invalid IPv4 octet "$p" in "$input"');
      }
      octets.add(v);
    }
    return Ipv4Address.fromOctets(octets[0], octets[1], octets[2], octets[3]);
  }

  static Ipv4Address? tryParse(String input) {
    try {
      return Ipv4Address.parse(input);
    } on FormatException {
      return null;
    }
  }

  static const Ipv4Address zero = Ipv4Address._(0);
  static const Ipv4Address broadcast = Ipv4Address._(0xFFFFFFFF);

  int get octet0 => (raw >>> 24) & 0xFF;
  int get octet1 => (raw >>> 16) & 0xFF;
  int get octet2 => (raw >>> 8) & 0xFF;
  int get octet3 => raw & 0xFF;

  bool get isZero => raw == 0;
  bool get isBroadcast => raw == 0xFFFFFFFF;
  bool get isLoopback => octet0 == 127;
  bool get isMulticast => octet0 >= 224 && octet0 <= 239;
  bool get isApipa => octet0 == 169 && octet1 == 254;

  Ipv4Address operator &(Ipv4Address other) => Ipv4Address._(raw & other.raw);
  Ipv4Address operator |(Ipv4Address other) => Ipv4Address._(raw | other.raw);
  Ipv4Address operator ~() => Ipv4Address._((~raw) & 0xFFFFFFFF);

  Ipv4Address add(int offset) => Ipv4Address._((raw + offset) & 0xFFFFFFFF);

  @override
  int compareTo(Ipv4Address other) => raw.compareTo(other.raw);

  @override
  bool operator ==(Object other) => other is Ipv4Address && other.raw == raw;

  @override
  int get hashCode => raw.hashCode;

  @override
  String toString() => '$octet0.$octet1.$octet2.$octet3';
}

/// Immutable contiguous IPv4 subnet mask.
final class SubnetMask {
  final int raw;
  final int prefixLength;

  const SubnetMask._(this.raw, this.prefixLength);

  factory SubnetMask.fromPrefixLength(int prefix) {
    if (prefix < 0 || prefix > 32) {
      throw FormatException('Invalid prefix length: $prefix');
    }
    final maskRaw = prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    return SubnetMask._(maskRaw, prefix);
  }

  factory SubnetMask.parse(String input) {
    final addr = Ipv4Address.parse(input);
    final v = addr.raw;
    // Check contiguity: inverted mask + 1 must be a power of 2 (or 0 for /0)
    final inv = (~v) & 0xFFFFFFFF;
    if ((inv & (inv + 1)) != 0) {
      throw FormatException('Non-contiguous subnet mask: "$input"');
    }
    var bits = 0;
    var tmp = v;
    while (tmp != 0) {
      bits += tmp & 1;
      tmp >>>= 1;
    }
    return SubnetMask._(v, bits);
  }

  static SubnetMask? tryParse(String input) {
    try {
      return SubnetMask.parse(input);
    } on FormatException {
      return null;
    }
  }

  /// Classful default subnet mask for an IPv4 address (matches Packet Tracer UI).
  static SubnetMask classfulDefaultFor(Ipv4Address ip) {
    final first = ip.octet0;
    if (first < 128) return SubnetMask.fromPrefixLength(8);
    if (first < 192) return SubnetMask.fromPrefixLength(16);
    return SubnetMask.fromPrefixLength(24);
  }

  Ipv4Address get asIpv4 => Ipv4Address(raw);
  Ipv4Address get wildcardMask => Ipv4Address((~raw) & 0xFFFFFFFF);

  Ipv4Address networkOf(Ipv4Address ip) => Ipv4Address(ip.raw & raw);

  Ipv4Address broadcastOf(Ipv4Address ip) => Ipv4Address((ip.raw & raw) | ((~raw) & 0xFFFFFFFF));

  bool contains(Ipv4Address network, Ipv4Address candidate) =>
      (candidate.raw & raw) == (network.raw & raw);

  static bool overlaps(
    Ipv4Address ipA,
    SubnetMask maskA,
    Ipv4Address ipB,
    SubnetMask maskB,
  ) {
    final shorter = maskA.prefixLength <= maskB.prefixLength ? maskA : maskB;
    return shorter.networkOf(ipA) == shorter.networkOf(ipB);
  }

  /// Checks whether [ip] matches [network] under a Cisco OSPF/ACL [wildcard].
  static bool matchesWildcard(Ipv4Address network, Ipv4Address wildcard, Ipv4Address ip) {
    final careBits = (~wildcard.raw) & 0xFFFFFFFF;
    return (ip.raw & careBits) == (network.raw & careBits);
  }

  @override
  bool operator ==(Object other) => other is SubnetMask && other.raw == raw;

  @override
  int get hashCode => raw.hashCode;

  @override
  String toString() => asIpv4.toString();
}

/// Immutable 48-bit Ethernet MAC address.
final class MacAddress implements Comparable<MacAddress> {
  final int _value; // 48-bit unsigned value

  const MacAddress._(this._value);

  factory MacAddress(List<int> bytes) {
    if (bytes.length != 6) {
      throw FormatException('MAC address must have 6 bytes, got ${bytes.length}');
    }
    var acc = 0;
    for (final b in bytes) {
      if (b < 0 || b > 255) {
        throw FormatException('Invalid MAC byte: $b');
      }
      acc = (acc << 8) | (b & 0xFF);
    }
    return MacAddress._(acc);
  }

  factory MacAddress.parse(String input) {
    final cleaned = input.trim().replaceAll(RegExp(r'[:\-\.]'), '');
    if (cleaned.length != 12 || !RegExp(r'^[0-9a-fA-F]{12}$').hasMatch(cleaned)) {
      throw FormatException('Invalid MAC address: "$input"');
    }
    final bytes = <int>[
      for (var i = 0; i < 12; i += 2) int.parse(cleaned.substring(i, i + 2), radix: 16),
    ];
    return MacAddress(bytes);
  }

  static MacAddress? tryParse(String input) {
    try {
      return MacAddress.parse(input);
    } on FormatException {
      return null;
    }
  }

  /// Deterministic locally-administered unicast MAC from (deviceId, portName).
  factory MacAddress.forPort(String deviceId, String portName) {
    // 64-bit FNV-1a over "$deviceId:$portName" using 32-bit chunks for JS/VM portability.
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    final key = '$deviceId:$portName';
    for (var i = 0; i < key.length; i++) {
      final c = key.codeUnitAt(i);
      h1 ^= c;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (c + i * 31);
      h2 = (h2 * 0x85ebca6b) & 0xFFFFFFFF;
    }
    final b0 = (((h1 >>> 24) & 0xFF) & 0xFE) | 0x02; // locally administered, unicast
    final b1 = (h1 >>> 16) & 0xFF;
    final b2 = (h1 >>> 8) & 0xFF;
    final b3 = h1 & 0xFF;
    final b4 = (h2 >>> 16) & 0xFF;
    final b5 = (h2 >>> 8) & 0xFF;
    return MacAddress([b0, b1, b2, b3, b4, b5]);
  }

  static const MacAddress zero = MacAddress._(0);
  static const MacAddress broadcast = MacAddress._(0xFFFFFFFFFFFF);
  static const MacAddress stpMulticast = MacAddress._(0x0180C2000000);
  static const MacAddress cdpDtpMulticast = MacAddress._(0x01000CCCCCCC);

  List<int> get bytes => List<int>.unmodifiable(<int>[
        (_value >>> 40) & 0xFF,
        (_value >>> 32) & 0xFF,
        (_value >>> 24) & 0xFF,
        (_value >>> 16) & 0xFF,
        (_value >>> 8) & 0xFF,
        _value & 0xFF,
      ]);

  bool get isBroadcast => _value == 0xFFFFFFFFFFFF;
  bool get isZero => _value == 0;
  bool get isMulticast => ((_value >>> 40) & 0x01) == 1;

  String toCiscoString() {
    final hex = _value.toRadixString(16).toUpperCase().padLeft(12, '0');
    return '${hex.substring(0, 4)}.${hex.substring(4, 8)}.${hex.substring(8, 12)}';
  }

  String toColonString() {
    final hex = _value.toRadixString(16).toUpperCase().padLeft(12, '0');
    return '${hex.substring(0, 2)}:${hex.substring(2, 4)}:${hex.substring(4, 6)}:'
        '${hex.substring(6, 8)}:${hex.substring(8, 10)}:${hex.substring(10, 12)}';
  }

  @override
  int compareTo(MacAddress other) => _value.compareTo(other._value);

  @override
  bool operator ==(Object other) => other is MacAddress && other._value == _value;

  @override
  int get hashCode => _value.hashCode;

  @override
  String toString() => toCiscoString();
}
