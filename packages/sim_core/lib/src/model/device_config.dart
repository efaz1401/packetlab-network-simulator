import '../net/network_types.dart';
import 'enums.dart';

const double _maxValidCoordinate = 100000.0;

String _reqString(
  Map<String, Object?> json,
  String key, {
  bool allowEmpty = false,
}) {
  final val = json[key];
  if (val is! String || (!allowEmpty && val.trim().isEmpty)) {
    throw FormatException('Expected non-empty string for "$key"');
  }
  return val;
}

String? _optString(Map<String, Object?> json, String key) {
  final val = json[key];
  if (val == null) return null;
  if (val is! String) {
    throw FormatException('Expected string for "$key"');
  }
  return val;
}

bool _optBool(
  Map<String, Object?> json,
  String key, {
  required bool fallback,
}) {
  final val = json[key];
  if (val == null) return fallback;
  if (val is! bool) {
    throw FormatException('Expected boolean for "$key"');
  }
  return val;
}

int _checkIntRange(int val, String key, int? min, int? max) {
  if (min != null && val < min) {
    throw FormatException('Value $val for "$key" must be >= $min');
  }
  if (max != null && val > max) {
    throw FormatException('Value $val for "$key" must be <= $max');
  }
  return val;
}

int _reqInt(Map<String, Object?> json, String key, {int? min, int? max}) {
  final val = json[key];
  if (val is! int) {
    throw FormatException('Expected integer for "$key"');
  }
  return _checkIntRange(val, key, min, max);
}

int _optInt(
  Map<String, Object?> json,
  String key, {
  required int fallback,
  int? min,
  int? max,
}) {
  final val = json[key];
  if (val == null) return fallback;
  if (val is! int) {
    throw FormatException('Expected integer for "$key"');
  }
  return _checkIntRange(val, key, min, max);
}

int? _optIntOrNull(
  Map<String, Object?> json,
  String key, {
  int? min,
  int? max,
}) {
  final val = json[key];
  if (val == null) return null;
  if (val is! int) {
    throw FormatException('Expected integer for "$key"');
  }
  return _checkIntRange(val, key, min, max);
}

double _reqCoord(Map<String, Object?> json, String key) {
  final val = json[key];
  if (val is! num || !val.isFinite || val < 0 || val > _maxValidCoordinate) {
    throw FormatException('Invalid coordinate "$key": $val');
  }
  return val.toDouble();
}

Ipv4Address _reqIpv4(Map<String, Object?> json, String key) =>
    Ipv4Address.parse(_reqString(json, key));

Ipv4Address? _optIpv4(Map<String, Object?> json, String key) {
  final raw = _optString(json, key);
  return raw == null ? null : Ipv4Address.parse(raw);
}

SubnetMask _reqMask(Map<String, Object?> json, String key) =>
    SubnetMask.parse(_reqString(json, key));

SubnetMask? _optMask(Map<String, Object?> json, String key) {
  final raw = _optString(json, key);
  return raw == null ? null : SubnetMask.parse(raw);
}

MacAddress? _optMac(Map<String, Object?> json, String key) {
  final raw = _optString(json, key);
  return raw == null ? null : MacAddress.parse(raw);
}

T _reqEnum<T extends Enum>(
  Map<String, Object?> json,
  String key,
  List<T> values,
) {
  final raw = _reqString(json, key);
  try {
    return values.byName(raw);
  } on ArgumentError {
    throw FormatException('Invalid value "$raw" for "$key"');
  }
}

T _optEnum<T extends Enum>(
  Map<String, Object?> json,
  String key,
  List<T> values, {
  required T fallback,
}) {
  final raw = _optString(json, key);
  if (raw == null) return fallback;
  try {
    return values.byName(raw);
  } on ArgumentError {
    throw FormatException('Invalid value "$raw" for "$key"');
  }
}

Map<String, Object?> _asJsonMap(Object? raw, String label) {
  if (raw is! Map) {
    throw FormatException('Expected object for "$label"');
  }
  final out = <String, Object?>{};
  for (final e in raw.entries) {
    final k = e.key;
    if (k is! String) {
      throw FormatException('Expected string keys in "$label"');
    }
    out[k] = e.value;
  }
  return out;
}

Map<String, Object?> _optJsonMap(
  Map<String, Object?> json,
  String key, {
  Map<String, Object?> fallback = const <String, Object?>{},
}) {
  final raw = json[key];
  if (raw == null) return fallback;
  return _asJsonMap(raw, key);
}

List<Object?> _optList(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw == null) return const <Object?>[];
  if (raw is! List) {
    throw FormatException('Expected list for "$key"');
  }
  return raw;
}

List<String> _optStringList(
  Map<String, Object?> json,
  String key, {
  bool allowEmpty = false,
}) {
  final raw = _optList(json, key);
  final out = <String>[];
  for (final item in raw) {
    if (item is! String || (!allowEmpty && item.trim().isEmpty)) {
      throw FormatException('Expected string entry in "$key"');
    }
    out.add(item);
  }
  return out;
}

List<T> _optModelList<T>(
  Map<String, Object?> json,
  String key,
  T Function(Map<String, Object?>) parse,
) =>
    [
      for (final item in _optList(json, key))
        parse(_asJsonMap(item, '$key[]')),
    ];

Map<String, T> _optModelMap<T>(
  Map<String, Object?> json,
  String key,
  T Function(Map<String, Object?>) parse,
) {
  final raw = _optJsonMap(json, key);
  return {
    for (final e in raw.entries)
      e.key: parse(_asJsonMap(e.value, '$key[${e.key}]')),
  };
}

enum NatRole { none, inside, outside }

enum PortSecurityViolation { shutdown, restrict, protect }

