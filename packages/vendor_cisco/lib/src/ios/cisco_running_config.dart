import 'package:sim_core/sim_core.dart';

/// Renders a clean, authentic Cisco IOS `show running-config` / `show startup-config`
/// text representation directly from a vendor-neutral [DeviceConfig].
class CiscoRunningConfigRenderer {
  CiscoRunningConfigRenderer._();

  static const String _type7Key = 'dsfd;kfoA,.iyewrkldJKDHSUBsgvca69834ncxv9873254k;fg87';

  /// Classic reversible educational Type 7 obfuscation for `service password-encryption`.
  static String obfuscateType7(String plain, {int seed = 2}) {
    final buf = StringBuffer()..write(seed.toString().padLeft(2, '0'));
    var idx = seed;
    for (final unit in plain.codeUnits) {
      final enc = unit ^ _type7Key.codeUnitAt(idx % _type7Key.length);
      buf.write(enc.toRadixString(16).toUpperCase().padLeft(2, '0'));
      idx++;
    }
    return buf.toString();
  }

  /// Renders [config] (defaulting to `device.config`) in Cisco IOS format.
  static String render(DeviceNode device, {DeviceConfig? configOverride}) {
    final cfg = configOverride ?? device.config;
    final b = StringBuffer();
    b.writeln('Building configuration...');
    b.writeln();
    b.writeln('Current configuration:');
    b.writeln('!');
    b.writeln('version 15.1');
    b.writeln(
      cfg.passwordEncryption
          ? 'service password-encryption'
          : 'no service password-encryption',
    );
    b.writeln('!');
    b.writeln('hostname ${cfg.hostname}');
    b.writeln('!');

    if (cfg.enableSecret != null) {
      b.writeln('enable secret 5 \$1\$mERr\$${obfuscateType7(cfg.enableSecret!, seed: 5)}');
    }
    if (cfg.enablePassword != null) {
      if (cfg.passwordEncryption) {
        b.writeln('enable password 7 ${obfuscateType7(cfg.enablePassword!)}');
      } else {
        b.writeln('enable password ${cfg.enablePassword}');
      }
    }
    if (cfg.enableSecret != null || cfg.enablePassword != null) {
      b.writeln('!');
    }

    if (!cfg.domainLookup) {
      b.writeln('no ip domain-lookup');
    }
    if (cfg.domainName != null && cfg.domainName!.isNotEmpty) {
      b.writeln('ip domain-name ${cfg.domainName}');
    }
    if (cfg.rsaKeyBits > 0 || cfg.sshVersion != 2) {
      b.writeln('ip ssh version ${cfg.sshVersion}');
    }
    if (cfg.localUsers.isNotEmpty) {
      final usernames = cfg.localUsers.keys.toList()..sort();
      for (final user in usernames) {
        b.writeln('username $user secret ${cfg.localUsers[user]}');
      }
    }
    if (cfg.ipHosts.isNotEmpty) {
      final hostNames = cfg.ipHosts.keys.toList()..sort();
      for (final name in hostNames) {
        b.writeln('ip host $name ${cfg.ipHosts[name]}');
      }
    }
    if (cfg.ipRouting && device.role == DeviceRole.l3Switch) {
      b.writeln('ip routing');
    }

    // DHCP excluded addresses & pools
    for (final ex in cfg.dhcpExcluded) {
      if (ex.$1 == ex.$2) {
        b.writeln('ip dhcp excluded-address ${ex.$1}');
      } else {
        b.writeln('ip dhcp excluded-address ${ex.$1} ${ex.$2}');
      }
    }
    for (final pool in cfg.dhcpPools) {
      b.writeln('!');
      b.writeln('ip dhcp pool ${pool.name}');
      if (pool.network != null && pool.mask != null) {
        b.writeln(' network ${pool.network} ${pool.mask}');
      }
      if (pool.defaultRouter != null) {
        b.writeln(' default-router ${pool.defaultRouter}');
      }
      if (pool.dnsServer != null) {
        b.writeln(' dns-server ${pool.dnsServer}');
      }
    }

    if (device.role == DeviceRole.l2Switch ||
        device.role == DeviceRole.l3Switch) {
      b.writeln('!');
      b.writeln('spanning-tree mode pvst');
      if (cfg.stpPriority != 32768) {
        b.writeln('spanning-tree vlan 1 priority ${cfg.stpPriority}');
      }
    }

    // Interfaces in canonical order: physical ports first, then logical interfaces.
    final orderedIfaces = <String>[];
    for (final p in device.ports) {
      if (p.media == PortMedia.console) continue;
      if (cfg.interfaces.containsKey(p.name)) orderedIfaces.add(p.name);
      // Include sub-interfaces right after their parent physical port.
      final subs = cfg.interfaces.keys
          .where((k) => k.startsWith('${p.name}.'))
          .toList()
        ..sort();
      orderedIfaces.addAll(subs);
    }
    final remaining = cfg.interfaces.keys
        .where((k) => !orderedIfaces.contains(k) && k != 'Console0')
        .toList()
      ..sort();
    orderedIfaces.addAll(remaining);

    for (final name in orderedIfaces) {
      final iface = cfg.interfaces[name]!;
      final portSpec = device.tryPort(name);
      b.writeln('!');
      b.writeln('interface $name');
      if (iface.description != null && iface.description!.isNotEmpty) {
        b.writeln(' description ${iface.description}');
      }
      if (iface.isSubInterface && iface.dot1qVlan != null) {
        final nativeStr = iface.dot1qNative ? ' native' : '';
        b.writeln(' encapsulation dot1Q ${iface.dot1qVlan}$nativeStr');
      }
      if (device.role == DeviceRole.l2Switch ||
          device.role == DeviceRole.l3Switch) {
        if (!iface.isSvi && !iface.isLoopback) {
          if (iface.isRoutedPort) {
            b.writeln(' no switchport');
          } else {
            if (iface.mode == SwitchportMode.access) {
              b.writeln(' switchport mode access');
            } else if (iface.mode == SwitchportMode.trunk) {
              b.writeln(' switchport mode trunk');
            } else if (iface.mode == SwitchportMode.dynamicDesirable) {
              b.writeln(' switchport mode dynamic desirable');
            }
            if (iface.nonegotiate) {
              b.writeln(' switchport nonegotiate');
            }
            if (iface.accessVlan != 1) {
              b.writeln(' switchport access vlan ${iface.accessVlan}');
            }
            if (iface.nativeVlan != 1) {
              b.writeln(' switchport trunk native vlan ${iface.nativeVlan}');
            }
            if (iface.trunkAllowed != null) {
              final list = (iface.trunkAllowed!.toList()..sort()).join(',');
              b.writeln(' switchport trunk allowed vlan $list');
            }
            if (iface.portFast) {
              b.writeln(' spanning-tree portfast');
            }
            final ps = iface.portSecurity;
            if (ps != null) {
              if (ps.enabled) {
                b.writeln(' switchport port-security');
              }
              if (ps.maxMacAddresses != 1) {
                b.writeln(' switchport port-security maximum ${ps.maxMacAddresses}');
              }
              if (ps.violation != PortSecurityViolation.shutdown) {
                b.writeln(' switchport port-security violation ${ps.violation.name}');
              }
              if (ps.sticky) {
                b.writeln(' switchport port-security mac-address sticky');
              }
              for (final mac in ps.allowedMacs.toList()..sort()) {
                if (ps.sticky) {
                  b.writeln(' switchport port-security mac-address sticky $mac');
                } else {
                  b.writeln(' switchport port-security mac-address $mac');
                }
              }
            }
          }
        }
      }

      if (iface.ipFromDhcp) {
        b.writeln(' ip address dhcp');
      } else if (iface.ip != null && iface.mask != null) {
        b.writeln(' ip address ${iface.ip} ${iface.mask}');
      } else if (device.role == DeviceRole.router ||
          iface.isRoutedPort ||
          iface.isSvi) {
        b.writeln(' no ip address');
      }

      if (iface.helperAddress != null) {
        b.writeln(' ip helper-address ${iface.helperAddress}');
      }
      if (iface.ospfCost != null) {
        b.writeln(' ip ospf cost ${iface.ospfCost}');
      }
      if (iface.ospfPriority != null) {
        b.writeln(' ip ospf priority ${iface.ospfPriority}');
      }
      if (iface.natRole == NatRole.inside) {
        b.writeln(' ip nat inside');
      } else if (iface.natRole == NatRole.outside) {
        b.writeln(' ip nat outside');
      }
      if (iface.aclIn != null) {
        b.writeln(' ip access-group ${iface.aclIn} in');
      }
      if (iface.aclOut != null) {
        b.writeln(' ip access-group ${iface.aclOut} out');
      }
      if (portSpec?.media == PortMedia.serial && iface.clockRate != null) {
        b.writeln(' clock rate ${iface.clockRate}');
      }
      if (!iface.adminUp) {
        b.writeln(' shutdown');
      }
    }

    // Dynamic routing
    if (cfg.rip != null) {
      final rip = cfg.rip!;
      b.writeln('!');
      b.writeln('router rip');
      if (rip.version == 2) b.writeln(' version 2');
      for (final p in rip.passiveInterfaces.toList()..sort()) {
        b.writeln(' passive-interface $p');
      }
      for (final n in rip.networks) {
        b.writeln(' network $n');
      }
      if (rip.defaultInfoOriginate) {
        b.writeln(' default-information originate');
      }
      if (!rip.autoSummary) {
        b.writeln(' no auto-summary');
      }
    }

    if (cfg.ospf != null) {
      final ospf = cfg.ospf!;
      b.writeln('!');
      b.writeln('router ospf ${ospf.processId}');
      if (ospf.routerId != null) {
        b.writeln(' router-id ${ospf.routerId}');
      }
      for (final p in ospf.passiveInterfaces.toList()..sort()) {
        b.writeln(' passive-interface $p');
      }
      for (final n in ospf.networks) {
        b.writeln(' network ${n.network} ${n.wildcard} area ${n.area}');
      }
      if (ospf.defaultInfoOriginate) {
        b.writeln(' default-information originate');
      }
    }

    // Default gateway & static routes
    if (cfg.defaultGateway != null) {
      b.writeln('!');
      b.writeln('ip default-gateway ${cfg.defaultGateway}');
    }
    if (cfg.staticRoutes.isNotEmpty) {
      b.writeln('!');
      for (final r in cfg.staticRoutes) {
        final parts = <String>['ip route', '${r.network}', '${r.mask}'];
        if (r.exitInterface != null) parts.add(r.exitInterface!);
        if (r.nextHop != null) parts.add('${r.nextHop}');
        if (r.ad != 1) parts.add('${r.ad}');
        b.writeln(parts.join(' '));
      }
    }

    if (cfg.staticNatRules.isNotEmpty || cfg.patRules.isNotEmpty) {
      b.writeln('!');
      for (final r in cfg.staticNatRules) {
        b.writeln(
          'ip nat inside source static ${r.insideLocal} ${r.insideGlobal}',
        );
      }
      for (final r in cfg.patRules) {
        b.writeln(
          'ip nat inside source list ${r.aclName} interface ${r.outsideInterface} overload',
        );
      }
    }

    if (cfg.accessLists.isNotEmpty) {
      final keys = cfg.accessLists.keys.toList()..sort(AccessListConfig.compareNames);
      final numberedKeys = [
        for (final k in keys)
          if (cfg.accessLists[k]!.isNumbered) k,
      ];
      final namedKeys = [
        for (final k in keys)
          if (!cfg.accessLists[k]!.isNumbered) k,
      ];
      if (numberedKeys.isNotEmpty) {
        b.writeln('!');
        for (final k in numberedKeys) {
          final acl = cfg.accessLists[k]!;
          final isExt = acl.type == AclType.extended;
          for (final entry in acl.entries) {
            b.writeln('access-list ${acl.name} ${entry.toCiscoLine(isExt)}');
          }
        }
      }
      for (final k in namedKeys) {
        final acl = cfg.accessLists[k]!;
        final isExt = acl.type == AclType.extended;
        b.writeln('!');
        b.writeln('ip access-list ${isExt ? 'extended' : 'standard'} ${acl.name}');
        for (final entry in acl.entries) {
          b.writeln(' ${entry.toCiscoLine(isExt)}');
        }
      }
    }

    if (cfg.bannerMotd != null) {
      b.writeln('!');
      b.writeln('banner motd ^C${cfg.bannerMotd}^C');
    }

    // Lines
    for (final lineName in ['con 0', 'vty 0 4']) {
      final line = cfg.lines[lineName] ?? LineConfig();
      b.writeln('!');
      b.writeln('line $lineName');
      if (line.password != null) {
        if (cfg.passwordEncryption) {
          b.writeln(' password 7 ${obfuscateType7(line.password!)}');
        } else {
          b.writeln(' password ${line.password}');
        }
      }
      if (lineName == 'vty 0 4' && cfg.vtyLoginLocal) {
        b.writeln(' login local');
      } else if (line.login) {
        b.writeln(' login');
      }
      if (lineName == 'vty 0 4' && cfg.vtyTransportInput != 'telnet') {
        b.writeln(' transport input ${cfg.vtyTransportInput}');
      }
    }

    b.writeln('!');
    b.writeln('end');
    return b.toString().trimRight();
  }
}
