import '../net/network_types.dart';
import 'enums.dart';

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

  factory PortSecurityConfig.fromJson(Map<String, Object?> json) => PortSecurityConfig(
        enabled: (json['enabled'] as bool?) ?? false,
        maxMacAddresses: (json['maxMacAddresses'] as int?) ?? 1,
        sticky: (json['sticky'] as bool?) ?? false,
        violation: json['violation'] == null
            ? PortSecurityViolation.shutdown
            : PortSecurityViolation.values.byName(json['violation']! as String),
        allowedMacs: (json['allowedMacs'] as List<Object?>? ?? const []).cast<String>().toSet(),
      );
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

  factory InterfaceConfig.fromJson(Map<String, Object?> json) => InterfaceConfig(
        name: json['name']! as String,
        description: json['description'] as String?,
        adminUp: (json['adminUp'] as bool?) ?? false,
        ip: json['ip'] == null ? null : Ipv4Address.parse(json['ip']! as String),
        mask: json['mask'] == null ? null : SubnetMask.parse(json['mask']! as String),
        macOverride: json['macOverride'] == null ? null : MacAddress.parse(json['macOverride']! as String),
        clockRate: json['clockRate'] as int?,
        isRoutedPort: (json['isRoutedPort'] as bool?) ?? false,
        ipFromDhcp: (json['ipFromDhcp'] as bool?) ?? false,
        helperAddress: json['helperAddress'] == null ? null : Ipv4Address.parse(json['helperAddress']! as String),
        mode: json['mode'] == null
            ? SwitchportMode.dynamicAuto
            : SwitchportMode.values.byName(json['mode']! as String),
        nonegotiate: (json['nonegotiate'] as bool?) ?? false,
        accessVlan: (json['accessVlan'] as int?) ?? 1,
        nativeVlan: (json['nativeVlan'] as int?) ?? 1,
        trunkAllowed: json['trunkAllowed'] == null
            ? null
            : (json['trunkAllowed']! as List<Object?>).cast<int>().toSet(),
        portFast: (json['portFast'] as bool?) ?? false,
        dot1qVlan: json['dot1qVlan'] as int?,
        dot1qNative: (json['dot1qNative'] as bool?) ?? false,
        aclIn: json['aclIn'] as String?,
        aclOut: json['aclOut'] as String?,
        natRole: json['natRole'] == null
            ? NatRole.none
            : NatRole.values.byName(json['natRole']! as String),
        portSecurity: json['portSecurity'] == null
            ? null
            : PortSecurityConfig.fromJson((json['portSecurity']! as Map).cast<String, Object?>()),
        ospfCost: json['ospfCost'] as int?,
        ospfPriority: json['ospfPriority'] as int?,
      );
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
        dhcp: (json['dhcp'] as bool?) ?? false,
        gateway: json['gateway'] == null ? null : Ipv4Address.parse(json['gateway']! as String),
        dns: json['dns'] == null ? null : Ipv4Address.parse(json['dns']! as String),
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
        network: Ipv4Address.parse(json['network']! as String),
        mask: SubnetMask.parse(json['mask']! as String),
        nextHop: json['nextHop'] == null ? null : Ipv4Address.parse(json['nextHop']! as String),
        exitInterface: json['exitInterface'] as String?,
        ad: (json['ad'] as int?) ?? 1,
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
        password: json['password'] as String?,
        login: (json['login'] as bool?) ?? false,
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
        id: json['id']! as String,
        x: (json['x']! as num).toDouble(),
        y: (json['y']! as num).toDouble(),
        text: json['text']! as String,
        colorHex: (json['colorHex'] as String?) ?? '#FFF59D',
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
        name: json['name']! as String,
        network: json['network'] == null ? null : Ipv4Address.parse(json['network']! as String),
        mask: json['mask'] == null ? null : SubnetMask.parse(json['mask']! as String),
        defaultRouter: json['defaultRouter'] == null ? null : Ipv4Address.parse(json['defaultRouter']! as String),
        dnsServer: json['dnsServer'] == null ? null : Ipv4Address.parse(json['dnsServer']! as String),
        startIp: json['startIp'] == null ? null : Ipv4Address.parse(json['startIp']! as String),
        maxUsers: (json['maxUsers'] as int?) ?? 254,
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
        name: json['name']! as String,
        type: DnsRecordType.values.byName(json['type']! as String),
        value: json['value']! as String,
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

  factory ServerServicesConfig.fromJson(Map<String, Object?> json) => ServerServicesConfig(
        dhcpEnabled: (json['dhcpEnabled'] as bool?) ?? false,
        dnsEnabled: (json['dnsEnabled'] as bool?) ?? false,
        httpEnabled: (json['httpEnabled'] as bool?) ?? true,
        dnsRecords: [
          for (final r in (json['dnsRecords'] as List<Object?>? ?? const []))
            DnsRecord.fromJson((r! as Map).cast<String, Object?>()),
        ],
        httpPages: ((json['httpPages'] as Map?)?.cast<String, String>()) ??
            {'/index.html': '<html><body><h1>Android Packet Tracer Beta</h1></body></html>'},
      );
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
        version: (json['version'] as int?) ?? 1,
        autoSummary: (json['autoSummary'] as bool?) ?? true,
        defaultInfoOriginate: (json['defaultInfoOriginate'] as bool?) ?? false,
        networks: [
          for (final n in (json['networks'] as List<Object?>? ?? const []))
            Ipv4Address.parse(n! as String),
        ],
        passiveInterfaces: (json['passiveInterfaces'] as List<Object?>? ?? const []).cast<String>().toSet(),
      );
}

