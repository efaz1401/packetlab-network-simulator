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
    _sshNode(d),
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
    _sshNode(d),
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
        CommandNode.keyword(
          'startup-config',
          help: 'Copy from startup configuration',
          children: [
            CommandNode.keyword(
              'running-config',
              help: 'Copy to current system configuration',
              handler: (_, _) {
                final startup = d.device.startupConfig;
                if (startup == null) {
                  return '% Non-volatile configuration memory invalid or not present';
                }
                d.device.config = startup.copy();
                if (d.device.config.ospf == null) {
                  OspfModule.clearForDevice(d.device);
                }
                if (d.device.config.rip == null) {
                  RipModule.clearForDevice(d.device);
                }
                d.topology.recomputeLinkStates();
                return 'Destination filename [running-config]?\n[OK]';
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
        kind: ArgKind.word,
        displayToken: '<ip|hostname>',
        help: 'Destination IPv4 address or hostname',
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
        kind: ArgKind.word,
        displayToken: '<ip|hostname>',
        help: 'Destination IPv4 address or hostname',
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
        kind: ArgKind.word,
        displayToken: '<ip|hostname>',
        help: 'IPv4 address or hostname of remote host',
        handler: (ctx, args) =>
            _startTelnet(d, ctx.userData! as TerminalSession, args['target']!),
      ),
    ],
  );

  static CommandNode _sshNode(CiscoIosDialect d) => CommandNode.keyword(
    'ssh',
    help: 'Open a secure shell client connection',
    children: [
      CommandNode.keyword(
        '-l',
        help: 'Log in using this user name',
        children: [
          CommandNode.arg(
            'username',
            help: 'Username',
            children: [
              CommandNode.arg(
                'target',
                kind: ArgKind.word,
                displayToken: '<ip|hostname>',
                help: 'IPv4 address or hostname of remote host',
                handler: (ctx, args) => _startSsh(
                  d,
                  ctx.userData! as TerminalSession,
                  args['username']!,
                  args['target']!,
                ),
              ),
            ],
          ),
        ],
      ),
      CommandNode.keyword(
        '-v',
        help: 'Specify SSH protocol version',
        children: [
          CommandNode.arg(
            'ver',
            kind: ArgKind.integer,
            minInt: 1,
            maxInt: 2,
            help: 'SSH protocol version (1 or 2)',
            children: [
              CommandNode.keyword(
                '-l',
                help: 'Log in using this user name',
                children: [
                  CommandNode.arg(
                    'username',
                    help: 'Username',
                    children: [
                      CommandNode.arg(
                        'target',
                        kind: ArgKind.word,
                        displayToken: '<ip|hostname>',
                        help: 'IPv4 address or hostname of remote host',
                        handler: (ctx, args) => _startSsh(
                          d,
                          ctx.userData! as TerminalSession,
                          args['username']!,
                          args['target']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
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
            CommandNode.keyword(
              'database',
              help: 'Database summary',
              handler: (_, _) => showIpOspfDatabase(d.device),
            ),
            CommandNode.keyword(
              'interface',
              help: 'Interface information',
              handler: (_, _) => showIpOspfInterface(d.device, null),
              children: [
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
                    return showIpOspfInterface(d.device, resolved);
                  },
                ),
              ],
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
            CommandNode.keyword(
              'pool',
              help: 'DHCP pool information',
              handler: (_, _) => showIpDhcpPool(d.device),
              children: [
                CommandNode.arg(
                  'poolName',
                  help: 'Pool name',
                  handler: (_, args) =>
                      showIpDhcpPool(d.device, filter: args['poolName']),
                ),
              ],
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
        CommandNode.keyword(
          'ssh',
          help: 'Information on SSH',
          handler: (_, _) => showIpSsh(d.device),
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
        CommandNode.keyword(
          'switchport',
          help: 'Show interface switchport information',
          handler: (_, _) => showInterfacesSwitchport(d.device),
        ),
        CommandNode.keyword(
          'status',
          help: 'Show interface line status',
          handler: (_, _) => showInterfacesStatus(d.device),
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
      'port-security',
      help: 'Show port security settings',
      handler: (_, _) => showPortSecurity(d.device, null),
      children: [
        CommandNode.keyword(
          'interface',
          help: 'Show port security settings for a specific interface',
          children: [
            CommandNode.rest(
              'ifSpec',
              help: 'Interface name',
              handler: (_, args) {
                final resolved = CiscoInterfaceParser.resolve(
                  d.device,
                  args['ifSpec']!,
                );
                if (resolved == null) {
                  return "% Invalid input detected at '^' marker.";
                }
                return showPortSecurity(d.device, resolved);
              },
            ),
          ],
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
          children: [
            CommandNode.keyword(
              'detail',
              help: 'Show detailed CDP neighbor information',
              handler: (_, _) =>
                  showCdpNeighborsDetail(d.device, d.topology, d.engine.clockMs),
            ),
          ],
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

  static Ipv4Address? _resolveHostTarget(DeviceNode device, String targetStr) {
    final direct = Ipv4Address.tryParse(targetStr);
    if (direct != null) return direct;
    final exact = device.config.ipHosts[targetStr];
    if (exact != null) return exact;
    final lower = targetStr.toLowerCase();
    for (final entry in device.config.ipHosts.entries) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return null;
  }

  static String _startPing(
    CiscoIosDialect d,
    TerminalSession session,
    String targetStr,
    int count,
  ) {
    final target = _resolveHostTarget(d.device, targetStr);
    if (target == null) {
      return '% Translating "$targetStr"\n% Unknown host or address, or protocol not running.';
    }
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
    final target = _resolveHostTarget(d.device, targetStr);
    if (target == null) {
      return '% Translating "$targetStr"\n% Unknown host or address, or protocol not running.';
    }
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
    final targetIp = _resolveHostTarget(d.device, targetStr);
    if (targetIp == null) {
      return '% Translating "$targetStr"\n% Unknown host or address, or protocol not running.';
    }
    connectRemoteVty(
      sourceDevice: d.device,
      targetIp: targetIp,
      topology: d.topology,
      engine: d.engine,
      session: session,
      isSsh: false,
      onAttach: d.attachTelnet,
    );
    return '';
  }

  static String _startSsh(
    CiscoIosDialect d,
    TerminalSession session,
    String username,
    String targetStr,
  ) {
    final targetIp = _resolveHostTarget(d.device, targetStr);
    if (targetIp == null) {
      return '% Translating "$targetStr"\n% Unknown host or address, or protocol not running.';
    }
    connectRemoteVty(
      sourceDevice: d.device,
      targetIp: targetIp,
      topology: d.topology,
      engine: d.engine,
      session: session,
      isSsh: true,
      username: username,
      onAttach: d.attachTelnet,
    );
    return '';
  }

  /// Creates the authenticated/prompting remote [CiscoIosDialect] for a
  /// connected Telnet or SSH VTY probe, returning `null` if VTY rejects login.
  static CiscoIosDialect? openVtyDialect(
    DeviceNode targetDev,
    Topology topology,
    SimulationEngine engine, {
    required Ipv4Address targetIp,
    required bool isSsh,
    String? username,
    required void Function(String line) emitLine,
  }) {
    final vty = targetDev.config.lines['vty 0 4'] ?? LineConfig();
    if (targetDev.config.vtyLoginLocal) {
      emitLine('Open');
      emitLine('');
      emitLine('User Access Verification');
      if (isSsh) {
        final expectedPw =
            username != null ? targetDev.config.localUsers[username] : null;
        return CiscoIosDialect(
          device: targetDev,
          topology: topology,
          engine: engine,
          isTelnetSession: true,
          isSshSession: true,
          requireVtyPassword: expectedPw,
          rejectVtyAuth: expectedPw == null,
        );
      }
      return CiscoIosDialect(
        device: targetDev,
        topology: topology,
        engine: engine,
        isTelnetSession: true,
        requireVtyUsername: true,
      );
    }
    if (vty.login && (vty.password == null || vty.password!.isEmpty)) {
      emitLine('Open');
      emitLine('Password required, but none set');
      emitLine('[Connection to $targetIp closed by foreign host]');
      return null;
    }
    emitLine('Open');
    if (vty.login) {
      emitLine('');
      emitLine('User Access Verification');
    }
    return CiscoIosDialect(
      device: targetDev,
      topology: topology,
      engine: engine,
      isTelnetSession: true,
      isSshSession: isSsh,
      requireVtyPassword: vty.login ? vty.password : null,
    );
  }

  /// Runs a TCP:22 (SSH) or TCP:23 (Telnet) probe and attaches the remote CLI.
  static void connectRemoteVty({
    required DeviceNode sourceDevice,
    required Ipv4Address targetIp,
    required Topology topology,
    required SimulationEngine engine,
    required TerminalSession session,
    required bool isSsh,
    String? username,
    required void Function(CiscoIosDialect remote) onAttach,
  }) {
    final probe = isSsh
        ? engine.startSshProbe(sourceDevice.id, targetIp, username: username)
        : engine.startTelnetProbe(sourceDevice.id, targetIp);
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
          cliJob.emitLine(
            probe.error ?? '% Connection timed out; remote host not responding',
          );
          cliJob.complete();
          return;
        }
        final targetDev = topology.devices[probe.targetDeviceId!];
        if (targetDev == null) {
          cliJob.emitLine('% Connection closed by foreign host');
          cliJob.complete();
          return;
        }
        final remote = openVtyDialect(
          targetDev,
          topology,
          engine,
          targetIp: targetIp,
          isSsh: isSsh,
          username: username,
          emitLine: cliJob.emitLine,
        );
        if (remote != null) {
          onAttach(remote);
        }
        cliJob.complete();
      },
    );
    session.startJob(cliJob);
  }

  static String showIpSsh(DeviceNode device) {
    final cfg = device.config;
    final enabled =
        cfg.rsaKeyBits >= 512 && (cfg.domainName?.isNotEmpty ?? false);
    if (!enabled) {
      return 'SSH Disabled - version ${cfg.sshVersion}\n'
          '%Please create RSA keys to enable SSH (and configure an ip domain-name).';
    }
    return 'SSH Enabled - version ${cfg.sshVersion}.0\n'
        'Authentication timeout: 120 secs; Authentication retries: 3\n'
        'Minimum expected Diffie Hellman key size : 1024 bits\n'
        'RSA Key size: ${cfg.rsaKeyBits} bits';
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

  static int _cdpHoldRemainingSec(CdpNeighbor n, int nowMs) =>
      ((SimConstants.cdpHoldMs - (nowMs - n.lastSeenMs)) ~/ 1000).clamp(0, 180);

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
      final holdSec = _cdpHoldRemainingSec(n, nowMs);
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

  static String showCdpNeighborsDetail(
    DeviceNode device,
    Topology topology,
    int nowMs,
  ) {
    if (device.runtime.cdpNeighbors.isEmpty) return '';
    final b = StringBuffer();
    for (final n in device.runtime.cdpNeighbors) {
      final peer = topology.devices[n.deviceId];
      final hostName = peer?.config.hostname ?? n.deviceId;
      final holdSec = _cdpHoldRemainingSec(n, nowMs);
      Ipv4Address? peerIp = peer?.config.interfaces[n.remotePort]?.ip;
      if (peerIp == null && peer != null) {
        for (final cfg in peer.config.interfaces.values) {
          if (cfg.ip != null && cfg.adminUp) {
            peerIp = cfg.ip;
            break;
          }
        }
      }
      final cap = switch (peer?.role) {
        DeviceRole.router => 'Router Source-Route-Bridge',
        DeviceRole.l3Switch => 'Router Switch IGMP',
        DeviceRole.l2Switch => 'Switch IGMP',
        _ => 'Host',
      };
      b.writeln('-------------------------');
      b.writeln('Device ID: $hostName');
      b.writeln('Entry address(es):');
      if (peerIp != null) {
        b.writeln('  IP address: $peerIp');
      }
      b.writeln('Platform: cisco ${n.platform},  Capabilities: $cap');
      b.writeln(
        'Interface: ${n.localPort},  Port ID (outgoing port): ${n.remotePort}',
      );
      b.writeln('Holdtime : $holdSec sec');
      b.writeln();
      b.writeln('Version :');
      b.writeln('Android Packet Tracer Beta — Simulated IOS Engine, Version 15.1');
    }
    return b.toString().trimRight();
  }

  static String showInterfacesSwitchport(DeviceNode device) {
    if (device.role != DeviceRole.l2Switch &&
        device.role != DeviceRole.l3Switch) {
      return '';
    }
    final b = StringBuffer();
    for (final p in device.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = device.config.interfaces[p.name];
      if (cfg == null) continue;
      final st = device.runtime.portState(p.name);
      final abbr = CiscoInterfaceParser.abbreviate(p.name);
      if (b.isNotEmpty) b.writeln();
      b.writeln('Name: $abbr');
      if (cfg.isRoutedPort) {
        b.writeln('Switchport: Disabled');
        continue;
      }
      final adminMode = switch (cfg.mode) {
        SwitchportMode.access => 'static access',
        SwitchportMode.trunk => 'trunk',
        SwitchportMode.dynamicAuto => 'dynamic auto',
        SwitchportMode.dynamicDesirable => 'dynamic desirable',
      };
      final operMode = !st.lineProtocolUp
          ? 'down'
          : (st.switchMode == OperationalSwitchMode.trunk
              ? 'trunk'
              : 'static access');
      final neg = (cfg.nonegotiate ||
              cfg.mode == SwitchportMode.access ||
              cfg.mode == SwitchportMode.trunk)
          ? 'Off'
          : 'On';
      final accessVlanName = device.config.vlans[cfg.accessVlan] ?? 'inactive';
      final nativeVlanName = device.config.vlans[cfg.nativeVlan] ?? 'inactive';
      final allowed = cfg.trunkAllowed == null
          ? 'ALL'
          : (cfg.trunkAllowed!.toList()..sort()).join(',');
      b.writeln('Switchport: Enabled');
      b.writeln('Administrative Mode: $adminMode');
      b.writeln('Operational Mode: $operMode');
      b.writeln('Administrative Trunking Encapsulation: dot1q');
      b.writeln('Negotiation of Trunking: $neg');
      b.writeln('Access Mode VLAN: ${cfg.accessVlan} ($accessVlanName)');
      b.writeln('Trunking Native Mode VLAN: ${cfg.nativeVlan} ($nativeVlanName)');
      b.writeln('Trunking VLANs Enabled: $allowed');
    }
    return b.toString().trimRight();
  }

  static String showInterfacesStatus(DeviceNode device) {
    final b = StringBuffer();
    b.writeln('Port      Name               Status       Vlan       Duplex  Speed Type');
    for (final p in device.ports) {
      if (p.media == PortMedia.console) continue;
      final cfg = device.config.interfaces[p.name];
      if (cfg == null) continue;
      final st = device.runtime.portState(p.name);
      final abbr = CiscoInterfaceParser.abbreviate(p.name);
      final rawDesc = cfg.description ?? '';
      final desc = rawDesc.length > 18 ? rawDesc.substring(0, 18) : rawDesc;
      final status = st.errDisabled
          ? 'err-disabled'
          : (!cfg.adminUp
              ? 'disabled'
              : (st.carrierUp && st.lineProtocolUp ? 'connected' : 'notconnect'));
      final vlanCol = (cfg.isRoutedPort || device.role == DeviceRole.router)
          ? 'routed'
          : (st.switchMode == OperationalSwitchMode.trunk ||
                  cfg.mode == SwitchportMode.trunk
              ? 'trunk'
              : '${cfg.accessVlan}');
      final duplex = st.lineProtocolUp ? 'a-full' : 'auto';
      final speed = !st.lineProtocolUp
          ? 'auto'
          : (p.bandwidthBps >= 1000000000 ? 'a-1000' : 'a-100');
      final type = p.media == PortMedia.serial
          ? 'Serial'
          : (p.bandwidthBps >= 1000000000
              ? '10/100/1000BaseTX'
              : '10/100BaseTX');
      b.writeln(
        '${abbr.padRight(10)}'
        '${desc.padRight(19)}'
        '${status.padRight(13)}'
        '${vlanCol.padRight(11)}'
        '${duplex.padRight(8)}'
        '${speed.padRight(6)}'
        '$type',
      );
    }
    return b.toString().trimRight();
  }

  static int _secureMacCount(PortSecurityConfig psec, OperationalPortState st) {
    final unique = <MacAddress>{
      for (final m in psec.allowedMacs)
        if (MacAddress.tryParse(m) case final parsed?) parsed,
      ...st.secureLearnedMacs,
    };
    return unique.length;
  }

  static String showPortSecurity(DeviceNode device, String? onlyIf) {
    if (onlyIf != null) {
      final cfg = device.config.interfaces[onlyIf];
      final st = device.runtime.portState(onlyIf);
      final ps = cfg?.portSecurity ?? PortSecurityConfig();
      final statusStr = !ps.enabled
          ? 'Disabled'
          : (st.errDisabled
              ? 'Secure-shutdown'
              : (st.lineProtocolUp ? 'Secure-up' : 'Secure-down'));
      final actionStr =
          '${ps.violation.name[0].toUpperCase()}${ps.violation.name.substring(1)}';
      final totalCount = _secureMacCount(ps, st);
      final stickyCount = ps.sticky ? ps.allowedMacs.length : 0;
      final configuredCount = ps.sticky ? 0 : ps.allowedMacs.length;
      final lastMac = st.lastViolationMac != null
          ? '${st.lastViolationMac!.toCiscoString()}:${cfg?.accessVlan ?? 1}'
          : '0000.0000.0000:0';
      final b = StringBuffer();
      b.writeln('Port Security              : ${ps.enabled ? 'Enabled' : 'Disabled'}');
      b.writeln('Port Status                : $statusStr');
      b.writeln('Violation Mode             : $actionStr');
      b.writeln('Aging Time                 : 0 mins');
      b.writeln('Aging Type                 : Absolute');
      b.writeln('SecureStatic Address Aging : Disabled');
      b.writeln('Maximum MAC Addresses      : ${ps.maxMacAddresses}');
      b.writeln('Total MAC Addresses        : $totalCount');
      b.writeln('Configured MAC Addresses   : $configuredCount');
      b.writeln('Sticky MAC Addresses       : $stickyCount');
      b.writeln('Last Source Address:Vlan   : $lastMac');
      b.writeln('Security Violation Count   : ${st.securityViolations}');
      return b.toString().trimRight();
    }

    final b = StringBuffer();
    b.writeln('Secure Port  MaxSecureAddr  CurrentAddr  SecurityViolation  Security Action');
    b.writeln('                (Count)       (Count)          (Count)');
    b.writeln('---------------------------------------------------------------------------');
    var totalExcess = 0;
    for (final p in device.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = device.config.interfaces[p.name];
      final ps = cfg?.portSecurity;
      if (cfg == null || ps == null || !ps.enabled) continue;
      final st = device.runtime.portState(p.name);
      final current = _secureMacCount(ps, st);
      if (current > 1) totalExcess += current - 1;
      final actionStr =
          '${ps.violation.name[0].toUpperCase()}${ps.violation.name.substring(1)}';
      b.writeln(
        '${CiscoInterfaceParser.abbreviate(p.name).padRight(13)}'
        '${ps.maxMacAddresses.toString().padLeft(13)}  '
        '${current.toString().padLeft(11)}  '
        '${st.securityViolations.toString().padLeft(17)}  '
        '${actionStr.padLeft(15)}',
      );
    }
    b.writeln('---------------------------------------------------------------------------');
    b.writeln('Total Addresses in System (excluding one mac per port)     : $totalExcess');
    b.writeln('Max Addresses limit in System (excluding one mac per port) : 8192');
    return b.toString().trimRight();
  }

  static String showIpOspfDatabase(DeviceNode device) {
    final ospf = device.config.ospf;
    if (ospf == null) return '';
    final selfRid =
        device.runtime.ospf.electedRouterId ?? OspfModule.electRouterId(device);
    final lsas = device.runtime.ospf.lsdb.values.toList()
      ..sort((a, b) => a.routerId.compareTo(b.routerId));

    final b = StringBuffer();
    b.writeln(
      '            OSPF Router with ID (${selfRid ?? Ipv4Address.zero}) (Process ID ${ospf.processId})',
    );
    b.writeln();
    b.writeln('                Router Link States (Area 0)');
    b.writeln();
    b.writeln('Link ID         ADV Router      Age         Seq#       Checksum Link count');
    for (final lsa in lsas) {
      final seqHex = '0x${(0x80000000 + lsa.seq).toRadixString(16).padLeft(8, '0')}';
      b.writeln(
        '${lsa.routerId.toString().padRight(16)}'
        '${lsa.routerId.toString().padRight(16)}'
        '${'10'.padRight(12)}'
        '${seqHex.padRight(11)}'
        '${'0x0000'.padRight(9)}'
        '${lsa.links.length}',
      );
    }
    return b.toString().trimRight();
  }

  static String showIpOspfInterface(DeviceNode device, String? onlyIf) {
    final ospf = device.config.ospf;
    if (ospf == null) return '';
    final rid =
        device.runtime.ospf.electedRouterId ?? OspfModule.electRouterId(device);
    final names = onlyIf != null ? [onlyIf] : _orderedInterfaceNames(device);
    final b = StringBuffer();

    for (final name in names) {
      final cfg = device.config.interfaces[name];
      if (cfg == null || cfg.ip == null || cfg.mask == null) continue;
      if (device.role == DeviceRole.l3Switch &&
          !cfg.isSvi &&
          !cfg.isLoopback &&
          !cfg.isRoutedPort) {
        continue;
      }
      OspfNetworkStatement? matched;
      for (final stmt in ospf.networks) {
        if (SubnetMask.matchesWildcard(stmt.network, stmt.wildcard, cfg.ip!)) {
          matched = stmt;
          break;
        }
      }
      if (matched == null) continue;

      final st = device.runtime.portState(name);
      final status = !cfg.adminUp
          ? 'administratively down'
          : (st.carrierUp ? 'up' : 'down');
      final proto = st.lineProtocolUp ? 'up' : 'down';
      final cost = OspfModule.interfaceCost(device, name);
      final prio = cfg.ospfPriority ?? 1;
      final netType = cfg.isLoopback ? 'LOOPBACK' : 'POINT_TO_POINT';
      final stateStr = !st.lineProtocolUp ? 'DOWN' : netType;
      final nbrCount = device.runtime.ospf.neighbors.values
          .where((n) => n.interfaceName == name)
          .length;

      if (b.isNotEmpty) b.writeln();
      b.writeln('$name is $status, line protocol is $proto');
      b.writeln(
        '  Internet Address ${cfg.ip}/${cfg.mask!.prefixLength}, Area ${matched.area}, Attached via Network Statement',
      );
      b.writeln(
        '  Process ID ${ospf.processId}, Router ID ${rid ?? Ipv4Address.zero}, Network Type $netType, Cost: $cost',
      );
      b.writeln('  Transmit Delay is 1 sec, State $stateStr, Priority $prio');
      b.writeln(
        '  Timer intervals configured, Hello ${SimConstants.ospfHelloMs ~/ 1000}, Dead ${SimConstants.ospfDeadMs ~/ 1000}, Wait ${SimConstants.ospfDeadMs ~/ 1000}, Retransmit 5',
      );
      if (ospf.passiveInterfaces.contains(name)) {
        b.writeln('    No Hellos (Passive interface)');
      }
      b.writeln(
        '  Neighbor Count is $nbrCount, Adjacent neighbor count is $nbrCount',
      );
    }
    return b.toString().trimRight();
  }

  static int _excludedHostCount(DeviceNode device, int netRaw, int bcastRaw) {
    final first = netRaw + 1;
    final last = bcastRaw - 1;
    if (last < first) return 0;
    final spans = <(int, int)>[];
    for (final r in device.config.dhcpExcluded) {
      final lo = r.$1.raw > first ? r.$1.raw : first;
      final hi = r.$2.raw < last ? r.$2.raw : last;
      if (hi >= lo) spans.add((lo, hi));
    }
    if (spans.isEmpty) return 0;
    spans.sort((a, b) => a.$1.compareTo(b.$1));
    var total = 0;
    var curLo = spans.first.$1;
    var curHi = spans.first.$2;
    for (var i = 1; i < spans.length; i++) {
      final (lo, hi) = spans[i];
      if (lo <= curHi + 1) {
        if (hi > curHi) curHi = hi;
      } else {
        total += curHi - curLo + 1;
        curLo = lo;
        curHi = hi;
      }
    }
    total += curHi - curLo + 1;
    return total;
  }

  static String showIpDhcpPool(DeviceNode device, {String? filter}) {
    final pools = [
      for (final p in device.config.dhcpPools)
        if (filter == null || p.name == filter) p,
    ];
    if (pools.isEmpty) return '';
    final b = StringBuffer();
    for (var i = 0; i < pools.length; i++) {
      final pool = pools[i];
      if (i > 0) b.writeln();
      b.writeln('Pool ${pool.name} :');
      b.writeln(' Utilization mark (high/low)    : 100 / 0');
      b.writeln(' Subnet size (first/next)       : 0 / 0');
      if (pool.network != null && pool.mask != null) {
        final netRaw = pool.mask!.networkOf(pool.network!).raw;
        final bcastRaw = pool.mask!.broadcastOf(pool.network!).raw;
        final totalHosts = (bcastRaw - netRaw - 1) > 0 ? (bcastRaw - netRaw - 1) : 0;
        final leased = device.runtime.dhcpBindings.values
            .where((bind) => pool.mask!.contains(pool.network!, bind.ip))
            .length;
        final excluded = _excludedHostCount(device, netRaw, bcastRaw);
        final firstIp = Ipv4Address(netRaw + 1);
        final lastIp = bcastRaw - 1 >= netRaw + 1 ? Ipv4Address(bcastRaw - 1) : firstIp;
        b.writeln(' Total addresses                : $totalHosts');
        b.writeln(' Leased addresses               : $leased');
        b.writeln(' Excluded addresses             : $excluded');
        b.writeln(' Pending event                  : none');
        b.writeln(' 1 subnet is currently in the pool :');
        b.writeln(
          ' Current index        IP address range                    Leased/Excluded/Total',
        );
        b.writeln(
          ' ${firstIp.toString().padRight(21)}'
          '${'$firstIp - $lastIp'.padRight(34)}'
          '${leased.toString().padRight(5)}/ ${excluded.toString().padRight(8)}/ $totalHosts',
        );
      } else {
        b.writeln(' Total addresses                : 0');
        b.writeln(' Leased addresses               : 0');
        b.writeln(' Excluded addresses             : 0');
      }
      if (pool.defaultRouter != null) {
        b.writeln(' Default router                 : ${pool.defaultRouter}');
      }
      if (pool.dnsServer != null) {
        b.writeln(' DNS server                     : ${pool.dnsServer}');
      }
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