/// Switch port security configuration for an Ethernet port.
final class PortSecurityConfig {
  bool enabled;
  int maxMacAddresses;
  bool sticky;
  PortSecurityViolation violation;
  Set<String> allowedMacs;

  PortSecurityConfig({
    this.enabled = false,
    this.maxMacAddresses = 1,
    this.sticky = false,
    this.violation = PortSecurityViolation.shutdown,
    Set<String>? allowedMacs,
  }) : allowedMacs = allowedMacs ?? <String>{};

  PortSecurityConfig copy() => PortSecurityConfig(
        enabled: enabled,
        maxMacAddresses: maxMacAddresses,
        sticky: sticky,
        violation: violation,
        allowedMacs: Set<String>.of(allowedMacs),
      );

  PortSecurityConfig clone() => copy();

  Map<String, Object?> toJson() => {
        'enabled': enabled,
        'maxMacAddresses': maxMacAddresses,
        'sticky': sticky,
        'violation': violation.name,
        if (allowedMacs.isNotEmpty) 'allowedMacs': (allowedMacs.toList()..sort()),
      };

  factory PortSecurityConfig.fromJson(Map<String, Object?> json) {
    final macs = <String>{};
    for (final rawMac in _optStringList(json, 'allowedMacs')) {
      MacAddress.parse(rawMac);
      macs.add(rawMac);
    }
    return PortSecurityConfig(
      enabled: _optBool(json, 'enabled', fallback: false),
      maxMacAddresses: _optInt(json, 'maxMacAddresses', fallback: 1, min: 1, max: 8192),
      sticky: _optBool(json, 'sticky', fallback: false),
      violation: _optEnum(
        json,
        'violation',
        PortSecurityViolation.values,
        fallback: PortSecurityViolation.shutdown,
      ),
      allowedMacs: macs,
    );
  }
}

/// Immutable hardware specification of a physical port on a device.
final class PortSpec {
  final String name;
  final String shortName;
  final PortMedia media;
  final int bandwidthBps;
  final MacAddress mac;

  const PortSpec({
    required this.name,
    required this.shortName,
    required this.media,
    required this.bandwidthBps,
    required this.mac,
  });
}

/// Identifies a specific port on a specific device (`"r0:GigabitEthernet0/0"`).
final class PortRef {
  final String deviceId;
  final String port;

  const PortRef(this.deviceId, this.port);

  factory PortRef.parse(String encoded) {
    final idx = encoded.indexOf(':');
    if (idx <= 0 || idx == encoded.length - 1) {
      throw FormatException('Invalid PortRef "$encoded" (expected "deviceId:portName")');
    }
    return PortRef(encoded.substring(0, idx), encoded.substring(idx + 1));
  }

  @override
  bool operator ==(Object other) =>
      other is PortRef && other.deviceId == deviceId && other.port == port;

  @override
  int get hashCode => Object.hash(deviceId, port);

  @override
  String toString() => '$deviceId:$port';
}

/// Persistent configuration for a physical, sub-interface, SVI, or loopback interface.
final class InterfaceConfig {
  String name;
  String? description;
  bool adminUp;
  Ipv4Address? ip;
  SubnetMask? mask;
  MacAddress? macOverride;
  int? clockRate;
  bool isRoutedPort;
  bool ipFromDhcp;
  Ipv4Address? helperAddress;
  SwitchportMode mode;
  bool nonegotiate;
  int accessVlan;
  int nativeVlan;
  Set<int>? trunkAllowed; // null means all VLANs (1..1005)
  bool portFast;
  int? dot1qVlan;
  bool dot1qNative;
  String? aclIn;
  String? aclOut;
  NatRole natRole;
  PortSecurityConfig? portSecurity;
  int? ospfCost;
  int? ospfPriority;

  InterfaceConfig({
    required this.name,
    this.description,
    this.adminUp = false,
    this.ip,
    this.mask,
    this.macOverride,
    this.clockRate,
    this.isRoutedPort = false,
    this.ipFromDhcp = false,
    this.helperAddress,
    this.mode = SwitchportMode.dynamicAuto,
    this.nonegotiate = false,
    this.accessVlan = 1,
    this.nativeVlan = 1,
    this.trunkAllowed,
    this.portFast = false,
    this.dot1qVlan,
    this.dot1qNative = false,
    this.aclIn,
    this.aclOut,
    this.natRole = NatRole.none,
    this.portSecurity,
    this.ospfCost,
    this.ospfPriority,
  });

  bool get isSubInterface => name.contains('.');
  bool get isSvi => name.startsWith('Vlan');
  bool get isLoopback => name.startsWith('Loopback');

  String? get parentInterfaceName {
    final dot = name.indexOf('.');
    return dot > 0 ? name.substring(0, dot) : null;
  }

  int? get sviVlanId => isSvi ? int.tryParse(name.substring(4)) : null;

  bool allowsVlanOnTrunk(int vlanId) => trunkAllowed == null || trunkAllowed!.contains(vlanId);