final class OspfNetworkStatement {
  final Ipv4Address network;
  final Ipv4Address wildcard;
  final int area;

  const OspfNetworkStatement({required this.network, required this.wildcard, required this.area});

  Map<String, Object?> toJson() => {'network': network.toString(), 'wildcard': wildcard.toString(), 'area': area};

  factory OspfNetworkStatement.fromJson(Map<String, Object?> json) => OspfNetworkStatement(
        network: Ipv4Address.parse(json['network']! as String),
        wildcard: Ipv4Address.parse(json['wildcard']! as String),
        area: json['area']! as int,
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
        processId: json['processId']! as int,
        routerId: json['routerId'] == null ? null : Ipv4Address.parse(json['routerId']! as String),
        defaultInfoOriginate: (json['defaultInfoOriginate'] as bool?) ?? false,
        networks: [
          for (final n in (json['networks'] as List<Object?>? ?? const []))
            OspfNetworkStatement.fromJson((n! as Map).cast<String, Object?>()),
        ],
        passiveInterfaces: (json['passiveInterfaces'] as List<Object?>? ?? const []).cast<String>().toSet(),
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
        action: AclAction.values.byName(json['action']! as String),
        protocol: json['protocol'] == null
            ? AclProtocol.ip
            : AclProtocol.values.byName(json['protocol']! as String),
        srcIp: json['srcIp'] == null ? null : Ipv4Address.parse(json['srcIp']! as String),
        srcWildcard: json['srcWildcard'] == null ? null : Ipv4Address.parse(json['srcWildcard']! as String),
        dstIp: json['dstIp'] == null ? null : Ipv4Address.parse(json['dstIp']! as String),
        dstWildcard: json['dstWildcard'] == null ? null : Ipv4Address.parse(json['dstWildcard']! as String),
        dstPortEq: json['dstPortEq'] as int?,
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
        name: json['name']! as String,
        type: AclType.values.byName(json['type']! as String),
        entries: [
          for (final e in (json['entries'] as List<Object?>? ?? const []))
            AclEntry.fromJson((e! as Map).cast<String, Object?>()),
        ],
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
        insideLocal: Ipv4Address.parse(json['insideLocal']! as String),
        insideGlobal: Ipv4Address.parse(json['insideGlobal']! as String),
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
        aclName: json['aclName']! as String,
        outsideInterface: json['outsideInterface']! as String,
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
    final rawIfaces = (json['interfaces'] as Map? ?? const {}).cast<String, Object?>();
    final rawLines = (json['lines'] as Map? ?? const {}).cast<String, Object?>();
    final rawVlans = (json['vlans'] as Map? ?? const {'1': 'default'}).cast<String, Object?>();
    final rawAcls = (json['accessLists'] as Map? ?? const {}).cast<String, Object?>();
    final rawIpHosts = (json['ipHosts'] as Map? ?? const {}).cast<String, Object?>();
    final rawLocalUsers = (json['localUsers'] as Map? ?? const {}).cast<String, Object?>();
    return DeviceConfig(
      hostname: json['hostname']! as String,
      enableSecret: json['enableSecret'] as String?,
      enablePassword: json['enablePassword'] as String?,
      bannerMotd: json['bannerMotd'] as String?,
      domainLookup: (json['domainLookup'] as bool?) ?? true,
      passwordEncryption: (json['passwordEncryption'] as bool?) ?? false,
      interfaces: {
        for (final e in rawIfaces.entries)
          e.key: InterfaceConfig.fromJson((e.value! as Map).cast<String, Object?>()),
      },
      staticRoutes: [
        for (final r in (json['staticRoutes'] as List<Object?>? ?? const []))
          StaticRoute.fromJson((r! as Map).cast<String, Object?>()),
      ],
      defaultGateway: json['defaultGateway'] == null ? null : Ipv4Address.parse(json['defaultGateway']! as String),
      ipRouting: (json['ipRouting'] as bool?) ?? false,
      host: json['host'] == null ? null : HostIpConfig.fromJson((json['host']! as Map).cast<String, Object?>()),
      lines: {
        for (final e in rawLines.entries)
          e.key: LineConfig.fromJson((e.value! as Map).cast<String, Object?>()),
      },
      vlans: {for (final e in rawVlans.entries) int.parse(e.key): e.value! as String},
      stpPriority: (json['stpPriority'] as int?) ?? 32768,
      dhcpExcluded: [
        for (final r in (json['dhcpExcluded'] as List<Object?>? ?? const []))
          (
            Ipv4Address.parse((r! as List<Object?>)[0]! as String),
            Ipv4Address.parse(r[1]! as String),
          ),
      ],
      dhcpPools: [
        for (final p in (json['dhcpPools'] as List<Object?>? ?? const []))
          DhcpPoolConfig.fromJson((p! as Map).cast<String, Object?>()),
      ],
      services: json['services'] == null
          ? null
          : ServerServicesConfig.fromJson((json['services']! as Map).cast<String, Object?>()),
      rip: json['rip'] == null ? null : RipConfig.fromJson((json['rip']! as Map).cast<String, Object?>()),
      ospf: json['ospf'] == null ? null : OspfConfig.fromJson((json['ospf']! as Map).cast<String, Object?>()),
      accessLists: {
        for (final e in rawAcls.entries)
          e.key: AccessListConfig.fromJson((e.value! as Map).cast<String, Object?>()),
      },
      staticNatRules: [
        for (final r in (json['staticNatRules'] as List<Object?>? ?? const []))
          StaticNatRule.fromJson((r! as Map).cast<String, Object?>()),
      ],
      patRules: [
        for (final r in (json['patRules'] as List<Object?>? ?? const []))
          PatOverloadRule.fromJson((r! as Map).cast<String, Object?>()),
      ],
      ipHosts: {
        for (final e in rawIpHosts.entries)
          e.key: Ipv4Address.parse(e.value! as String),
      },
      domainName: json['domainName'] as String?,
      rsaKeyBits: (json['rsaKeyBits'] as int?) ?? 0,
      sshVersion: (json['sshVersion'] as int?) ?? 2,
      localUsers: {
        for (final e in rawLocalUsers.entries) e.key: e.value! as String,
      },
      vtyTransportInput: (json['vtyTransportInput'] as String?) ?? 'telnet',
      vtyLoginLocal: (json['vtyLoginLocal'] as bool?) ?? false,
    );
  }
}
