import 'dart:async';

import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';

import 'cisco_interface_parser.dart';
import 'cisco_ios_dialect.dart';
import 'cisco_running_config.dart';

/// Builds User EXEC and Privileged EXEC command trees for [CiscoIosDialect].
class CiscoExecCommands {
  CiscoExecCommands._();

  static CommandTree buildUserExec(CiscoIosDialect d) => CommandTree([
    CommandNode.keyword(
      'enable',
      help: 'Turn on privileged commands',
      handler: (_, _) => d.handleEnable(),
    ),
    CommandNode.keyword(
      'exit',
      help: 'Exit from the EXEC',
      handler: (_, _) => d.handleLogout(),
    ),
    CommandNode.keyword(
      'logout',
      help: 'Exit from the EXEC',
      handler: (_, _) => d.handleLogout(),
    ),
    _pingNode(d),
    _tracerouteNode(d),
    _telnetNode(d),
    CommandNode.keyword(
      'show',
      help: 'Show running system information',
      children: _commonShowChildren(d),
    ),
  ]);

  static CommandTree buildPrivExec(CiscoIosDialect d) => CommandTree([
    CommandNode.keyword(
      'disable',
      help: 'Turn off privileged commands',
      handler: (_, _) {
        d.mode = IosMode.userExec;
        return '';
      },
    ),
    CommandNode.keyword(
      'configure',
      help: 'Enter configuration mode',
      children: [
        CommandNode.keyword(
          'terminal',
          help: 'Configure from the terminal',
          handler: (_, _) {
            d.mode = IosMode.globalConfig;
            return 'Enter configuration commands, one per line.  End with CNTL/Z.';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'exit',
      help: 'Exit from the EXEC',
      handler: (_, _) => d.handleLogout(),
    ),
    CommandNode.keyword(
      'logout',
      help: 'Exit from the EXEC',
      handler: (_, _) => d.handleLogout(),
    ),
    _pingNode(d),
    _tracerouteNode(d),
    _telnetNode(d),
    CommandNode.keyword(
      'show',
      help: 'Show running system information',
      children: [
        ..._commonShowChildren(d),
        CommandNode.keyword(
          'running-config',
          help: 'Current operating configuration',
          handler: (_, _) => CiscoRunningConfigRenderer.render(d.device),
        ),
        CommandNode.keyword(
          'startup-config',
          help: 'Contents of startup configuration',
          handler: (_, _) {
            final startup = d.device.startupConfig;
            if (startup == null) {
              return 'startup-config is not present';
            }
            return CiscoRunningConfigRenderer.render(
              d.device,
              configOverride: startup,
            );
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'copy',
      help: 'Copy from one file to another',
      children: [
        CommandNode.keyword(
          'running-config',
          help: 'Copy from current system configuration',
          children: [
            CommandNode.keyword(
              'startup-config',
              help: 'Copy to startup configuration',
              handler: (_, _) {
                d.device.saveStartup();
                return 'Building configuration...\n[OK]';
              },
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'write',
      help: 'Write running configuration to memory',
      handler: (_, _) {
        d.device.saveStartup();
        return 'Building configuration...\n[OK]';
      },
      children: [
        CommandNode.keyword(
          'memory',
          help: 'Write to NV memory',
          handler: (_, _) {
            d.device.saveStartup();
            return 'Building configuration...\n[OK]';
          },
        ),
        CommandNode.keyword(
          'erase',
          help: 'Erase NV memory',
          handler: (_, _) {
            d.device.eraseStartup();
            return 'Erasing the nvram filesystem will remove all configuration files!\n[OK]\nErase of nvram: complete';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'erase',
      help: 'Erase a filesystem',
      children: [
        CommandNode.keyword(
          'startup-config',
          help: 'Erase contents of configuration memory',
          handler: (_, _) {
            d.device.eraseStartup();
            return 'Erasing the nvram filesystem will remove all configuration files!\n[OK]\nErase of nvram: complete';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'reload',
      help: 'Halt and perform a cold restart',
      handler: (_, _) => d.handleReload(),
    ),
    CommandNode.keyword(
      'clear',
      help: 'Reset functions',
      children: [
        CommandNode.keyword(
          'arp-cache',
          help: 'Clear the entire ARP cache',
          handler: (_, _) {
            d.device.runtime.arp.clear();
            return '';
          },
        ),
        CommandNode.keyword(
          'mac',
          help: 'MAC forwarding table',
          children: [
            CommandNode.keyword(
              'address-table',
              help: 'Clear MAC address table entries',
              children: [
                CommandNode.keyword(
                  'dynamic',
                  help: 'Clear dynamic MAC entries',
                  handler: (_, _) {
                    d.device.runtime.cam.removeWhere((_, v) => !v.isStatic);
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'ip',
          help: 'Clear IP state',
          children: [
            CommandNode.keyword(
              'nat',
              help: 'Clear NAT',
              children: [
                CommandNode.keyword(
                  'translation',
                  help: 'Delete dynamic translation',
                  children: [
                    CommandNode.keyword(
                      '*',
                      help: 'Delete all dynamic translations',
                      handler: (_, _) {
                        d.device.runtime.natTranslations.removeWhere(
                          (e) => !e.isStatic,
                        );
                        return '';
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ]);

  static CommandNode _pingNode(CiscoIosDialect d) => CommandNode.keyword(
    'ping',
    help: 'Send echo messages',
    children: [
      CommandNode.arg(
        'target',
        kind: ArgKind.ipv4,
        help: 'Destination IPv4 address',
        handler: (ctx, args) =>
            _startPing(d, ctx.userData! as TerminalSession, args['target']!, 5),
        children: [
          CommandNode.keyword(
            'repeat',
            help: 'Specify repeat count',
            children: [
              CommandNode.arg(
                'count',
                kind: ArgKind.integer,
                minInt: 1,
                maxInt: 100,
                help: 'Repeat count',
                handler: (ctx, args) => _startPing(
                  d,
                  ctx.userData! as TerminalSession,
                  args['target']!,
                  int.parse(args['count']!),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  static CommandNode _tracerouteNode(CiscoIosDialect d) => CommandNode.keyword(
    'traceroute',
    help: 'Trace route to destination',
    children: [
      CommandNode.arg(
        'target',
        kind: ArgKind.ipv4,
        help: 'Destination IPv4 address',
        handler: (ctx, args) =>
            _startTraceroute(d, ctx.userData! as TerminalSession, args['target']!),
      ),
    ],
  );

  static CommandNode _telnetNode(CiscoIosDialect d) => CommandNode.keyword(
    'telnet',
    help: 'Open a telnet connection',
    children: [
      CommandNode.arg(
        'target',
        kind: ArgKind.ipv4,
        help: 'IPv4 address of remote host',
        handler: (ctx, args) =>
            _startTelnet(d, ctx.userData! as TerminalSession, args['target']!),
      ),
    ],
  );

  static List<CommandNode> _commonShowChildren(CiscoIosDialect d) => [
    CommandNode.keyword(
      'ip',
      help: 'IP information',
      children: [
        CommandNode.keyword(
          'interface',
          help: 'IP interface status and configuration',
          children: [
            CommandNode.keyword(
              'brief',
              help: 'Brief summary of IP status and configuration',
              handler: (_, _) => showIpInterfaceBrief(d.device),
            ),
          ],
        ),
        CommandNode.keyword(
          'route',
          help: 'IP routing table',
          handler: (_, _) => showIpRoute(d.device, d.topology),
        ),
        CommandNode.keyword(
          'ospf',
          help: 'OSPF information',
          children: [
            CommandNode.keyword(
              'neighbor',
              help: 'Neighbor list',
              handler: (_, _) => showIpOspfNeighbor(d.device, d.engine.clockMs),
            ),
          ],
        ),
        CommandNode.keyword(
          'protocols',
          help: 'IP routing protocol process parameters and statistics',
          handler: (_, _) => showIpProtocols(d.device),
        ),
        CommandNode.keyword(
          'dhcp',
          help: 'Show items in the DHCP database',
          children: [
            CommandNode.keyword(
              'binding',
              help: 'DHCP address bindings',
              handler: (_, _) => showIpDhcpBinding(d.device),
            ),
          ],
        ),
        CommandNode.keyword(
          'access-lists',
          help: 'List IP access lists',
          handler: (_, _) => showAccessLists(d.device),
          children: [
            CommandNode.arg(
              'name',
              help: 'Access list number or name',
              handler: (_, args) => showAccessLists(d.device, filter: args['name']),
            ),
          ],
        ),
        CommandNode.keyword(
          'nat',
          help: 'NAT information',
          children: [
            CommandNode.keyword(
              'translations',
              help: 'Translation entries',
              handler: (_, _) => showIpNatTranslations(d.device, d.engine.clockMs),
            ),
            CommandNode.keyword(
              'statistics',
              help: 'Translation statistics',
              handler: (_, _) => showIpNatStatistics(d.device, d.engine.clockMs),
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'interfaces',
      help: 'Interface status and configuration',
      handler: (_, _) => showInterfaces(d.device, null),
      children: [
        CommandNode.keyword(
          'trunk',
          help: 'Show interface trunking information',
          handler: (_, _) => showInterfacesTrunk(d.device),
        ),
        CommandNode.rest(
          'ifSpec',
          help: 'Specific interface',
          handler: (_, args) {
            final resolved = CiscoInterfaceParser.resolve(
              d.device,
              args['ifSpec']!,
            );
            if (resolved == null) {
              return "% Invalid input detected at '^' marker.";
            }
            return showInterfaces(d.device, resolved);
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'vlan',
      help: 'VTP VLAN status',
      handler: (_, _) => showVlanBrief(d.device),
      children: [
        CommandNode.keyword(
          'brief',
          help: 'VTP all VLAN status in brief',
          handler: (_, _) => showVlanBrief(d.device),
        ),
      ],
    ),
    CommandNode.keyword(
      'spanning-tree',
      help: 'Spanning tree topology',
      handler: (_, _) => showSpanningTree(d.device),
    ),
    CommandNode.keyword(
      'cdp',
      help: 'CDP information',
      children: [
        CommandNode.keyword(
          'neighbors',
          help: 'CDP neighbor entries',
          handler: (_, _) => showCdpNeighbors(d.device, d.topology, d.engine.clockMs),
        ),
      ],
    ),
    CommandNode.keyword(
      'arp',
      help: 'ARP table',
      handler: (_, _) => showArp(d.device, d.engine.clockMs),
    ),
    CommandNode.keyword(
      'mac',
      help: 'MAC configuration',
      children: [
        CommandNode.keyword(
          'address-table',
          help: 'MAC forwarding table',
          handler: (_, _) => showMacAddressTable(d.device),
        ),
      ],
    ),
    CommandNode.keyword(
      'access-lists',
      help: 'List access lists',
      handler: (_, _) => showAccessLists(d.device),
      children: [
        CommandNode.arg(
          'name',
          help: 'Access list number or name',
          handler: (_, args) => showAccessLists(d.device, filter: args['name']),
        ),
      ],
    ),
    CommandNode.keyword(
      'version',
      help: 'System hardware and software status',
      handler: (_, _) => showVersion(d.device),
    ),
  ];

  static String _startPing(
    CiscoIosDialect d,
    TerminalSession session,
    String targetStr,
    int count,
  ) {
    final target = Ipv4Address.parse(targetStr);
    final pingJob = d.engine.startPing(
      d.device.id,
      target,
      count: count,
      iosStyle: true,
    );
    late final StreamSubscription<String> sub;
    final cliJob = CliJob(
      onCancel: () {
        pingJob.cancel();
        sub.cancel();
      },
    );
    cliJob.emitLine('Type escape sequence to abort.');
    cliJob.emitLine(
      'Sending $count, 100-byte ICMP Echos to $target, timeout is 2 seconds:',
    );
    cliJob.emitLine('');

    sub = pingJob.lineStream.listen(
      (token) => cliJob.emitInline(token),
      onDone: () {
        final r = pingJob.result;
        final pct = r.sent == 0 ? 0 : ((r.received * 100) ~/ r.sent);
        final validRtts = r.rttsMs.whereType<int>().toList();
        if (validRtts.isEmpty) {
          cliJob.emitLine('Success rate is $pct percent (${r.received}/${r.sent})');
        } else {
          validRtts.sort();
          final minRtt = validRtts.first;
          final maxRtt = validRtts.last;
          final avgRtt =
              validRtts.reduce((a, b) => a + b) ~/ validRtts.length;
          cliJob.emitLine(
            'Success rate is $pct percent (${r.received}/${r.sent}), '
            'round-trip min/avg/max = $minRtt/$avgRtt/$maxRtt ms',
          );
        }
        cliJob.complete();
      },
    );

    session.startJob(cliJob);
    return '';
  }

  static String _startTraceroute(
    CiscoIosDialect d,
    TerminalSession session,
    String targetStr,
  ) {
    final target = Ipv4Address.parse(targetStr);
    final traceJob = d.engine.startTraceroute(d.device.id, target);
    late final StreamSubscription<String> sub;
    final cliJob = CliJob(
      onCancel: () {
        traceJob.cancel();
        sub.cancel();
      },
    );
    cliJob.emitLine('Type escape sequence to abort.');
    cliJob.emitLine('Tracing the route to $target');
    cliJob.emitLine('');

    sub = traceJob.lineStream.listen(
      (line) => cliJob.emitLine(line),
      onDone: () => cliJob.complete(),
    );

    session.startJob(cliJob);
    return '';
  }

  static String _startTelnet(
    CiscoIosDialect d,
    TerminalSession session,
    String targetStr,
  ) {
    final targetIp = Ipv4Address.parse(targetStr);
    final probe = d.engine.startTelnetProbe(d.device.id, targetIp);
    late final StreamSubscription<String> sub;
    final cliJob = CliJob(
      onCancel: () {
        probe.cancel();
        sub.cancel();
      },
    );
    cliJob.emitLine('Trying $targetIp ...');
    sub = probe.lineStream.listen(
      (_) {},
      onDone: () {
        if (!probe.connected || probe.targetDeviceId == null) {
          cliJob.emitLine(probe.error ?? '% Connection timed out; remote host not responding');
          cliJob.complete();
          return;
        }
        final targetDev = d.topology.devices[probe.targetDeviceId!];
        if (targetDev == null) {
          cliJob.emitLine('% Connection closed by foreign host');
          cliJob.complete();
          return;
        }
        final vty = targetDev.config.lines['vty 0 4'] ?? LineConfig();
        if (vty.login && (vty.password == null || vty.password!.isEmpty)) {
          cliJob.emitLine('Open');
          cliJob.emitLine('Password required, but none set');
          cliJob.emitLine('[Connection to $targetIp closed by foreign host]');
          cliJob.complete();
          return;
        }
        cliJob.emitLine('Open');
        if (vty.login) {
          cliJob.emitLine('');
          cliJob.emitLine('User Access Verification');
        }
        d.attachTelnet(
          CiscoIosDialect(
            device: targetDev,
            topology: d.topology,
            engine: d.engine,
            isTelnetSession: true,
            requireVtyPassword: vty.login ? vty.password : null,
          ),
        );
        cliJob.complete();
      },
    );
    session.startJob(cliJob);
    return '';
  }

  static String showIpInterfaceBrief(DeviceNode device) {
    final b = StringBuffer();
    b.writeln(
      '${'Interface'.padRight(23)}'
      '${'IP-Address'.padRight(16)}'
      '${'OK?'.padRight(4)}'
      '${'Method'.padRight(7)}'
      '${'Status'.padRight(22)}'
      'Protocol',
    );

    final ordered = _orderedInterfaceNames(device);
    for (final name in ordered) {
      final cfg = device.config.interfaces[name]!;
      final st = device.runtime.portState(name);
      final ipStr = cfg.ip?.toString() ?? 'unassigned';
      final method = cfg.ipFromDhcp
          ? 'DHCP'
          : (cfg.ip != null ? 'manual' : 'unset');
      final status = !cfg.adminUp
          ? 'administratively down'
          : (st.carrierUp ? 'up' : 'down');
      final proto = st.lineProtocolUp ? 'up' : 'down';
      b.writeln(
        '${name.padRight(23)}'
        '${ipStr.padRight(16)}'
        '${'YES'.padRight(4)}'
        '${method.padRight(7)}'
        '${status.padRight(22)}'
        '$proto',
      );
    }
    return b.toString().trimRight();
  }

  static String showIpRoute(DeviceNode device, Topology topology) {
    final table = RoutingTable.buildFor(device, topology);
    final b = StringBuffer();
    b.writeln('Codes: L - local, C - connected, S - static, R - RIP, O - OSPF');
    b.writeln('       * - candidate default');
    b.writeln();

    RouteEntry? defaultRoute;
    for (final e in table.entries) {
      if (e.network == Ipv4Address.zero && e.mask.prefixLength == 0) {
        defaultRoute = e;
        break;
      }
    }
    if (defaultRoute == null) {
      b.writeln('Gateway of last resort is not set');
    } else {
      final via = defaultRoute.nextHop?.toString() ?? '0.0.0.0';
      b.writeln('Gateway of last resort is $via to network 0.0.0.0');
    }

    if (table.entries.isEmpty) {
      return b.toString().trimRight();
    }
    b.writeln();

    // Build printable records including `/32` Local entries for active connected interfaces.
    final lines = <({Ipv4Address net, int prefix, String text})>[];
    for (final e in table.entries) {
      final isDefault = e.network == Ipv4Address.zero && e.mask.prefixLength == 0;
      final baseCode = switch (e.source) {
        RouteSource.connected => 'C',
        RouteSource.staticRoute => 'S',
        RouteSource.rip => 'R',
        RouteSource.ospf => 'O',
      };
      final code = isDefault ? '$baseCode*' : baseCode;
      final cidr = '${e.network}/${e.mask.prefixLength}';

      if (e.source == RouteSource.connected) {
        lines.add((
          net: e.network,
          prefix: e.mask.prefixLength,
          text: '${code.padRight(5)}$cidr is directly connected, ${e.egressInterface}',
        ));
        final ifaceCfg = device.config.interfaces[e.egressInterface];
        if (ifaceCfg?.ip != null) {
          lines.add((
            net: ifaceCfg!.ip!,
            prefix: 32,
            text:
                '${'L'.padRight(5)}${ifaceCfg.ip}/32 is directly connected, ${e.egressInterface}',
          ));
        }
      } else {
        final metricPart = '[${e.adminDistance}/${e.metric}]';
        final viaPart = e.nextHop != null
            ? (e.egressInterface != null
                ? 'via ${e.nextHop}, ${e.egressInterface}'
                : 'via ${e.nextHop}')
            : 'is directly connected, ${e.egressInterface}';
        lines.add((
          net: e.network,
          prefix: e.mask.prefixLength,
          text: '${code.padRight(5)}$cidr $metricPart $viaPart',
        ));
      }
    }

    lines.sort((a, b) {
      final c = a.net.compareTo(b.net);
      if (c != 0) return c;
      return a.prefix.compareTo(b.prefix);
    });
    for (final l in lines) {
      b.writeln(l.text);
    }
    return b.toString().trimRight();
  }

  static String showInterfaces(DeviceNode device, String? onlyName) {
    final names = onlyName != null ? [onlyName] : _orderedInterfaceNames(device);
    final b = StringBuffer();
    for (final name in names) {
      final cfg = device.config.interfaces[name];
      if (cfg == null) continue;
      final st = device.runtime.portState(name);
      final status = !cfg.adminUp
          ? 'administratively down'
          : (st.carrierUp ? 'up' : 'down');
      final proto = st.lineProtocolUp ? 'up' : 'down';
      final spec = device.tryPort(name);
      final bwKbps = (spec?.bandwidthBps ?? 1000000000) ~/ 1000;
      b.writeln('$name is $status, line protocol is $proto');
      if (spec?.media == PortMedia.serial) {
        b.writeln('  Hardware is HD64570 Serial, encapsulation HDLC');
      } else {
        b.writeln(
          '  Hardware is Ethernet, address is ${device.macFor(name).toCiscoString()}',
        );
      }
      if (cfg.description != null) {
        b.writeln('  Description: ${cfg.description}');
      }
      if (cfg.ip != null && cfg.mask != null) {
        b.writeln('  Internet address is ${cfg.ip}/${cfg.mask!.prefixLength}');
      }
      b.writeln('  MTU 1500 bytes, BW $bwKbps Kbit/sec');
      b.writeln(
        '  ${st.rxPackets} packets input, ${st.txPackets} packets output',
      );
    }
    return b.toString().trimRight();
  }

  static String showArp(DeviceNode device, int nowMs) {
    final b = StringBuffer();
    b.writeln(
      'Protocol  Address          Age (min)  Hardware Addr   Type   Interface',
    );
    // Include own active interfaces with '-' age, like real Cisco IOS.
    for (final name in _orderedInterfaceNames(device)) {
      final cfg = device.config.interfaces[name]!;
      final st = device.runtime.portState(name);
      final spec = device.tryPort(name);
      if (cfg.ip != null &&
          st.lineProtocolUp &&
          spec?.media != PortMedia.serial) {
        b.writeln(
          '${'Internet'.padRight(10)}'
          '${cfg.ip.toString().padRight(17)}'
          '${'-'.padRight(11)}'
          '${device.macFor(name).toCiscoString().padRight(16)}'
          '${'ARPA'.padRight(7)}'
          '$name',
        );
      }
    }
    final entries = device.runtime.arp.values.toList()
      ..sort((a, b) => a.ip.compareTo(b.ip));
    for (final e in entries) {
      final remainingMs = (e.expiresAtMs - nowMs).clamp(0, SimConstants.arpCacheTtlMs);
      final ageMin = ((SimConstants.arpCacheTtlMs - remainingMs) ~/ 60000)
          .clamp(0, 240);
      b.writeln(
        '${'Internet'.padRight(10)}'
        '${e.ip.toString().padRight(17)}'
        '${ageMin.toString().padRight(11)}'
        '${e.mac.toCiscoString().padRight(16)}'
        '${'ARPA'.padRight(7)}'
        '${e.interfaceName}',
      );
    }
    return b.toString().trimRight();
  }

  static String showMacAddressTable(DeviceNode device) {
    final b = StringBuffer();
    b.writeln('          Mac Address Table');
    b.writeln('-------------------------------------------');
    b.writeln('Vlan    Mac Address       Type        Ports');
    b.writeln('----    -----------       --------    -----');
    final entries = device.runtime.cam.values.toList()
      ..sort((a, b) {
        final v = a.vlanId.compareTo(b.vlanId);
        if (v != 0) return v;
        return a.mac.toCiscoString().compareTo(b.mac.toCiscoString());
      });
    for (final e in entries) {
      final type = e.isStatic ? 'STATIC' : 'DYNAMIC';
      b.writeln(
        '${e.vlanId.toString().padLeft(4)}    '
        '${e.mac.toCiscoString().padRight(18)}'
        '${type.padRight(12)}'
        '${CiscoInterfaceParser.abbreviate(e.portName)}',
      );
    }
    return b.toString().trimRight();
  }

  static String showIpDhcpBinding(DeviceNode device) {
    final b = StringBuffer();
    b.writeln('IP address       Client-ID/              Lease expiration        Type');
    b.writeln('                 Hardware address');
    final bindings = device.runtime.dhcpBindings.values.toList()
      ..sort((a, b) => a.ip.compareTo(b.ip));
    for (final bind in bindings) {
      b.writeln(
        '${bind.ip.toString().padRight(17)}'
        '${bind.clientMac.toCiscoString().padRight(24)}'
        '${'--'.padRight(24)}'
        'Automatic',
      );
    }
    return b.toString().trimRight();
  }

  static String showVlanBrief(DeviceNode device) {
    final b = StringBuffer();
    b.writeln('VLAN Name                             Status    Ports');
    b.writeln('---- -------------------------------- --------- -------------------------------');
    final ids = device.config.vlans.keys.toList()..sort();
    for (final vid in ids) {
      final name = device.config.vlans[vid]!;
      final memberPorts = <String>[];
      for (final p in device.ports) {
        if (p.media != PortMedia.copper) continue;
        final cfg = device.config.interfaces[p.name];
        if (cfg == null || cfg.isRoutedPort) continue;
        final st = device.runtime.portState(p.name);
        if (cfg.mode == SwitchportMode.trunk ||
            st.switchMode == OperationalSwitchMode.trunk) {
          continue;
        }
        if (cfg.accessVlan == vid) {
          memberPorts.add(CiscoInterfaceParser.abbreviate(p.name));
        }
      }
      final prefix =
          '${vid.toString().padRight(5)}${name.padRight(33)}${'active'.padRight(10)}';
      if (memberPorts.isEmpty) {
        b.writeln(prefix.trimRight());
      } else {
        for (var i = 0; i < memberPorts.length; i += 4) {
          final chunk = memberPorts.skip(i).take(4).join(', ');
          if (i == 0) {
            b.writeln('$prefix$chunk');
          } else {
            b.writeln('${' ' * 48}$chunk');
          }
        }
      }
    }
    return b.toString().trimRight();
  }

  static String showInterfacesTrunk(DeviceNode device) {
    final trunks = <String>[];
    for (final p in device.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = device.config.interfaces[p.name];
      if (cfg == null || cfg.isRoutedPort) continue;
      final st = device.runtime.portState(p.name);
      if (st.switchMode == OperationalSwitchMode.trunk) {
        trunks.add(p.name);
      }
    }
    if (trunks.isEmpty) return '';
    final b = StringBuffer();
    b.writeln('Port        Mode         Encapsulation  Status        Native vlan');
    for (final name in trunks) {
      final cfg = device.config.interfaces[name]!;
      final modeStr = switch (cfg.mode) {
        SwitchportMode.trunk => 'on',
        SwitchportMode.dynamicDesirable => 'desirable',
        SwitchportMode.dynamicAuto => 'auto',
        SwitchportMode.access => 'off',
      };
      b.writeln(
        '${CiscoInterfaceParser.abbreviate(name).padRight(12)}'
        '${modeStr.padRight(13)}'
        '${'802.1q'.padRight(15)}'
        '${'trunking'.padRight(14)}'
        '${cfg.nativeVlan}',
      );
    }
    b.writeln();
    b.writeln('Port        Vlans allowed on trunk');
    for (final name in trunks) {
      final cfg = device.config.interfaces[name]!;
      final allowed = cfg.trunkAllowed == null
          ? '1-1005'
          : (cfg.trunkAllowed!.toList()..sort()).join(',');
      b.writeln('${CiscoInterfaceParser.abbreviate(name).padRight(12)}$allowed');
    }
    return b.toString().trimRight();
  }

  static String showSpanningTree(DeviceNode device) {
    final stp = device.runtime.stp;
    final ownPrio = device.config.stpPriority + 1;
    final b = StringBuffer();
    b.writeln('VLAN0001');
    b.writeln('  Spanning tree enabled protocol ieee');
    b.writeln('  Root ID    Priority    ${stp.rootPriority}');
    b.writeln('             Address     ${stp.rootMac.toCiscoString()}');
    if (stp.isRootBridge) {
      b.writeln('             This bridge is the root');
    } else {
      b.writeln('             Cost        ${stp.rootCost}');
      b.writeln('             Port        ${stp.rootPortName ?? ''}');
    }
    b.writeln('             Hello Time  2 sec  Max Age 20 sec  Forward Delay 15 sec');
    b.writeln();
    b.writeln('  Bridge ID  Priority    $ownPrio  (priority ${device.config.stpPriority} sys-id-ext 1)');
    b.writeln('             Address     ${device.baseMac.toCiscoString()}');
    b.writeln();
    b.writeln('Interface        Role Sts Cost      Prio.Nbr Type');
    b.writeln('---------------- ---- --- --------- -------- --------------------------------');
    var portIdx = 0;
    for (final p in device.ports) {
      portIdx++;
      if (p.media != PortMedia.copper) continue;
      final state = stp.portStates[p.name];
      if (state == null || state == StpPortState.disabled) continue;
      final role = stp.portRoles[p.name] ?? 'Desg';
      final sts = switch (state) {
        StpPortState.blocking => 'BLK',
        StpPortState.listening => 'LIS',
        StpPortState.learning => 'LRN',
        StpPortState.forwarding => 'FWD',
        StpPortState.disabled => 'DIS',
      };
      final cost = StpModule.portPathCost(p);
      final abbr = CiscoInterfaceParser.abbreviate(p.name);
      b.writeln(
        '${abbr.padRight(17)}'
        '${role.padRight(5)}'
        '${sts.padRight(4)}'
        '${cost.toString().padRight(10)}'
        '${'128.$portIdx'.padRight(9)}'
        'P2p',
      );
    }
    return b.toString().trimRight();
  }

  static String showCdpNeighbors(
    DeviceNode device,
    Topology topology,
    int nowMs,
  ) {
    final b = StringBuffer();
    b.writeln('Capability Codes: R - Router, S - Switch, H - Host');
    b.writeln('Device ID        Local Intrfce     Holdtme    Capability  Platform    Port ID');
    for (final n in device.runtime.cdpNeighbors) {
      final peer = topology.devices[n.deviceId];
      final hostName = peer?.config.hostname ?? n.deviceId;
      final holdSec = ((SimConstants.cdpHoldMs - (nowMs - n.lastSeenMs)) ~/ 1000)
          .clamp(0, 180);
      final cap = peer?.role == DeviceRole.router ? 'R' : 'S';
      b.writeln(
        '${hostName.padRight(17)}'
        '${CiscoInterfaceParser.abbreviate(n.localPort).padRight(18)}'
        '${holdSec.toString().padRight(11)}'
        '${cap.padRight(12)}'
        '${n.platform.padRight(12)}'
        '${CiscoInterfaceParser.abbreviate(n.remotePort)}',
      );
    }
    return b.toString().trimRight();
  }

  static String showIpOspfNeighbor(DeviceNode device, int nowMs) {
    final neighbors = device.runtime.ospf.neighbors.values.toList()
      ..sort((a, b) => a.routerId.compareTo(b.routerId));
    if (neighbors.isEmpty) return '';
    final b = StringBuffer();
    b.writeln(
      'Neighbor ID     Pri   State           Dead Time   Address         Interface',
    );
    for (final n in neighbors) {
      final remSec = ((SimConstants.ospfDeadMs - (nowMs - n.lastHelloMs)) ~/ 1000)
          .clamp(0, 40);
      final deadStr = '00:00:${remSec.toString().padLeft(2, '0')}';
      b.writeln(
        '${n.routerId.toString().padRight(16)}'
        '${'0'.padLeft(3)}   '
        '${n.state.padRight(16)}'
        '${deadStr.padRight(12)}'
        '${n.peerIp.toString().padRight(16)}'
        '${n.interfaceName}',
      );
    }
    return b.toString().trimRight();
  }

  static String showIpProtocols(DeviceNode device) {
    final b = StringBuffer();
    final rip = device.config.rip;
    if (rip != null) {
      b.writeln('Routing Protocol is "rip"');
      b.writeln('  Sending updates every 30 seconds, invalid after 180, flushed after 240');
      b.writeln('  Default version control: send version ${rip.version}, receive version ${rip.version}');
      b.writeln('  Automatic network summarization is ${rip.autoSummary ? 'in effect' : 'not in effect'}');
      b.writeln('  Routing for Networks:');
      for (final net in rip.networks) {
        b.writeln('    $net');
      }
      if (rip.passiveInterfaces.isNotEmpty) {
        b.writeln('  Passive Interface(s):');
        for (final p in rip.passiveInterfaces.toList()..sort()) {
          b.writeln('    $p');
        }
      }
      b.writeln('  Distance: (default is 120)');
    }
    final ospf = device.config.ospf;
    if (ospf != null) {
      if (b.isNotEmpty) b.writeln();
      final rid = device.runtime.ospf.electedRouterId ?? OspfModule.electRouterId(device);
      b.writeln('Routing Protocol is "ospf ${ospf.processId}"');
      if (rid != null) {
        b.writeln('  Router ID $rid');
      }
      b.writeln('  Number of areas in this router is 1. 1 normal 0 stub 0 nssa');
      b.writeln('  Routing for Networks:');
      for (final n in ospf.networks) {
        b.writeln('    ${n.network} ${n.wildcard} area ${n.area}');
      }
      if (ospf.passiveInterfaces.isNotEmpty) {
        b.writeln('  Passive Interface(s):');
        for (final p in ospf.passiveInterfaces.toList()..sort()) {
          b.writeln('    $p');
        }
      }
      b.writeln('  Distance: (default is 110)');
    }
    return b.toString().trimRight();
  }

  static String showAccessLists(DeviceNode device, {String? filter}) {
    final acls = device.config.accessLists;
    if (acls.isEmpty) return '';
    final keys = filter != null
        ? [if (acls.containsKey(filter)) filter]
        : (acls.keys.toList()..sort(AccessListConfig.compareNames));
    if (keys.isEmpty) return '';

    final b = StringBuffer();
    for (final key in keys) {
      final acl = acls[key]!;
      final isExtended = acl.type == AclType.extended;
      final header = isExtended
          ? 'Extended IP access list ${acl.name}'
          : 'Standard IP access list ${acl.name}';
      b.writeln(header);
      final hits = device.runtime.aclHits[acl.name];
      for (var i = 0; i < acl.entries.length; i++) {
        final seq = (i + 1) * 10;
        final ruleText = acl.entries[i].toCiscoLine(isExtended);
        final count = hits?[i] ?? 0;
        final suffix = count > 0 ? ' ($count match(es))' : '';
        b.writeln('    $seq $ruleText$suffix');
      }
    }
    return b.toString().trimRight();
  }

  static String showIpNatTranslations(DeviceNode device, int nowMs) {
    NatModule.pruneExpired(device, nowMs);
    final staticRules = device.config.staticNatRules;
    final dynamicEntries = device.runtime.natTranslations;
    if (staticRules.isEmpty && dynamicEntries.isEmpty) return '';

    final b = StringBuffer();
    b.writeln(
      '${'Pro'.padRight(5)}'
      '${'Inside global'.padRight(22)}'
      '${'Inside local'.padRight(22)}'
      '${'Outside local'.padRight(22)}'
      'Outside global',
    );
    for (final e in dynamicEntries) {
      final ig = e.insideGlobalPort > 0
          ? '${e.insideGlobal}:${e.insideGlobalPort}'
          : '${e.insideGlobal}';
      final il = e.insideLocalPort > 0
          ? '${e.insideLocal}:${e.insideLocalPort}'
          : '${e.insideLocal}';
      final ol = e.outsidePort > 0
          ? '${e.outsideLocal}:${e.outsidePort}'
          : '${e.outsideLocal}';
      b.writeln(
        '${e.protocol.padRight(5)}'
        '${ig.padRight(22)}'
        '${il.padRight(22)}'
        '${ol.padRight(22)}'
        '$ol',
      );
    }
    for (final r in staticRules) {
      b.writeln(
        '${'---'.padRight(5)}'
        '${r.insideGlobal.toString().padRight(22)}'
        '${r.insideLocal.toString().padRight(22)}'
        '${'---'.padRight(22)}'
        '---',
      );
    }
    return b.toString().trimRight();
  }

  static String showIpNatStatistics(DeviceNode device, int nowMs) {
    NatModule.pruneExpired(device, nowMs);
    final staticCount = device.config.staticNatRules.length;
    final dynamicCount = device.runtime.natTranslations.length;
    final extendedCount =
        device.runtime.natTranslations.where((e) => !e.isStatic).length;
    final total = staticCount + dynamicCount;

    final ordered = _orderedInterfaceNames(device);
    final outside = [
      for (final name in ordered)
        if (device.config.interfaces[name]?.natRole == NatRole.outside) name,
    ];
    final inside = [
      for (final name in ordered)
        if (device.config.interfaces[name]?.natRole == NatRole.inside) name,
    ];

    final b = StringBuffer();
    b.writeln(
      'Total active translations: $total ($staticCount static, $dynamicCount dynamic; $extendedCount extended)',
    );
    b.writeln('Outside interfaces:');
    for (final name in outside) {
      b.writeln('  $name');
    }
    b.writeln('Inside interfaces:');
    for (final name in inside) {
      b.writeln('  $name');
    }
    b.writeln('Hits: ${device.runtime.natHits}  Misses: ${device.runtime.natMisses}');
    return b.toString().trimRight();
  }

  static String showVersion(DeviceNode device) =>
      'Android Packet Tracer Beta — Simulated IOS Engine\n'
      'Model: ${device.modelId} (${device.displayName})\n'
      'Hostname: ${device.config.hostname}\n'
      'Base Ethernet MAC Address: ${device.baseMac.toCiscoString()}';

  static List<String> _orderedInterfaceNames(DeviceNode device) {
    final ordered = <String>[];
    for (final p in device.ports) {
      if (p.media == PortMedia.console) continue;
      if (device.config.interfaces.containsKey(p.name)) {
        ordered.add(p.name);
      }
      final subs = device.config.interfaces.keys
          .where((k) => k.startsWith('${p.name}.'))
          .toList()
        ..sort();
      ordered.addAll(subs);
    }
    final extras = device.config.interfaces.keys
        .where((k) => !ordered.contains(k) && k != 'Console0')
        .toList()
      ..sort();
    ordered.addAll(extras);
    return ordered;
  }
}