  InterfaceConfig copy() => InterfaceConfig(
        name: name,
        description: description,
        adminUp: adminUp,
        ip: ip,
        mask: mask,
        macOverride: macOverride,
        clockRate: clockRate,
        isRoutedPort: isRoutedPort,
        ipFromDhcp: ipFromDhcp,
        helperAddress: helperAddress,
        mode: mode,
        nonegotiate: nonegotiate,
        accessVlan: accessVlan,
        nativeVlan: nativeVlan,
        trunkAllowed: trunkAllowed == null ? null : Set<int>.of(trunkAllowed!),
        portFast: portFast,
        dot1qVlan: dot1qVlan,
        dot1qNative: dot1qNative,
        aclIn: aclIn,
        aclOut: aclOut,
        natRole: natRole,
        portSecurity: portSecurity?.copy(),
        ospfCost: ospfCost,
        ospfPriority: ospfPriority,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        if (description != null) 'description': description,
        'adminUp': adminUp,
        if (ip != null) 'ip': ip.toString(),
        if (mask != null) 'mask': mask.toString(),
        if (macOverride != null) 'macOverride': macOverride!.toCiscoString(),
        if (clockRate != null) 'clockRate': clockRate,
        if (isRoutedPort) 'isRoutedPort': true,
        if (ipFromDhcp) 'ipFromDhcp': true,
        if (helperAddress != null) 'helperAddress': helperAddress.toString(),
        if (mode != SwitchportMode.dynamicAuto) 'mode': mode.name,
        if (nonegotiate) 'nonegotiate': true,
        if (accessVlan != 1) 'accessVlan': accessVlan,
        if (nativeVlan != 1) 'nativeVlan': nativeVlan,
        if (trunkAllowed != null) 'trunkAllowed': (trunkAllowed!.toList()..sort()),
        if (portFast) 'portFast': true,
        if (dot1qVlan != null) 'dot1qVlan': dot1qVlan,
        if (dot1qNative) 'dot1qNative': true,
        if (aclIn != null) 'aclIn': aclIn,
        if (aclOut != null) 'aclOut': aclOut,
        if (natRole != NatRole.none) 'natRole': natRole.name,
        if (portSecurity != null) 'portSecurity': portSecurity!.toJson(),
        if (ospfCost != null) 'ospfCost': ospfCost,
        if (ospfPriority != null) 'ospfPriority': ospfPriority,
      };

  factory InterfaceConfig.fromJson(Map<String, Object?> json) {
    Set<int>? trunkAllowed;
    if (json['trunkAllowed'] != null) {
      trunkAllowed = <int>{};
      for (final item in _optList(json, 'trunkAllowed')) {
        if (item is! int || item < 1 || item > 4094) {
          throw FormatException('Invalid VLAN id "$item" in "trunkAllowed"');
        }
        trunkAllowed.add(item);
      }
    }
    final rawPortSec = json['portSecurity'];
    return InterfaceConfig(
      name: _reqString(json, 'name'),
      description: _optString(json, 'description'),
      adminUp: _optBool(json, 'adminUp', fallback: false),
      ip: _optIpv4(json, 'ip'),
      mask: _optMask(json, 'mask'),
      macOverride: _optMac(json, 'macOverride'),
      clockRate: _optIntOrNull(json, 'clockRate', min: 1),
      isRoutedPort: _optBool(json, 'isRoutedPort', fallback: false),
      ipFromDhcp: _optBool(json, 'ipFromDhcp', fallback: false),
      helperAddress: _optIpv4(json, 'helperAddress'),
      mode: _optEnum(
        json,
        'mode',
        SwitchportMode.values,
        fallback: SwitchportMode.dynamicAuto,
      ),
      nonegotiate: _optBool(json, 'nonegotiate', fallback: false),
      accessVlan: _optInt(json, 'accessVlan', fallback: 1, min: 1, max: 4094),
      nativeVlan: _optInt(json, 'nativeVlan', fallback: 1, min: 1, max: 4094),
      trunkAllowed: trunkAllowed,
      portFast: _optBool(json, 'portFast', fallback: false),
      dot1qVlan: _optIntOrNull(json, 'dot1qVlan', min: 1, max: 4094),
      dot1qNative: _optBool(json, 'dot1qNative', fallback: false),
      aclIn: _optString(json, 'aclIn'),
      aclOut: _optString(json, 'aclOut'),
      natRole: _optEnum(json, 'natRole', NatRole.values, fallback: NatRole.none),
      portSecurity: rawPortSec == null
          ? null
          : PortSecurityConfig.fromJson(_asJsonMap(rawPortSec, 'portSecurity')),
      ospfCost: _optIntOrNull(json, 'ospfCost', min: 1, max: 65535),
      ospfPriority: _optIntOrNull(json, 'ospfPriority', min: 0, max: 255),
    );
  }
}

/// Host-global IP settings (IP/mask live on `interfaces['FastEthernet0']`).
final class HostIpConfig {
  bool dhcp;
  Ipv4Address? gateway;
  Ipv4Address? dns;

  HostIpConfig({this.dhcp = false, this.gateway, this.dns});

  HostIpConfig copy() => HostIpConfig(dhcp: dhcp, gateway: gateway, dns: dns);

  Map<String, Object?> toJson() => {
        'dhcp': dhcp,
        if (gateway != null) 'gateway': gateway.toString(),
        if (dns != null) 'dns': dns.toString(),
      };

  factory HostIpConfig.fromJson(Map<String, Object?> json) => HostIpConfig(
        dhcp: _optBool(json, 'dhcp', fallback: false),
        gateway: _optIpv4(json, 'gateway'),
        dns: _optIpv4(json, 'dns'),
      );
}

final class StaticRoute {
  final Ipv4Address network;
  final SubnetMask mask;
  final Ipv4Address? nextHop;
  final String? exitInterface;
  final int ad;

  const StaticRoute({
    required this.network,
    required this.mask,
    this.nextHop,
    this.exitInterface,
    this.ad = 1,
  });

  StaticRoute copy() => StaticRoute(
        network: network,
        mask: mask,
        nextHop: nextHop,
        exitInterface: exitInterface,
        ad: ad,
      );

  Map<String, Object?> toJson() => {
        'network': network.toString(),
        'mask': mask.toString(),
        if (nextHop != null) 'nextHop': nextHop.toString(),
        if (exitInterface != null) 'exitInterface': exitInterface,
        'ad': ad,
      };

  factory StaticRoute.fromJson(Map<String, Object?> json) => StaticRoute(
        network: _reqIpv4(json, 'network'),
        mask: _reqMask(json, 'mask'),
        nextHop: _optIpv4(json, 'nextHop'),
        exitInterface: _optString(json, 'exitInterface'),
        ad: _optInt(json, 'ad', fallback: 1, min: 1, max: 255),
      );

  @override
  bool operator ==(Object other) =>
      other is StaticRoute &&
      other.network == network &&
      other.mask == mask &&
      other.nextHop == nextHop &&
      other.exitInterface == exitInterface &&
      other.ad == ad;

  @override
  int get hashCode => Object.hash(network, mask, nextHop, exitInterface, ad);
}

final class LineConfig {
  String? password;
  bool login;

  LineConfig({this.password, this.login = false});

  LineConfig copy() => LineConfig(password: password, login: login);

  Map<String, Object?> toJson() => {
        if (password != null) 'password': password,
        'login': login,
      };

  factory LineConfig.fromJson(Map<String, Object?> json) => LineConfig(
        password: _optString(json, 'password'),
        login: _optBool(json, 'login', fallback: false),
      );
}

final class CanvasNote {
  final String id;
  double x;
  double y;
  String text;
  String colorHex;

  CanvasNote({
    required this.id,
    required this.x,
    required this.y,
    required this.text,
    this.colorHex = '#FFF59D',
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'x': x,
        'y': y,
        'text': text,
        'colorHex': colorHex,
      };

  factory CanvasNote.fromJson(Map<String, Object?> json) => CanvasNote(
        id: _reqString(json, 'id'),
        x: _reqCoord(json, 'x'),
        y: _reqCoord(json, 'y'),
        text: _reqString(json, 'text', allowEmpty: true),
        colorHex: _optString(json, 'colorHex') ?? '#FFF59D',
      );
}

final class DhcpPoolConfig {
  String name;
  Ipv4Address? network;
  SubnetMask? mask;
  Ipv4Address? defaultRouter;
  Ipv4Address? dnsServer;
  Ipv4Address? startIp;
  int maxUsers;

  DhcpPoolConfig({
    required this.name,
    this.network,
    this.mask,
    this.defaultRouter,
    this.dnsServer,
    this.startIp,
    this.maxUsers = 254,
  });

  DhcpPoolConfig copy() => DhcpPoolConfig(
        name: name,
        network: network,
        mask: mask,
        defaultRouter: defaultRouter,
        dnsServer: dnsServer,
        startIp: startIp,
        maxUsers: maxUsers,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        if (network != null) 'network': network.toString(),
        if (mask != null) 'mask': mask.toString(),
        if (defaultRouter != null) 'defaultRouter': defaultRouter.toString(),
        if (dnsServer != null) 'dnsServer': dnsServer.toString(),
        if (startIp != null) 'startIp': startIp.toString(),
        'maxUsers': maxUsers,
      };

  factory DhcpPoolConfig.fromJson(Map<String, Object?> json) => DhcpPoolConfig(
        name: _reqString(json, 'name'),
        network: _optIpv4(json, 'network'),
        mask: _optMask(json, 'mask'),
        defaultRouter: _optIpv4(json, 'defaultRouter'),
        dnsServer: _optIpv4(json, 'dnsServer'),
        startIp: _optIpv4(json, 'startIp'),
        maxUsers: _optInt(json, 'maxUsers', fallback: 254, min: 1, max: 65535),
      );
}

final class DnsRecord {
  String name;
  DnsRecordType type;
  String value;

  DnsRecord({required this.name, required this.type, required this.value});

  DnsRecord copy() => DnsRecord(name: name, type: type, value: value);

  Map<String, Object?> toJson() => {'name': name, 'type': type.name, 'value': value};

  factory DnsRecord.fromJson(Map<String, Object?> json) => DnsRecord(
        name: _reqString(json, 'name'),
        type: _reqEnum(json, 'type', DnsRecordType.values),
        value: _reqString(json, 'value'),
      );
}

final class ServerServicesConfig {
  bool dhcpEnabled;
  bool dnsEnabled;
  bool httpEnabled;
  List<DnsRecord> dnsRecords;
  Map<String, String> httpPages;

  ServerServicesConfig({
    this.dhcpEnabled = false,
    this.dnsEnabled = false,
    this.httpEnabled = true,
    List<DnsRecord>? dnsRecords,
    Map<String, String>? httpPages,
  })  : dnsRecords = dnsRecords ?? <DnsRecord>[],
        httpPages = httpPages ??
            <String, String>{
              '/index.html': '<html><body><h1>Android Packet Tracer Beta</h1><p>Server-PT HTTP Service</p></body></html>',
            };

  ServerServicesConfig copy() => ServerServicesConfig(
        dhcpEnabled: dhcpEnabled,
        dnsEnabled: dnsEnabled,
        httpEnabled: httpEnabled,
        dnsRecords: [for (final r in dnsRecords) r.copy()],
        httpPages: Map<String, String>.of(httpPages),
      );

  Map<String, Object?> toJson() => {
        'dhcpEnabled': dhcpEnabled,
        'dnsEnabled': dnsEnabled,
        'httpEnabled': httpEnabled,
        'dnsRecords': [for (final r in dnsRecords) r.toJson()],
        'httpPages': httpPages,
      };

  factory ServerServicesConfig.fromJson(Map<String, Object?> json) {
    Map<String, String>? pages;
    if (json['httpPages'] != null) {
      final rawPages = _asJsonMap(json['httpPages'], 'httpPages');
      pages = <String, String>{};
      for (final e in rawPages.entries) {
        final v = e.value;
        if (v is! String) {
          throw FormatException('Expected string page content for "${e.key}"');
        }
        pages[e.key] = v;
      }
    }
    return ServerServicesConfig(
      dhcpEnabled: _optBool(json, 'dhcpEnabled', fallback: false),
      dnsEnabled: _optBool(json, 'dnsEnabled', fallback: false),
      httpEnabled: _optBool(json, 'httpEnabled', fallback: true),
      dnsRecords: _optModelList(json, 'dnsRecords', DnsRecord.fromJson),
      httpPages: pages ??
          {'/index.html': '<html><body><h1>Android Packet Tracer Beta</h1></body></html>'},
    );
  }
}

final class RipConfig {
  int version;
  bool autoSummary;
  bool defaultInfoOriginate;
  List<Ipv4Address> networks;
  Set<String> passiveInterfaces;

  RipConfig({
    this.version = 1,
    this.autoSummary = true,
    this.defaultInfoOriginate = false,
    List<Ipv4Address>? networks,
    Set<String>? passiveInterfaces,
  })  : networks = networks ?? <Ipv4Address>[],
        passiveInterfaces = passiveInterfaces ?? <String>{};

  RipConfig copy() => RipConfig(
        version: version,
        autoSummary: autoSummary,
        defaultInfoOriginate: defaultInfoOriginate,
        networks: List<Ipv4Address>.of(networks),
        passiveInterfaces: Set<String>.of(passiveInterfaces),
      );

  Map<String, Object?> toJson() => {
        'version': version,
        'autoSummary': autoSummary,
        'defaultInfoOriginate': defaultInfoOriginate,
        'networks': [for (final n in networks) n.toString()],
        'passiveInterfaces': passiveInterfaces.toList()..sort(),
      };

  factory RipConfig.fromJson(Map<String, Object?> json) => RipConfig(
        version: _optInt(json, 'version', fallback: 1, min: 1, max: 2),
        autoSummary: _optBool(json, 'autoSummary', fallback: true),
        defaultInfoOriginate: _optBool(json, 'defaultInfoOriginate', fallback: false),
        networks: [
          for (final rawIp in _optStringList(json, 'networks'))
            Ipv4Address.parse(rawIp),
        ],
        passiveInterfaces: _optStringList(json, 'passiveInterfaces').toSet(),
      );
}

final class OspfNetworkStatement {
  final Ipv4Address network;
  final Ipv4Address wildcard;
  final int area;

  const OspfNetworkStatement({required this.network, required this.wildcard, required this.area});

  Map<String, Object?> toJson() => {'network': network.toString(), 'wildcard': wildcard.toString(), 'area': area};

  factory OspfNetworkStatement.fromJson(Map<String, Object?> json) => OspfNetworkStatement(
        network: _reqIpv4(json, 'network'),
        wildcard: _reqIpv4(json, 'wildcard'),
        area: _reqInt(json, 'area', min: 0, max: 4294967295),
      );

  @override
  bool operator ==(Object other) =>
      other is OspfNetworkStatement && other.network == network && other.wildcard == wildcard && other.area == area;

  @override
  int get hashCode => Object.hash(network, wildcard, area);
}

final class OspfConfig {
  int processId;
  Ipv4Address? routerId;
  bool defaultInfoOriginate;
  List<OspfNetworkStatement> networks;
  Set<String> passiveInterfaces;

  OspfConfig({
    required this.processId,
    this.routerId,
    this.defaultInfoOriginate = false,
    List<OspfNetworkStatement>? networks,
    Set<String>? passiveInterfaces,
  })  : networks = networks ?? <OspfNetworkStatement>[],
        passiveInterfaces = passiveInterfaces ?? <String>{};

  OspfConfig copy() => OspfConfig(
        processId: processId,
        routerId: routerId,
        defaultInfoOriginate: defaultInfoOriginate,
        networks: List<OspfNetworkStatement>.of(networks),
        passiveInterfaces: Set<String>.of(passiveInterfaces),
      );

  Map<String, Object?> toJson() => {
        'processId': processId,
        if (routerId != null) 'routerId': routerId.toString(),
        'defaultInfoOriginate': defaultInfoOriginate,
        'networks': [for (final n in networks) n.toJson()],
        'passiveInterfaces': passiveInterfaces.toList()..sort(),
      };

  factory OspfConfig.fromJson(Map<String, Object?> json) => OspfConfig(
        processId: _reqInt(json, 'processId', min: 1, max: 65535),
        routerId: _optIpv4(json, 'routerId'),
        defaultInfoOriginate: _optBool(json, 'defaultInfoOriginate', fallback: false),
        networks: _optModelList(json, 'networks', OspfNetworkStatement.fromJson),
        passiveInterfaces: _optStringList(json, 'passiveInterfaces').toSet(),
      );
}

enum AclAction { permit, deny }

enum AclType { standard, extended }

enum AclProtocol { ip, icmp, tcp, udp }

/// Single Access Control Entry (ACE) inside a Standard or Extended IPv4 ACL.
final class AclEntry {
  final AclAction action;
  final AclProtocol protocol;
  final Ipv4Address? srcIp;
  final Ipv4Address? srcWildcard;
  final Ipv4Address? dstIp;
  final Ipv4Address? dstWildcard;
  final int? dstPortEq;

  const AclEntry({
    required this.action,
    this.protocol = AclProtocol.ip,
    this.srcIp,
    this.srcWildcard,
    this.dstIp,
    this.dstWildcard,
    this.dstPortEq,
  });

  AclEntry copy() => AclEntry(
        action: action,
        protocol: protocol,
        srcIp: srcIp,
        srcWildcard: srcWildcard,
        dstIp: dstIp,
        dstWildcard: dstWildcard,
        dstPortEq: dstPortEq,
      );

  static String _formatAddr(Ipv4Address? ip, Ipv4Address? wildcard) {
    if (ip == null) return 'any';
    if (wildcard == null || wildcard == Ipv4Address.zero) return 'host $ip';
    return '$ip $wildcard';
  }

  /// Renders this ACE in Cisco IOS configuration / `show access-lists` syntax.
  String toCiscoLine(bool extended) {
    final srcText = _formatAddr(srcIp, srcWildcard);
    if (!extended) {
      return '${action.name} $srcText';
    }
    final dstText = _formatAddr(dstIp, dstWildcard);
    final portText = dstPortEq != null ? ' eq $dstPortEq' : '';
    return '${action.name} ${protocol.name} $srcText $dstText$portText';
  }

  Map<String, Object?> toJson() => {
        'action': action.name,
        if (protocol != AclProtocol.ip) 'protocol': protocol.name,
        if (srcIp != null) 'srcIp': srcIp.toString(),
        if (srcWildcard != null) 'srcWildcard': srcWildcard.toString(),
        if (dstIp != null) 'dstIp': dstIp.toString(),
        if (dstWildcard != null) 'dstWildcard': dstWildcard.toString(),
        if (dstPortEq != null) 'dstPortEq': dstPortEq,
      };

  factory AclEntry.fromJson(Map<String, Object?> json) => AclEntry(
        action: _reqEnum(json, 'action', AclAction.values),
        protocol: _optEnum(
          json,
          'protocol',
          AclProtocol.values,
          fallback: AclProtocol.ip,
        ),
        srcIp: _optIpv4(json, 'srcIp'),
        srcWildcard: _optIpv4(json, 'srcWildcard'),
        dstIp: _optIpv4(json, 'dstIp'),
        dstWildcard: _optIpv4(json, 'dstWildcard'),
        dstPortEq: _optIntOrNull(json, 'dstPortEq', min: 1, max: 65535),
      );

  @override
  bool operator ==(Object other) =>
      other is AclEntry &&
      other.action == action &&
      other.protocol == protocol &&
      other.srcIp == srcIp &&
      other.srcWildcard == srcWildcard &&
      other.dstIp == dstIp &&
      other.dstWildcard == dstWildcard &&
      other.dstPortEq == dstPortEq;

  @override
  int get hashCode => Object.hash(action, protocol, srcIp, srcWildcard, dstIp, dstWildcard, dstPortEq);
}

/// Ordered Standard or Extended IPv4 Access Control List configuration.
final class AccessListConfig {
  final String name;
  final AclType type;
  final List<AclEntry> entries;

  AccessListConfig({
    required this.name,
    required this.type,
    List<AclEntry>? entries,
  }) : entries = entries ?? <AclEntry>[];

  bool get isNumbered => int.tryParse(name) != null;

  /// Canonical Cisco ordering: numbered ACLs ascending, then named ACLs alphabetically.
  static int compareNames(String a, String b) {
    final na = int.tryParse(a);
    final nb = int.tryParse(b);
    if (na != null && nb != null) return na.compareTo(nb);
    if (na != null) return -1;
    if (nb != null) return 1;
    return a.compareTo(b);
  }

  AccessListConfig copy() => AccessListConfig(
        name: name,
        type: type,
        entries: [for (final e in entries) e.copy()],
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'type': type.name,
        'entries': [for (final e in entries) e.toJson()],
      };

  factory AccessListConfig.fromJson(Map<String, Object?> json) => AccessListConfig(
        name: _reqString(json, 'name'),
        type: _reqEnum(json, 'type', AclType.values),
        entries: _optModelList(json, 'entries', AclEntry.fromJson),
      );
}

/// Static 1:1 NAT mapping (`ip nat inside source static <insideLocal> <insideGlobal>`).
final class StaticNatRule {
  final Ipv4Address insideLocal;
  final Ipv4Address insideGlobal;

  const StaticNatRule({
    required this.insideLocal,
    required this.insideGlobal,
  });

  StaticNatRule copy() => StaticNatRule(
        insideLocal: insideLocal,
        insideGlobal: insideGlobal,
      );

  Map<String, Object?> toJson() => {
        'insideLocal': insideLocal.toString(),
        'insideGlobal': insideGlobal.toString(),
      };

  factory StaticNatRule.fromJson(Map<String, Object?> json) => StaticNatRule(
        insideLocal: _reqIpv4(json, 'insideLocal'),
        insideGlobal: _reqIpv4(json, 'insideGlobal'),
      );

  @override
  bool operator ==(Object other) =>
      other is StaticNatRule &&
      other.insideLocal == insideLocal &&
      other.insideGlobal == insideGlobal;

  @override
  int get hashCode => Object.hash(insideLocal, insideGlobal);
}

/// Dynamic PAT Overload rule (`ip nat inside source list <aclName> interface <outsideInterface> overload`).
final class PatOverloadRule {
  final String aclName;
  final String outsideInterface;

  const PatOverloadRule({
    required this.aclName,
    required this.outsideInterface,
  });

  PatOverloadRule copy() => PatOverloadRule(
        aclName: aclName,
        outsideInterface: outsideInterface,
      );

  Map<String, Object?> toJson() => {
        'aclName': aclName,
        'outsideInterface': outsideInterface,
      };

  factory PatOverloadRule.fromJson(Map<String, Object?> json) => PatOverloadRule(
        aclName: _reqString(json, 'aclName'),
        outsideInterface: _reqString(json, 'outsideInterface'),
      );

  @override
  bool operator ==(Object other) =>
      other is PatOverloadRule &&
      other.aclName == aclName &&
      other.outsideInterface == outsideInterface;

  @override
  int get hashCode => Object.hash(aclName, outsideInterface);
}

/// Complete persistent, vendor-neutral configuration of a device (running-config / startup-config).
final class DeviceConfig {
  String hostname;
  String? enableSecret;
  String? enablePassword;
  String? bannerMotd;
  bool domainLookup;
  bool passwordEncryption;
  Map<String, InterfaceConfig> interfaces;
  List<StaticRoute> staticRoutes;
  Ipv4Address? defaultGateway;
  bool ipRouting;
  HostIpConfig? host;
  Map<String, LineConfig> lines;
  Map<int, String> vlans;
  int stpPriority;
  List<(Ipv4Address, Ipv4Address)> dhcpExcluded;
  List<DhcpPoolConfig> dhcpPools;
  ServerServicesConfig? services;
  RipConfig? rip;
  OspfConfig? ospf;
  Map<String, AccessListConfig> accessLists;
  List<StaticNatRule> staticNatRules;
  List<PatOverloadRule> patRules;
  Map<String, Ipv4Address> ipHosts;
  String? domainName;
  int rsaKeyBits;
  int sshVersion;
  Map<String, String> localUsers;
  String vtyTransportInput; // 'telnet' | 'ssh' | 'all' | 'none'
  bool vtyLoginLocal;

  DeviceConfig({
    required this.hostname,
    this.enableSecret,
    this.enablePassword,
    this.bannerMotd,
    this.domainLookup = true,
    this.passwordEncryption = false,
    Map<String, InterfaceConfig>? interfaces,
    List<StaticRoute>? staticRoutes,
    this.defaultGateway,
    this.ipRouting = false,
    this.host,
    Map<String, LineConfig>? lines,
    Map<int, String>? vlans,
    this.stpPriority = 32768,
    List<(Ipv4Address, Ipv4Address)>? dhcpExcluded,
    List<DhcpPoolConfig>? dhcpPools,
    this.services,
    this.rip,
    this.ospf,
    Map<String, AccessListConfig>? accessLists,
    List<StaticNatRule>? staticNatRules,
    List<PatOverloadRule>? patRules,
    Map<String, Ipv4Address>? ipHosts,
    this.domainName,
    this.rsaKeyBits = 0,
    this.sshVersion = 2,
    Map<String, String>? localUsers,
    this.vtyTransportInput = 'telnet',
    this.vtyLoginLocal = false,
  })  : interfaces = interfaces ?? <String, InterfaceConfig>{},
        staticRoutes = staticRoutes ?? <StaticRoute>[],
        lines = lines ?? <String, LineConfig>{'con 0': LineConfig(), 'vty 0 4': LineConfig()},
        vlans = vlans ?? <int, String>{1: 'default'},
        dhcpExcluded = dhcpExcluded ?? <(Ipv4Address, Ipv4Address)>[],
        dhcpPools = dhcpPools ?? <DhcpPoolConfig>[],
        accessLists = accessLists ?? <String, AccessListConfig>{},
        staticNatRules = staticNatRules ?? <StaticNatRule>[],
        patRules = patRules ?? <PatOverloadRule>[],
        ipHosts = ipHosts ?? <String, Ipv4Address>{},
        localUsers = localUsers ?? <String, String>{};

  DeviceConfig copy() => DeviceConfig(
        hostname: hostname,
        enableSecret: enableSecret,
        enablePassword: enablePassword,
        bannerMotd: bannerMotd,
        domainLookup: domainLookup,
        passwordEncryption: passwordEncryption,
        interfaces: {for (final e in interfaces.entries) e.key: e.value.copy()},
        staticRoutes: [for (final r in staticRoutes) r.copy()],
        defaultGateway: defaultGateway,
        ipRouting: ipRouting,
        host: host?.copy(),
        lines: {for (final e in lines.entries) e.key: e.value.copy()},
        vlans: Map<int, String>.of(vlans),
        stpPriority: stpPriority,
        dhcpExcluded: List<(Ipv4Address, Ipv4Address)>.of(dhcpExcluded),
        dhcpPools: [for (final p in dhcpPools) p.copy()],
        services: services?.copy(),
        rip: rip?.copy(),
        ospf: ospf?.copy(),
        accessLists: {for (final e in accessLists.entries) e.key: e.value.copy()},
        staticNatRules: [for (final r in staticNatRules) r.copy()],
        patRules: [for (final r in patRules) r.copy()],
        ipHosts: Map<String, Ipv4Address>.of(ipHosts),
        domainName: domainName,
        rsaKeyBits: rsaKeyBits,
        sshVersion: sshVersion,
        localUsers: Map<String, String>.of(localUsers),
        vtyTransportInput: vtyTransportInput,
        vtyLoginLocal: vtyLoginLocal,
      );

  Map<String, Object?> toJson() => {
        'hostname': hostname,
        if (enableSecret != null) 'enableSecret': enableSecret,
        if (enablePassword != null) 'enablePassword': enablePassword,
        if (bannerMotd != null) 'bannerMotd': bannerMotd,
        'domainLookup': domainLookup,
        'passwordEncryption': passwordEncryption,
        'interfaces': {for (final e in interfaces.entries) e.key: e.value.toJson()},
        'staticRoutes': [for (final r in staticRoutes) r.toJson()],
        if (defaultGateway != null) 'defaultGateway': defaultGateway.toString(),
        'ipRouting': ipRouting,
        if (host != null) 'host': host!.toJson(),
        'lines': {for (final e in lines.entries) e.key: e.value.toJson()},
        'vlans': {for (final e in vlans.entries) e.key.toString(): e.value},
        'stpPriority': stpPriority,
        'dhcpExcluded': [
          for (final r in dhcpExcluded) [r.$1.toString(), r.$2.toString()],
        ],
        'dhcpPools': [for (final p in dhcpPools) p.toJson()],
        if (services != null) 'services': services!.toJson(),
        if (rip != null) 'rip': rip!.toJson(),
        if (ospf != null) 'ospf': ospf!.toJson(),
        if (accessLists.isNotEmpty)
          'accessLists': {for (final e in accessLists.entries) e.key: e.value.toJson()},
        if (staticNatRules.isNotEmpty)
          'staticNatRules': [for (final r in staticNatRules) r.toJson()],
        if (patRules.isNotEmpty)
          'patRules': [for (final r in patRules) r.toJson()],
        if (ipHosts.isNotEmpty)
          'ipHosts': {for (final e in ipHosts.entries) e.key: e.value.toString()},
        if (domainName != null) 'domainName': domainName,
        if (rsaKeyBits != 0) 'rsaKeyBits': rsaKeyBits,
        if (sshVersion != 2) 'sshVersion': sshVersion,
        if (localUsers.isNotEmpty)
          'localUsers': Map<String, String>.of(localUsers),
        if (vtyTransportInput != 'telnet')
          'vtyTransportInput': vtyTransportInput,
        if (vtyLoginLocal) 'vtyLoginLocal': true,
      };

  factory DeviceConfig.fromJson(Map<String, Object?> json) {
    final rawVlans = _optJsonMap(
      json,
      'vlans',
      fallback: const <String, Object?>{'1': 'default'},
    );
    final vlans = <int, String>{};
    for (final e in rawVlans.entries) {
      final vid = int.tryParse(e.key);
      if (vid == null || vid < 1 || vid > 4094) {
        throw FormatException('Invalid VLAN id "${e.key}"');
      }
      final vName = e.value;
      if (vName is! String) {
        throw FormatException('VLAN "${e.key}" name must be a string');
      }
      vlans[vid] = vName;
    }

    final dhcpExcluded = <(Ipv4Address, Ipv4Address)>[];
    for (final item in _optList(json, 'dhcpExcluded')) {
      if (item is! List || item.length != 2) {
        throw const FormatException('Expected [lowIp, highIp] pair in "dhcpExcluded"');
      }
      final lowRaw = item[0];
      final highRaw = item[1];
      if (lowRaw is! String || highRaw is! String) {
        throw const FormatException('Expected IP strings in "dhcpExcluded"');
      }
      dhcpExcluded.add((Ipv4Address.parse(lowRaw), Ipv4Address.parse(highRaw)));
    }

    final ipHosts = <String, Ipv4Address>{};
    for (final e in _optJsonMap(json, 'ipHosts').entries) {
      if (e.key.trim().isEmpty || e.value is! String) {
        throw FormatException('Invalid ipHosts entry for "${e.key}"');
      }
      ipHosts[e.key] = Ipv4Address.parse(e.value! as String);
    }

    final localUsers = <String, String>{};
    for (final e in _optJsonMap(json, 'localUsers').entries) {
      final pass = e.value;
      if (e.key.trim().isEmpty || pass is! String) {
        throw FormatException('Invalid localUsers entry for "${e.key}"');
      }
      localUsers[e.key] = pass;
    }

    final vtyTransportInput = _optString(json, 'vtyTransportInput') ?? 'telnet';
    const validTransports = {'telnet', 'ssh', 'all', 'none'};
    if (!validTransports.contains(vtyTransportInput)) {
      throw FormatException('Invalid vtyTransportInput "$vtyTransportInput"');
    }

    return DeviceConfig(
      hostname: _reqString(json, 'hostname'),
      enableSecret: _optString(json, 'enableSecret'),
      enablePassword: _optString(json, 'enablePassword'),
      bannerMotd: _optString(json, 'bannerMotd'),
      domainLookup: _optBool(json, 'domainLookup', fallback: true),
      passwordEncryption: _optBool(json, 'passwordEncryption', fallback: false),
      interfaces: _optModelMap(json, 'interfaces', InterfaceConfig.fromJson),
      staticRoutes: _optModelList(json, 'staticRoutes', StaticRoute.fromJson),
      defaultGateway: _optIpv4(json, 'defaultGateway'),
      ipRouting: _optBool(json, 'ipRouting', fallback: false),
      host: json['host'] == null
          ? null
          : HostIpConfig.fromJson(_asJsonMap(json['host'], 'host')),
      lines: _optModelMap(json, 'lines', LineConfig.fromJson),
      vlans: vlans,
      stpPriority: _optInt(json, 'stpPriority', fallback: 32768, min: 0, max: 61440),
      dhcpExcluded: dhcpExcluded,
      dhcpPools: _optModelList(json, 'dhcpPools', DhcpPoolConfig.fromJson),
      services: json['services'] == null
          ? null
          : ServerServicesConfig.fromJson(_asJsonMap(json['services'], 'services')),
      rip: json['rip'] == null
          ? null
          : RipConfig.fromJson(_asJsonMap(json['rip'], 'rip')),
      ospf: json['ospf'] == null
          ? null
          : OspfConfig.fromJson(_asJsonMap(json['ospf'], 'ospf')),
      accessLists: _optModelMap(json, 'accessLists', AccessListConfig.fromJson),
      staticNatRules: _optModelList(json, 'staticNatRules', StaticNatRule.fromJson),
      patRules: _optModelList(json, 'patRules', PatOverloadRule.fromJson),
      ipHosts: ipHosts,
      domainName: _optString(json, 'domainName'),
      rsaKeyBits: _optInt(json, 'rsaKeyBits', fallback: 0, min: 0, max: 16384),
      sshVersion: _optInt(json, 'sshVersion', fallback: 2, min: 1, max: 2),
      localUsers: localUsers,
      vtyTransportInput: vtyTransportInput,
      vtyLoginLocal: _optBool(json, 'vtyLoginLocal', fallback: false),
    );
  }
}
