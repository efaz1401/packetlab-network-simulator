import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';

import 'cisco_interface_parser.dart';
import 'cisco_ios_dialect.dart';

/// Builds Global Config, Interface Config, and Line Config command trees.
class CiscoConfigCommands {
  CiscoConfigCommands._();

  static CommandNode _exitNode(CiscoIosDialect d, IosMode target) =>
      CommandNode.keyword(
        'exit',
        help: 'Exit from current configuration mode',
        handler: (_, _) {
          d.mode = target;
          return '';
        },
      );

  static CommandNode _endNode(CiscoIosDialect d) => CommandNode.keyword(
    'end',
    help: 'Exit from configure mode',
    handler: (_, _) {
      d.mode = IosMode.privExec;
      return '%SYS-5-CONFIG_I: Configured from console by console';
    },
  );

  static CommandNode _doNode(CiscoIosDialect d) => CommandNode.keyword(
    'do',
    help: 'To run exec commands in config mode',
    children: [
      CommandNode.rest(
        'execCmd',
        help: 'EXEC command to execute',
        handler: (ctx, args) =>
            d.executeDo(args['execCmd']!, ctx.userData! as TerminalSession),
      ),
    ],
  );

  static CommandNode _interfaceJumpNode(CiscoIosDialect d) =>
      CommandNode.keyword(
        'interface',
        help: 'Select an interface to configure',
        children: [
          CommandNode.keyword(
            'range',
            help: 'Interface range command',
            children: [
              CommandNode.rest(
                'rangeSpec',
                help: 'Interface range specification',
                handler: (_, args) => d.enterInterfaceRange(args['rangeSpec']!),
              ),
            ],
          ),
          CommandNode.rest(
            'ifSpec',
            help: 'Interface name (e.g. g0/0, fa0/1, s0/0/0, vlan 10)',
            handler: (_, args) => d.enterInterface(args['ifSpec']!),
          ),
        ],
      );

  static CommandNode _lineJumpNode(CiscoIosDialect d) => CommandNode.keyword(
    'line',
    help: 'Configure a terminal line',
    children: [
      CommandNode.keyword(
        'console',
        help: 'Primary terminal line',
        children: [
          CommandNode.arg(
            'first',
            kind: ArgKind.integer,
            minInt: 0,
            maxInt: 0,
            help: 'Line number',
            handler: (_, _) {
              d.activeLine = 'con 0';
              d.mode = IosMode.lineConfig;
              return '';
            },
          ),
        ],
      ),
      CommandNode.keyword(
        'vty',
        help: 'Virtual terminal',
        children: [
          CommandNode.arg(
            'first',
            kind: ArgKind.integer,
            minInt: 0,
            maxInt: 15,
            help: 'First line number',
            handler: (_, _) {
              d.activeLine = 'vty 0 4';
              d.mode = IosMode.lineConfig;
              return '';
            },
            children: [
              CommandNode.arg(
                'last',
                kind: ArgKind.integer,
                minInt: 0,
                maxInt: 15,
                help: 'Last line number',
                handler: (_, _) {
                  d.activeLine = 'vty 0 4';
                  d.mode = IosMode.lineConfig;
                  return '';
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );

  static CommandNode _routerJumpNode(CiscoIosDialect d) => CommandNode.keyword(
    'router',
    help: 'Enable a routing process',
    children: [
      CommandNode.keyword(
        'rip',
        help: 'Routing Information Protocol (RIP)',
        handler: (_, _) => d.enterRouterRip(),
      ),
      CommandNode.keyword(
        'ospf',
        help: 'Open Shortest Path First (OSPF)',
        children: [
          CommandNode.arg(
            'pid',
            kind: ArgKind.integer,
            minInt: 1,
            maxInt: 65535,
            help: 'Process ID',
            handler: (_, args) => d.enterRouterOspf(int.parse(args['pid']!)),
          ),
        ],
      ),
    ],
  );

  static CommandTree buildGlobalConfig(CiscoIosDialect d) => CommandTree([
    _exitNode(d, IosMode.privExec),
    _endNode(d),
    _doNode(d),
    CommandNode.keyword(
      'hostname',
      help: 'Set system network name',
      children: [
        CommandNode.arg(
          'name',
          help: 'Host name',
          handler: (_, args) {
            d.device.config.hostname = args['name']!;
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'enable',
      help: 'Modify enable password parameters',
      children: [
        CommandNode.keyword(
          'secret',
          help: 'Assign the privileged level secret',
          children: [
            CommandNode.arg(
              'secret',
              help: 'Secret password',
              handler: (_, args) {
                d.device.config.enableSecret = args['secret']!;
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'password',
          help: 'Assign the privileged level password',
          children: [
            CommandNode.arg(
              'password',
              help: 'Enable password',
              handler: (_, args) {
                d.device.config.enablePassword = args['password']!;
                return '';
              },
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'service',
      help: 'Modify use of network based services',
      children: [
        CommandNode.keyword(
          'password-encryption',
          help: 'Encrypt system passwords',
          handler: (_, _) {
            d.device.config.passwordEncryption = true;
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'banner',
      help: 'Define a login banner',
      children: [
        CommandNode.keyword(
          'motd',
          help: 'Set Message of the Day banner',
          children: [
            CommandNode.rest(
              'text',
              help: 'Delimited banner text',
              handler: (_, args) {
                var text = args['text']!.trim();
                if (text.startsWith('^C')) {
                  text = text.substring(2);
                  if (text.endsWith('^C')) {
                    text = text.substring(0, text.length - 2);
                  }
                } else if (text.length >= 2 &&
                    text[0] == text[text.length - 1]) {
                  text = text.substring(1, text.length - 1);
                }
                d.device.config.bannerMotd = text;
                return '';
              },
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'ip',
      help: 'Global IP configuration subcommands',
      children: [
        CommandNode.keyword(
          'dhcp',
          help: 'Configure DHCP server and relay parameters',
          children: [
            CommandNode.keyword(
              'excluded-address',
              help: 'Prevent DHCP from assigning certain addresses',
              children: [
                CommandNode.arg(
                  'lowIp',
                  kind: ArgKind.ipv4,
                  help: 'Low IP address',
                  handler: (_, args) {
                    final low = Ipv4Address.parse(args['lowIp']!);
                    d.device.config.dhcpExcluded.add((low, low));
                    return '';
                  },
                  children: [
                    CommandNode.arg(
                      'highIp',
                      kind: ArgKind.ipv4,
                      help: 'High IP address',
                      handler: (_, args) {
                        final low = Ipv4Address.parse(args['lowIp']!);
                        final high = Ipv4Address.parse(args['highIp']!);
                        d.device.config.dhcpExcluded.add((low, high));
                        return '';
                      },
                    ),
                  ],
                ),
              ],
            ),
            CommandNode.keyword(
              'pool',
              help: 'Configure DHCP address pools',
              children: [
                CommandNode.arg(
                  'poolName',
                  help: 'Pool name string',
                  handler: (_, args) => d.enterDhcpPool(args['poolName']!),
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'domain-lookup',
          help: 'Enable IP Domain Name System hostname translation',
          handler: (_, _) {
            d.device.config.domainLookup = true;
            return '';
          },
        ),
        CommandNode.keyword(
          'domain-name',
          help: 'Define the default domain name',
          children: [
            CommandNode.arg(
              'domain',
              help: 'Default domain name',
              handler: (_, args) {
                d.device.config.domainName = args['domain']!;
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'ssh',
          help: 'Configure SSH options',
          children: [
            CommandNode.keyword(
              'version',
              help: 'Specify protocol version supported',
              children: [
                CommandNode.arg(
                  'ver',
                  kind: ArgKind.integer,
                  minInt: 1,
                  maxInt: 2,
                  help: 'SSH protocol version (1 or 2)',
                  handler: (_, args) {
                    d.device.config.sshVersion = int.parse(args['ver']!);
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'routing',
          help: 'Enable IP routing',
          handler: (_, _) {
            if (d.device.role == DeviceRole.l2Switch) {
              return "% Invalid input detected at '^' marker.";
            }
            d.device.config.ipRouting = true;
            return '';
          },
        ),
        CommandNode.keyword(
          'default-gateway',
          help: 'Specify default gateway (if not routing IP)',
          children: [
            CommandNode.arg(
              'gw',
              kind: ArgKind.ipv4,
              help: 'IP address of default gateway',
              handler: (_, args) {
                d.device.config.defaultGateway = Ipv4Address.parse(args['gw']!);
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'route',
          help: 'Establish static routes',
          children: [
            CommandNode.arg(
              'net',
              kind: ArgKind.ipv4,
              help: 'Destination prefix',
              children: [
                CommandNode.arg(
                  'mask',
                  kind: ArgKind.subnetMask,
                  help: 'Destination prefix mask',
                  children: [
                    CommandNode.rest(
                      'target',
                      help: 'Next-hop IP address and/or exit interface [distance]',
                      handler: (_, args) => _addStaticRoute(
                        d,
                        args['net']!,
                        args['mask']!,
                        args['target']!,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'access-list',
          help: 'Named access-list',
          children: [
            CommandNode.keyword(
              'standard',
              help: 'Standard Access List',
              children: [
                CommandNode.arg(
                  'name',
                  help: 'Access list name or number',
                  handler: (_, args) => d.enterNamedAcl(args['name']!, AclType.standard),
                ),
              ],
            ),
            CommandNode.keyword(
              'extended',
              help: 'Extended Access List',
              children: [
                CommandNode.arg(
                  'name',
                  help: 'Access list name or number',
                  handler: (_, args) => d.enterNamedAcl(args['name']!, AclType.extended),
                ),
              ],
            ),
          ],
        ),
        _natSourceNode(d, remove: false),
        CommandNode.keyword(
          'host',
          help: 'Add an entry to the ip hostname table',
          children: [
            CommandNode.arg(
              'hostName',
              help: 'Name of host',
              children: [
                CommandNode.arg(
                  'hostIp',
                  kind: ArgKind.ipv4,
                  help: 'Host IP address',
                  handler: (_, args) {
                    final name = args['hostName']!;
                    final ip = Ipv4Address.parse(args['hostIp']!);
                    d.device.config.ipHosts.removeWhere(
                      (k, _) => k.toLowerCase() == name.toLowerCase(),
                    );
                    d.device.config.ipHosts[name] = ip;
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'access-list',
      help: 'Add an access list entry',
      children: [
        CommandNode.arg(
          'aclId',
          kind: ArgKind.integer,
          minInt: 1,
          maxInt: 99,
          displayToken: '<1-99>',
          help: 'IP standard access list',
          children: [
            _stdActionNode(
              AclAction.permit,
              (args, entry) => _mutateAclEntry(d, args['aclId']!, AclType.standard, entry),
            ),
            _stdActionNode(
              AclAction.deny,
              (args, entry) => _mutateAclEntry(d, args['aclId']!, AclType.standard, entry),
            ),
          ],
        ),
        CommandNode.arg(
          'aclId',
          kind: ArgKind.integer,
          minInt: 100,
          maxInt: 199,
          displayToken: '<100-199>',
          help: 'IP extended access list',
          children: [
            _extActionNode(
              AclAction.permit,
              (args, entry) => _mutateAclEntry(d, args['aclId']!, AclType.extended, entry),
            ),
            _extActionNode(
              AclAction.deny,
              (args, entry) => _mutateAclEntry(d, args['aclId']!, AclType.extended, entry),
            ),
          ],
        ),
      ],
    ),
    _interfaceJumpNode(d),
    _lineJumpNode(d),
    _vlanJumpNode(d),
    _routerJumpNode(d),
    CommandNode.keyword(
      'username',
      help: 'Establish User Name Authentication',
      children: [
        CommandNode.arg(
          'user',
          help: 'User name',
          children: [
            CommandNode.keyword(
              'secret',
              help: 'Specify secret for the user',
              children: [
                CommandNode.arg(
                  'pass',
                  help: 'User secret',
                  handler: (_, args) {
                    d.device.config.localUsers[args['user']!] = args['pass']!;
                    return '';
                  },
                ),
              ],
            ),
            CommandNode.keyword(
              'password',
              help: 'Specify password for the user',
              children: [
                CommandNode.arg(
                  'pass',
                  help: 'User password',
                  handler: (_, args) {
                    d.device.config.localUsers[args['user']!] = args['pass']!;
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'crypto',
      help: 'Encryption module',
      children: [
        CommandNode.keyword(
          'key',
          help: 'Long term key operations',
          children: [
            CommandNode.keyword(
              'generate',
              help: 'Generate new keys',
              children: [
                CommandNode.keyword(
                  'rsa',
                  help: 'Generate RSA keys',
                  handler: (_, _) => _generateRsaKey(d, 1024),
                  children: [
                    CommandNode.keyword(
                      'general-keys',
                      help: 'Generate a general purpose RSA key pair',
                      children: [
                        CommandNode.keyword(
                          'modulus',
                          help: 'Provide key modulus size',
                          children: [
                            CommandNode.arg(
                              'bits',
                              kind: ArgKind.integer,
                              minInt: 512,
                              maxInt: 4096,
                              help: 'Modulus size in bits (512-4096)',
                              handler: (_, args) =>
                                  _generateRsaKey(d, int.parse(args['bits']!)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    CommandNode.keyword(
                      'modulus',
                      help: 'Provide key modulus size',
                      children: [
                        CommandNode.arg(
                          'bits',
                          kind: ArgKind.integer,
                          minInt: 512,
                          maxInt: 4096,
                          help: 'Modulus size in bits (512-4096)',
                          handler: (_, args) =>
                              _generateRsaKey(d, int.parse(args['bits']!)),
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
    ),
    CommandNode.keyword(
      'spanning-tree',
      help: 'Spanning Tree Subsystem',
      children: [
        CommandNode.keyword(
          'mode',
          help: 'Spanning tree operating mode',
          children: [
            CommandNode.keyword(
              'pvst',
              help: 'Per-Vlan spanning tree mode',
              handler: (_, _) => '',
            ),
          ],
        ),
        CommandNode.keyword(
          'vlan',
          help: 'VLAN Switch Spanning Tree',
          children: [
            CommandNode.arg(
              'vlanId',
              kind: ArgKind.integer,
              minInt: 1,
              maxInt: 4094,
              help: 'VLAN ID',
              children: [
                CommandNode.keyword(
                  'priority',
                  help: 'Set the bridge priority for the spanning tree',
                  children: [
                    CommandNode.arg(
                      'prio',
                      kind: ArgKind.integer,
                      minInt: 0,
                      maxInt: 61440,
                      help: 'Bridge priority in increments of 4096',
                      handler: (_, args) {
                        final p = int.parse(args['prio']!);
                        if (p % 4096 != 0) {
                          return '% Bridge Priority must be in increments of 4096.';
                        }
                        d.device.config.stpPriority = p;
                        return '';
                      },
                    ),
                  ],
                ),
                CommandNode.keyword(
                  'root',
                  help: 'Configure switch as root',
                  children: [
                    CommandNode.keyword(
                      'primary',
                      help: 'Configure this switch as primary root',
                      handler: (_, _) {
                        d.device.config.stpPriority = 24576;
                        return '';
                      },
                    ),
                    CommandNode.keyword(
                      'secondary',
                      help: 'Configure switch as secondary root',
                      handler: (_, _) {
                        d.device.config.stpPriority = 28672;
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
    CommandNode.keyword(
      'no',
      help: 'Negate a command or set its defaults',
      children: [
        CommandNode.keyword(
          'router',
          help: 'Disable a routing process',
          children: [
            CommandNode.keyword(
              'rip',
              help: 'Remove RIP routing process',
              handler: (_, _) {
                d.device.config.rip = null;
                RipModule.clearForDevice(d.device);
                return '';
              },
            ),
            CommandNode.keyword(
              'ospf',
              help: 'Remove OSPF routing process',
              children: [
                CommandNode.arg(
                  'pid',
                  kind: ArgKind.integer,
                  minInt: 1,
                  maxInt: 65535,
                  help: 'Process ID',
                  handler: (_, args) {
                    final pid = int.parse(args['pid']!);
                    if (d.device.config.ospf?.processId == pid) {
                      d.device.config.ospf = null;
                      OspfModule.clearForDevice(d.device);
                    }
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'vlan',
          help: 'Delete a VLAN',
          children: [
            CommandNode.arg(
              'vlanId',
              kind: ArgKind.integer,
              minInt: 1,
              maxInt: 4094,
              help: 'VLAN ID',
              handler: (_, args) {
                final vid = int.parse(args['vlanId']!);
                if (vid == 1) return '% Default VLAN 1 may not be deleted.';
                d.device.config.vlans.remove(vid);
                d.topology.recomputeLinkStates();
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'hostname',
          help: 'Reset hostname to default',
          handler: (_, _) {
            d.device.config.hostname = d.device.factoryConfig.hostname;
            return '';
          },
        ),
        CommandNode.keyword(
          'enable',
          help: 'Remove enable secret/password',
          children: [
            CommandNode.keyword(
              'secret',
              help: 'Remove enable secret',
              handler: (_, _) {
                d.device.config.enableSecret = null;
                return '';
              },
            ),
            CommandNode.keyword(
              'password',
              help: 'Remove enable password',
              handler: (_, _) {
                d.device.config.enablePassword = null;
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'service',
          help: 'Disable service',
          children: [
            CommandNode.keyword(
              'password-encryption',
              help: 'Disable password encryption',
              handler: (_, _) {
                d.device.config.passwordEncryption = false;
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'banner',
          help: 'Remove banner',
          children: [
            CommandNode.keyword(
              'motd',
              help: 'Remove MOTD banner',
              handler: (_, _) {
                d.device.config.bannerMotd = null;
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'ip',
          help: 'Negate global IP command',
          children: [
            CommandNode.keyword(
              'dhcp',
              help: 'Remove DHCP configuration',
              children: [
                CommandNode.keyword(
                  'pool',
                  help: 'Remove DHCP pool',
                  children: [
                    CommandNode.arg(
                      'poolName',
                      help: 'Pool name',
                      handler: (_, args) {
                        d.device.config.dhcpPools.removeWhere(
                          (p) => p.name == args['poolName']!,
                        );
                        return '';
                      },
                    ),
                  ],
                ),
                CommandNode.keyword(
                  'excluded-address',
                  help: 'Remove excluded address range',
                  children: [
                    CommandNode.arg(
                      'lowIp',
                      kind: ArgKind.ipv4,
                      help: 'Low IP',
                      handler: (_, args) {
                        final low = Ipv4Address.parse(args['lowIp']!);
                        d.device.config.dhcpExcluded.removeWhere(
                          (r) => r.$1 == low && r.$2 == low,
                        );
                        return '';
                      },
                      children: [
                        CommandNode.arg(
                          'highIp',
                          kind: ArgKind.ipv4,
                          help: 'High IP',
                          handler: (_, args) {
                            final low = Ipv4Address.parse(args['lowIp']!);
                            final high = Ipv4Address.parse(args['highIp']!);
                            d.device.config.dhcpExcluded.removeWhere(
                              (r) => r.$1 == low && r.$2 == high,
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
            CommandNode.keyword(
              'domain-lookup',
              help: 'Disable DNS hostname lookup',
              handler: (_, _) {
                d.device.config.domainLookup = false;
                return '';
              },
            ),
            CommandNode.keyword(
              'routing',
              help: 'Disable IP routing',
              handler: (_, _) {
                if (d.device.role == DeviceRole.l3Switch) {
                  d.device.config.ipRouting = false;
                }
                return '';
              },
            ),
            CommandNode.keyword(
              'default-gateway',
              help: 'Remove default gateway',
              handler: (_, _) {
                d.device.config.defaultGateway = null;
                return '';
              },
            ),
            CommandNode.keyword(
              'route',
              help: 'Remove static route',
              children: [
                CommandNode.arg(
                  'net',
                  kind: ArgKind.ipv4,
                  help: 'Destination prefix',
                  children: [
                    CommandNode.arg(
                      'mask',
                      kind: ArgKind.subnetMask,
                      help: 'Destination prefix mask',
                      children: [
                        CommandNode.rest(
                          'target',
                          help: 'Next-hop IP / exit interface',
                          handler: (_, args) => _removeStaticRoute(
                            d,
                            args['net']!,
                            args['mask']!,
                            args['target']!,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            CommandNode.keyword(
              'access-list',
              help: 'Remove a named access-list',
              children: [
                CommandNode.keyword(
                  'standard',
                  help: 'Standard Access List',
                  children: [
                    CommandNode.arg(
                      'name',
                      help: 'Access list name or number',
                      handler: (_, args) => _removeAcl(d, args['name']!, expectedType: AclType.standard),
                    ),
                  ],
                ),
                CommandNode.keyword(
                  'extended',
                  help: 'Extended Access List',
                  children: [
                    CommandNode.arg(
                      'name',
                      help: 'Access list name or number',
                      handler: (_, args) => _removeAcl(d, args['name']!, expectedType: AclType.extended),
                    ),
                  ],
                ),
              ],
            ),
            _natSourceNode(d, remove: true),
            CommandNode.keyword(
              'host',
              help: 'Remove an entry from the ip hostname table',
              children: [
                CommandNode.arg(
                  'hostName',
                  help: 'Name of host',
                  handler: (_, args) {
                    final name = args['hostName']!;
                    d.device.config.ipHosts.removeWhere(
                      (k, _) => k.toLowerCase() == name.toLowerCase(),
                    );
                    return '';
                  },
                ),
              ],
            ),
            CommandNode.keyword(
              'domain-name',
              help: 'Remove default domain name',
              handler: (_, _) {
                d.device.config.domainName = null;
                return '';
              },
            ),
            CommandNode.keyword(
              'ssh',
              help: 'Revert SSH options',
              children: [
                CommandNode.keyword(
                  'version',
                  help: 'Reset SSH version to default (2)',
                  handler: (_, _) {
                    d.device.config.sshVersion = 2;
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'username',
          help: 'Remove a local username entry',
          children: [
            CommandNode.arg(
              'user',
              help: 'User name',
              handler: (_, args) {
                d.device.config.localUsers.remove(args['user']!);
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'crypto',
          help: 'Negate crypto keys',
          children: [
            CommandNode.keyword(
              'key',
              help: 'Key operations',
              children: [
                CommandNode.keyword(
                  'zeroize',
                  help: 'Remove RSA keys',
                  children: [
                    CommandNode.keyword(
                      'rsa',
                      help: 'Remove RSA key pair',
                      handler: (_, _) {
                        d.device.config.rsaKeyBits = 0;
                        return '';
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'access-list',
          help: 'Remove a numbered access-list',
          children: [
            CommandNode.arg(
              'aclId',
              kind: ArgKind.integer,
              minInt: 1,
              maxInt: 199,
              displayToken: '<1-199>',
              help: 'Access list number',
              handler: (_, args) => _removeAcl(d, args['aclId']!),
            ),
          ],
        ),
        CommandNode.keyword(
          'interface',
          help: 'Remove a logical sub-interface or SVI',
          children: [
            CommandNode.rest(
              'ifSpec',
              help: 'Logical interface name',
              handler: (_, args) {
                final resolved = CiscoInterfaceParser.resolve(
                  d.device,
                  args['ifSpec']!,
                );
                if (resolved == null) return '% Interface not found';
                final cfg = d.device.config.interfaces[resolved];
                if (cfg == null ||
                    (!cfg.isSubInterface && !cfg.isSvi && !cfg.isLoopback)) {
                  return '% Cannot remove physical interface $resolved';
                }
                d.device.config.interfaces.remove(resolved);
                d.topology.recomputeLinkStates();
                return '';
              },
            ),
          ],
        ),
      ],
    ),
  ]);

  static CommandTree buildInterfaceConfig(CiscoIosDialect d) => CommandTree([
    _exitNode(d, IosMode.globalConfig),
    _endNode(d),
    _doNode(d),
    _interfaceJumpNode(d),
    _lineJumpNode(d),
    _routerJumpNode(d),
    CommandNode.keyword(
      'description',
      help: 'Interface specific description',
      children: [
        CommandNode.rest(
          'desc',
          help: 'Up to 240 characters describing this interface',
          handler: (_, args) {
            for (final name in d.targetInterfaces) {
              d.device.config.interfaces[name]?.description = args['desc']!;
            }
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'ip',
      help: 'Interface Internet Protocol config commands',
      children: [
        CommandNode.keyword(
          'helper-address',
          help: 'Specify a destination address for UDP broadcasts',
          children: [
            CommandNode.arg(
              'helperIp',
              kind: ArgKind.ipv4,
              help: 'IP destination address',
              handler: (_, args) {
                final helper = Ipv4Address.parse(args['helperIp']!);
                for (final name in d.targetInterfaces) {
                  d.device.config.interfaces[name]?.helperAddress = helper;
                }
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'address',
          help: 'Set the IP address of an interface',
          children: [
            CommandNode.keyword(
              'dhcp',
              help: 'IP Address negotiated via DHCP',
              handler: (_, _) {
                for (final name in d.targetInterfaces) {
                  final cfg = d.device.config.interfaces[name];
                  if (cfg == null) continue;
                  cfg
                    ..ipFromDhcp = true
                    ..ip = null
                    ..mask = null;
                  if (d.device.runtime.portState(name).lineProtocolUp) {
                    d.engine.startDhcpRenew(d.device.id, name);
                  }
                }
                return '';
              },
            ),
            CommandNode.arg(
              'ip',
              kind: ArgKind.ipv4,
              help: 'IP address',
              children: [
                CommandNode.arg(
                  'mask',
                  kind: ArgKind.subnetMask,
                  help: 'IP subnet mask',
                  handler: (_, args) =>
                      _setIpAddress(d, args['ip']!, args['mask']!),
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'access-group',
          help: 'Specify access control for packets',
          children: [
            CommandNode.arg(
              'acl',
              help: 'Access list number or name',
              children: [
                CommandNode.keyword(
                  'in',
                  help: 'Inbound packets',
                  handler: (_, args) => _setAccessGroup(d, args['acl']!, inbound: true),
                ),
                CommandNode.keyword(
                  'out',
                  help: 'Outbound packets',
                  handler: (_, args) => _setAccessGroup(d, args['acl']!, inbound: false),
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'nat',
          help: 'NAT interface commands',
          children: [
            CommandNode.keyword(
              'inside',
              help: 'Inside interface for address translation',
              handler: (_, _) => _setNatRole(d, NatRole.inside),
            ),
            CommandNode.keyword(
              'outside',
              help: 'Outside interface for address translation',
              handler: (_, _) => _setNatRole(d, NatRole.outside),
            ),
          ],
        ),
        CommandNode.keyword(
          'ospf',
          help: 'OSPF interface commands',
          children: [
            CommandNode.keyword(
              'cost',
              help: 'Interface cost',
              children: [
                CommandNode.arg(
                  'cost',
                  kind: ArgKind.integer,
                  minInt: 1,
                  maxInt: 65535,
                  help: 'Cost',
                  handler: (_, args) {
                    final cost = int.parse(args['cost']!);
                    for (final name in d.targetInterfaces) {
                      d.device.config.interfaces[name]?.ospfCost = cost;
                    }
                    return '';
                  },
                ),
              ],
            ),
            CommandNode.keyword(
              'priority',
              help: 'Router priority',
              children: [
                CommandNode.arg(
                  'prio',
                  kind: ArgKind.integer,
                  minInt: 0,
                  maxInt: 255,
                  help: 'Priority',
                  handler: (_, args) {
                    final prio = int.parse(args['prio']!);
                    for (final name in d.targetInterfaces) {
                      d.device.config.interfaces[name]?.ospfPriority = prio;
                    }
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'shutdown',
      help: 'Shutdown the selected interface',
      handler: (_, _) => _setShutdown(d, shutdown: true),
    ),
    CommandNode.keyword(
      'encapsulation',
      help: 'Set encapsulation type for a sub-interface',
      children: [
        CommandNode.keyword(
          'dot1Q',
          help: 'IEEE 802.1Q Virtual LAN',
          children: [
            CommandNode.arg(
              'vlanId',
              kind: ArgKind.integer,
              minInt: 1,
              maxInt: 4094,
              help: 'IEEE 802.1Q VLAN ID',
              handler: (_, args) => _setDot1q(d, int.parse(args['vlanId']!), native: false),
              children: [
                CommandNode.keyword(
                  'native',
                  help: 'Make this the native VLAN',
                  handler: (_, args) => _setDot1q(d, int.parse(args['vlanId']!), native: true),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'switchport',
      help: 'Set switching mode characteristics',
      handler: (_, _) => _setSwitchport(d, isRouted: false),
      children: [
        CommandNode.keyword(
          'mode',
          help: 'Set trunking mode of the interface',
          children: [
            CommandNode.keyword(
              'access',
              help: 'Set trunking mode to ACCESS unconditionally',
              handler: (_, _) => _setSwitchportMode(d, SwitchportMode.access),
            ),
            CommandNode.keyword(
              'trunk',
              help: 'Set trunking mode to TRUNK unconditionally',
              handler: (_, _) => _setSwitchportMode(d, SwitchportMode.trunk),
            ),
            CommandNode.keyword(
              'dynamic',
              help: 'Set trunking mode to dynamically negotiate',
              children: [
                CommandNode.keyword(
                  'auto',
                  help: 'Set trunking mode dynamic negotiation to auto',
                  handler: (_, _) =>
                      _setSwitchportMode(d, SwitchportMode.dynamicAuto),
                ),
                CommandNode.keyword(
                  'desirable',
                  help: 'Set trunking mode dynamic negotiation to desirable',
                  handler: (_, _) =>
                      _setSwitchportMode(d, SwitchportMode.dynamicDesirable),
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'nonegotiate',
          help: 'Device will not engage in negotiation protocol on this interface',
          handler: (_, _) {
            for (final name in d.targetInterfaces) {
              d.device.config.interfaces[name]?.nonegotiate = true;
            }
            return '';
          },
        ),
        CommandNode.keyword(
          'access',
          help: 'Set access mode characteristics of the interface',
          children: [
            CommandNode.keyword(
              'vlan',
              help: 'Set VLAN when interface is in access mode',
              children: [
                CommandNode.arg(
                  'vlanId',
                  kind: ArgKind.integer,
                  minInt: 1,
                  maxInt: 4094,
                  help: 'VLAN ID',
                  handler: (_, args) {
                    final vid = int.parse(args['vlanId']!);
                    var note = '';
                    if (!d.device.config.vlans.containsKey(vid)) {
                      d.device.config.vlans[vid] =
                          'VLAN${vid.toString().padLeft(4, '0')}';
                      note = '% Access VLAN does not exist. Creating vlan $vid';
                    }
                    for (final name in d.targetInterfaces) {
                      d.device.config.interfaces[name]?.accessVlan = vid;
                    }
                    d.topology.recomputeLinkStates();
                    return note;
                  },
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'trunk',
          help: 'Set trunking characteristics of the interface',
          children: [
            CommandNode.keyword(
              'native',
              help: 'Set trunking native characteristics',
              children: [
                CommandNode.keyword(
                  'vlan',
                  help: 'Set native VLAN when interface is in trunking mode',
                  children: [
                    CommandNode.arg(
                      'vlanId',
                      kind: ArgKind.integer,
                      minInt: 1,
                      maxInt: 4094,
                      help: 'Native VLAN ID',
                      handler: (_, args) {
                        final vid = int.parse(args['vlanId']!);
                        for (final name in d.targetInterfaces) {
                          d.device.config.interfaces[name]?.nativeVlan = vid;
                        }
                        return '';
                      },
                    ),
                  ],
                ),
              ],
            ),
            CommandNode.keyword(
              'allowed',
              help: 'Set allowed VLAN characteristics when interface is in trunking mode',
              children: [
                CommandNode.keyword(
                  'vlan',
                  help: 'Set allowed VLANs',
                  children: [
                    CommandNode.keyword(
                      'all',
                      help: 'All VLANs',
                      handler: (_, _) {
                        for (final name in d.targetInterfaces) {
                          d.device.config.interfaces[name]?.trunkAllowed = null;
                        }
                        d.topology.recomputeLinkStates();
                        return '';
                      },
                    ),
                    CommandNode.keyword(
                      'add',
                      help: 'VLANs to add to the current list',
                      children: [
                        CommandNode.rest(
                          'list',
                          help: 'VLAN IDs (e.g. 10,20-25)',
                          handler: (_, args) =>
                              _updateAllowedVlans(d, args['list']!, mode: 'add'),
                        ),
                      ],
                    ),
                    CommandNode.keyword(
                      'remove',
                      help: 'VLANs to remove from the current list',
                      children: [
                        CommandNode.rest(
                          'list',
                          help: 'VLAN IDs (e.g. 10,20)',
                          handler: (_, args) =>
                              _updateAllowedVlans(d, args['list']!, mode: 'remove'),
                        ),
                      ],
                    ),
                    CommandNode.rest(
                      'list',
                      help: 'VLAN IDs (e.g. 10,20,30-35)',
                      handler: (_, args) =>
                          _updateAllowedVlans(d, args['list']!, mode: 'set'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'port-security',
          help: 'Security related command',
          handler: (_, _) => _mutatePortSecurity(d, (cfg, _) {
            cfg.portSecurity ??= PortSecurityConfig();
            cfg.portSecurity!.enabled = true;
          }),
          children: [
            CommandNode.keyword(
              'maximum',
              help: 'Max secure addresses',
              children: [
                CommandNode.arg(
                  'max',
                  kind: ArgKind.integer,
                  minInt: 1,
                  maxInt: 132,
                  help: 'Maximum addresses',
                  handler: (_, args) {
                    final maxVal = int.parse(args['max']!);
                    return _mutatePortSecurity(d, (cfg, _) {
                      cfg.portSecurity ??= PortSecurityConfig();
                      cfg.portSecurity!.maxMacAddresses = maxVal;
                    });
                  },
                ),
              ],
            ),
            CommandNode.keyword(
              'mac-address',
              help: 'Secure mac address',
              children: [
                CommandNode.keyword(
                  'sticky',
                  help: 'Configure dynamic secure addresses as sticky',
                  handler: (_, _) => _mutatePortSecurity(d, (cfg, st) {
                    final ps = cfg.portSecurity ??= PortSecurityConfig();
                    ps.sticky = true;
                    for (final m in st.secureLearnedMacs) {
                      ps.allowedMacs.add(m.toCiscoString());
                    }
                    st.secureLearnedMacs.clear();
                  }),
                  children: [
                    CommandNode.arg(
                      'mac',
                      kind: ArgKind.custom,
                      validator: (t) => MacAddress.tryParse(t) != null,
                      displayToken: '<H.H.H>',
                      help: '48-bit MAC address',
                      handler: (_, args) {
                        final mac = MacAddress.parse(args['mac']!).toCiscoString();
                        return _mutatePortSecurity(d, (cfg, _) {
                          final ps = cfg.portSecurity ??= PortSecurityConfig();
                          ps.sticky = true;
                          ps.allowedMacs.add(mac);
                        });
                      },
                    ),
                  ],
                ),
                CommandNode.arg(
                  'mac',
                  kind: ArgKind.custom,
                  validator: (t) => MacAddress.tryParse(t) != null,
                  displayToken: '<H.H.H>',
                  help: '48-bit MAC address',
                  handler: (_, args) {
                    final mac = MacAddress.parse(args['mac']!).toCiscoString();
                    return _mutatePortSecurity(d, (cfg, _) {
                      final ps = cfg.portSecurity ??= PortSecurityConfig();
                      ps.allowedMacs.add(mac);
                    });
                  },
                ),
              ],
            ),
            CommandNode.keyword(
              'violation',
              help: 'Security violation mode',
              children: [
                for (final v in PortSecurityViolation.values)
                  CommandNode.keyword(
                    v.name,
                    help: 'Security violation ${v.name} mode',
                    handler: (_, _) => _mutatePortSecurity(d, (cfg, _) {
                      final ps = cfg.portSecurity ??= PortSecurityConfig();
                      ps.violation = v;
                    }),
                  ),
              ],
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'spanning-tree',
      help: 'Spanning Tree Subsystem',
      children: [
        CommandNode.keyword(
          'portfast',
          help: 'Enable an interface to move directly to forwarding on link up',
          handler: (_, _) {
            for (final name in d.targetInterfaces) {
              d.device.config.interfaces[name]?.portFast = true;
            }
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'clock',
      help: 'Configure serial interface clock',
      children: [
        CommandNode.keyword(
          'rate',
          help: 'Configure serial interface clock speed',
          children: [
            CommandNode.arg(
              'bps',
              kind: ArgKind.integer,
              minInt: 1200,
              maxInt: 4000000,
              help: 'Clock rate in bits per second',
              handler: (_, args) {
                final rate = int.parse(args['bps']!);
                for (final name in d.targetInterfaces) {
                  final spec = d.device.tryPort(name);
                  if (spec?.media != PortMedia.serial) {
                    return '% Clock rate is only valid on Serial interfaces';
                  }
                  d.device.config.interfaces[name]!.clockRate = rate;
                }
                d.topology.recomputeLinkStates();
                return '';
              },
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'no',
      help: 'Negate a command or set its defaults',
      children: [
        CommandNode.keyword(
          'shutdown',
          help: 'Enable the selected interface',
          handler: (_, _) => _setShutdown(d, shutdown: false),
        ),
        CommandNode.keyword(
          'switchport',
          help: 'Configure L3 routed switch port',
          handler: (_, _) => _setSwitchport(d, isRouted: true),
          children: [
            CommandNode.keyword(
              'nonegotiate',
              help: 'Re-enable DTP negotiation',
              handler: (_, _) {
                for (final name in d.targetInterfaces) {
                  d.device.config.interfaces[name]?.nonegotiate = false;
                }
                return '';
              },
            ),
            CommandNode.keyword(
              'port-security',
              help: 'Negate port security settings',
              handler: (_, _) => _mutatePortSecurity(d, (cfg, st) {
                cfg.portSecurity?.enabled = false;
                st.secureLearnedMacs.clear();
              }),
              children: [
                CommandNode.keyword(
                  'maximum',
                  help: 'Reset maximum secure addresses to default (1)',
                  handler: (_, _) => _mutatePortSecurity(d, (cfg, _) {
                    cfg.portSecurity?.maxMacAddresses = 1;
                  }),
                ),
                CommandNode.keyword(
                  'violation',
                  help: 'Reset violation mode to shutdown',
                  handler: (_, _) => _mutatePortSecurity(d, (cfg, _) {
                    cfg.portSecurity?.violation = PortSecurityViolation.shutdown;
                  }),
                ),
                CommandNode.keyword(
                  'mac-address',
                  help: 'Remove secure MAC configuration',
                  children: [
                    CommandNode.keyword(
                      'sticky',
                      help: 'Disable sticky MAC learning',
                      handler: (_, _) => _mutatePortSecurity(d, (cfg, _) {
                        cfg.portSecurity?.sticky = false;
                      }),
                      children: [
                        CommandNode.arg(
                          'mac',
                          kind: ArgKind.custom,
                          validator: (t) => MacAddress.tryParse(t) != null,
                          displayToken: '<H.H.H>',
                          help: '48-bit MAC address',
                          handler: (_, args) {
                            final mac = MacAddress.parse(args['mac']!).toCiscoString();
                            return _mutatePortSecurity(d, (cfg, _) {
                              cfg.portSecurity?.allowedMacs.remove(mac);
                            });
                          },
                        ),
                      ],
                    ),
                    CommandNode.arg(
                      'mac',
                      kind: ArgKind.custom,
                      validator: (t) => MacAddress.tryParse(t) != null,
                      displayToken: '<H.H.H>',
                      help: '48-bit MAC address',
                      handler: (_, args) {
                        final mac = MacAddress.parse(args['mac']!).toCiscoString();
                        return _mutatePortSecurity(d, (cfg, _) {
                          cfg.portSecurity?.allowedMacs.remove(mac);
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'spanning-tree',
          help: 'Negate interface spanning-tree command',
          children: [
            CommandNode.keyword(
              'portfast',
              help: 'Disable PortFast',
              handler: (_, _) {
                for (final name in d.targetInterfaces) {
                  d.device.config.interfaces[name]?.portFast = false;
                }
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'description',
          help: 'Remove interface description',
          handler: (_, _) {
            for (final name in d.targetInterfaces) {
              d.device.config.interfaces[name]?.description = null;
            }
            return '';
          },
        ),
        CommandNode.keyword(
          'ip',
          help: 'Negate interface IP configuration',
          children: [
            CommandNode.keyword(
              'helper-address',
              help: 'Remove DHCP relay helper address',
              handler: (_, _) {
                for (final name in d.targetInterfaces) {
                  d.device.config.interfaces[name]?.helperAddress = null;
                }
                return '';
              },
            ),
            CommandNode.keyword(
              'address',
              help: 'Remove IP address',
              handler: (_, _) {
                for (final name in d.targetInterfaces) {
                  final cfg = d.device.config.interfaces[name];
                  if (cfg == null) continue;
                  cfg
                    ..ip = null
                    ..mask = null
                    ..ipFromDhcp = false;
                }
                return '';
              },
            ),
            CommandNode.keyword(
              'access-group',
              help: 'Remove access control for packets',
              children: [
                CommandNode.keyword(
                  'in',
                  help: 'Inbound packets',
                  handler: (_, _) => _clearAccessGroup(d, null, inbound: true),
                ),
                CommandNode.keyword(
                  'out',
                  help: 'Outbound packets',
                  handler: (_, _) => _clearAccessGroup(d, null, inbound: false),
                ),
                CommandNode.arg(
                  'acl',
                  help: 'Access list number or name',
                  children: [
                    CommandNode.keyword(
                      'in',
                      help: 'Inbound packets',
                      handler: (_, args) => _clearAccessGroup(d, args['acl']!, inbound: true),
                    ),
                    CommandNode.keyword(
                      'out',
                      help: 'Outbound packets',
                      handler: (_, args) => _clearAccessGroup(d, args['acl']!, inbound: false),
                    ),
                  ],
                ),
              ],
            ),
            CommandNode.keyword(
              'nat',
              help: 'NAT interface commands',
              children: [
                CommandNode.keyword(
                  'inside',
                  help: 'Remove inside NAT role',
                  handler: (_, _) => _clearNatRole(d, NatRole.inside),
                ),
                CommandNode.keyword(
                  'outside',
                  help: 'Remove outside NAT role',
                  handler: (_, _) => _clearNatRole(d, NatRole.outside),
                ),
              ],
            ),
            CommandNode.keyword(
              'ospf',
              help: 'Negate OSPF interface commands',
              children: [
                CommandNode.keyword(
                  'cost',
                  help: 'Revert OSPF interface cost to default',
                  handler: (_, _) {
                    for (final name in d.targetInterfaces) {
                      d.device.config.interfaces[name]?.ospfCost = null;
                    }
                    return '';
                  },
                ),
                CommandNode.keyword(
                  'priority',
                  help: 'Revert OSPF interface priority to default',
                  handler: (_, _) {
                    for (final name in d.targetInterfaces) {
                      d.device.config.interfaces[name]?.ospfPriority = null;
                    }
                    return '';
                  },
                ),
              ],
            ),
          ],
        ),
        CommandNode.keyword(
          'clock',
          help: 'Remove serial clock rate',
          children: [
            CommandNode.keyword(
              'rate',
              help: 'Remove serial clock rate',
              handler: (_, _) {
                for (final name in d.targetInterfaces) {
                  d.device.config.interfaces[name]?.clockRate = null;
                }
                d.topology.recomputeLinkStates();
                return '';
              },
            ),
          ],
        ),
      ],
    ),
  ]);

  static CommandTree buildLineConfig(CiscoIosDialect d) => CommandTree([
    _exitNode(d, IosMode.globalConfig),
    _endNode(d),
    _doNode(d),
    CommandNode.keyword(
      'password',
      help: 'Set a password',
      children: [
        CommandNode.arg(
          'pw',
          help: 'Line password',
          handler: (_, args) {
            d.currentLineConfig.password = args['pw']!;
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'login',
      help: 'Enable password checking',
      handler: (_, _) {
        d.currentLineConfig.login = true;
        if (d.activeLine.startsWith('vty')) {
          d.device.config.vtyLoginLocal = false;
        }
        return '';
      },
      children: [
        CommandNode.keyword(
          'local',
          help: 'Local password checking',
          handler: (_, _) {
            d.currentLineConfig.login = true;
            if (d.activeLine.startsWith('vty')) {
              d.device.config.vtyLoginLocal = true;
            }
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'transport',
      help: 'Define transport protocols for line',
      children: [
        CommandNode.keyword(
          'input',
          help: 'Define which protocols to use when connecting to the terminal server',
          children: [
            for (final proto in const ['ssh', 'telnet', 'all', 'none'])
              CommandNode.keyword(
                proto,
                help: 'Allow $proto transport input',
                handler: (_, _) {
                  if (d.activeLine.startsWith('vty')) {
                    d.device.config.vtyTransportInput = proto;
                  }
                  return '';
                },
              ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'no',
      help: 'Negate a line command',
      children: [
        CommandNode.keyword(
          'password',
          help: 'Remove line password',
          handler: (_, _) {
            d.currentLineConfig.password = null;
            return '';
          },
        ),
        CommandNode.keyword(
          'login',
          help: 'Disable password checking',
          handler: (_, _) {
            d.currentLineConfig.login = false;
            if (d.activeLine.startsWith('vty')) {
              d.device.config.vtyLoginLocal = false;
            }
            return '';
          },
        ),
        CommandNode.keyword(
          'transport',
          help: 'Reset transport protocol',
          children: [
            CommandNode.keyword(
              'input',
              help: 'Reset transport input to default',
              handler: (_, _) {
                if (d.activeLine.startsWith('vty')) {
                  d.device.config.vtyTransportInput = 'telnet';
                }
                return '';
              },
            ),
          ],
        ),
      ],
    ),
  ]);

  static CommandNode _vlanJumpNode(CiscoIosDialect d) => CommandNode.keyword(
    'vlan',
    help: 'VLAN commands',
    children: [
      CommandNode.arg(
        'vlanId',
        kind: ArgKind.integer,
        minInt: 1,
        maxInt: 4094,
        help: 'ISL VLAN IDs 1-4094',
        handler: (_, args) => d.enterVlan(int.parse(args['vlanId']!)),
      ),
    ],
  );

  static CommandTree buildDhcpPoolConfig(CiscoIosDialect d) => CommandTree([
    _exitNode(d, IosMode.globalConfig),
    _endNode(d),
    _doNode(d),
    CommandNode.keyword(
      'network',
      help: 'Network number and mask',
      children: [
        CommandNode.arg(
          'net',
          kind: ArgKind.ipv4,
          help: 'Network number',
          children: [
            CommandNode.arg(
              'mask',
              kind: ArgKind.subnetMask,
              help: 'Subnet mask',
              handler: (_, args) {
                final pool = d.currentDhcpPool;
                if (pool != null) {
                  pool
                    ..network = Ipv4Address.parse(args['net']!)
                    ..mask = SubnetMask.parse(args['mask']!);
                }
                return '';
              },
            ),
          ],
        ),
      ],
    ),
    CommandNode.keyword(
      'default-router',
      help: 'Default routers',
      children: [
        CommandNode.arg(
          'gw',
          kind: ArgKind.ipv4,
          help: 'Router IP address',
          handler: (_, args) {
            d.currentDhcpPool?.defaultRouter = Ipv4Address.parse(args['gw']!);
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'dns-server',
      help: 'DNS servers',
      children: [
        CommandNode.arg(
          'dns',
          kind: ArgKind.ipv4,
          help: 'DNS server IP address',
          handler: (_, args) {
            d.currentDhcpPool?.dnsServer = Ipv4Address.parse(args['dns']!);
            return '';
          },
        ),
      ],
    ),
  ]);

  static CommandTree buildRouterRipConfig(CiscoIosDialect d) => CommandTree([
    _exitNode(d, IosMode.globalConfig),
    _endNode(d),
    _doNode(d),
    _interfaceJumpNode(d),
    _routerJumpNode(d),
    CommandNode.keyword(
      'version',
      help: 'Set routing protocol version',
      children: [
        CommandNode.arg(
          'ver',
          kind: ArgKind.integer,
          minInt: 1,
          maxInt: 2,
          help: 'RIP version (1 or 2)',
          handler: (_, args) {
            d.device.config.rip?.version = int.parse(args['ver']!);
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'network',
      help: 'Enable routing on an IP network',
      children: [
        CommandNode.arg(
          'net',
          kind: ArgKind.ipv4,
          help: 'Classful network address',
          handler: (_, args) {
            final rip = d.device.config.rip;
            if (rip == null) return '';
            final net = RipModule.classfulNetwork(Ipv4Address.parse(args['net']!));
            if (!rip.networks.contains(net)) {
              rip.networks.add(net);
            }
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'auto-summary',
      help: 'Enable automatic network number summarization',
      handler: (_, _) {
        d.device.config.rip?.autoSummary = true;
        return '';
      },
    ),
    CommandNode.keyword(
      'default-information',
      help: 'Control distribution of default information',
      children: [
        CommandNode.keyword(
          'originate',
          help: 'Distribute a default route',
          handler: (_, _) {
            d.device.config.rip?.defaultInfoOriginate = true;
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'passive-interface',
      help: 'Suppress routing updates on an interface',
      children: [
        CommandNode.rest(
          'ifSpec',
          help: 'Interface name',
          handler: (_, args) {
            final resolved = CiscoInterfaceParser.resolve(d.device, args['ifSpec']!);
            if (resolved == null) return "% Invalid input detected at '^' marker.";
            d.device.config.rip?.passiveInterfaces.add(resolved);
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'no',
      help: 'Negate a command or set its defaults',
      children: [
        CommandNode.keyword(
          'auto-summary',
          help: 'Disable automatic network number summarization',
          handler: (_, _) {
            d.device.config.rip?.autoSummary = false;
            return '';
          },
        ),
        CommandNode.keyword(
          'version',
          help: 'Reset RIP version to default',
          handler: (_, _) {
            d.device.config.rip?.version = 1;
            return '';
          },
        ),
        CommandNode.keyword(
          'network',
          help: 'Remove a network from RIP',
          children: [
            CommandNode.arg(
              'net',
              kind: ArgKind.ipv4,
              help: 'Network address',
              handler: (_, args) {
                final rip = d.device.config.rip;
                if (rip == null) return '';
                final net = RipModule.classfulNetwork(Ipv4Address.parse(args['net']!));
                rip.networks.remove(net);
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'default-information',
          help: 'Stop originating default route',
          children: [
            CommandNode.keyword(
              'originate',
              help: 'Stop originating default route',
              handler: (_, _) {
                d.device.config.rip?.defaultInfoOriginate = false;
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'passive-interface',
          help: 'Re-enable routing updates on an interface',
          children: [
            CommandNode.rest(
              'ifSpec',
              help: 'Interface name',
              handler: (_, args) {
                final resolved = CiscoInterfaceParser.resolve(d.device, args['ifSpec']!);
                if (resolved == null) return "% Invalid input detected at '^' marker.";
                d.device.config.rip?.passiveInterfaces.remove(resolved);
                return '';
              },
            ),
          ],
        ),
      ],
    ),
  ]);

  static CommandTree buildRouterOspfConfig(CiscoIosDialect d) => CommandTree([
    _exitNode(d, IosMode.globalConfig),
    _endNode(d),
    _doNode(d),
    _interfaceJumpNode(d),
    _routerJumpNode(d),
    CommandNode.keyword(
      'router-id',
      help: 'Router-id for this OSPF process',
      children: [
        CommandNode.arg(
          'rid',
          kind: ArgKind.ipv4,
          help: 'OSPF router-id in IP address format',
          handler: (_, args) {
            final rid = Ipv4Address.parse(args['rid']!);
            d.device.config.ospf?.routerId = rid;
            d.device.runtime.ospf.electedRouterId = rid;
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'network',
      help: 'Enable routing on an IP network',
      children: [
        CommandNode.arg(
          'net',
          kind: ArgKind.ipv4,
          help: 'Network number',
          children: [
            CommandNode.arg(
              'wc',
              kind: ArgKind.ipv4,
              help: 'OSPF wild card bits',
              children: [
                CommandNode.keyword(
                  'area',
                  help: 'Set the OSPF area ID',
                  children: [
                    CommandNode.arg(
                      'areaId',
                      kind: ArgKind.integer,
                      minInt: 0,
                      maxInt: 4294967295,
                      help: 'OSPF area ID as a decimal value',
                      handler: (_, args) {
                        final ospf = d.device.config.ospf;
                        if (ospf == null) return '';
                        final stmt = OspfNetworkStatement(
                          network: Ipv4Address.parse(args['net']!),
                          wildcard: Ipv4Address.parse(args['wc']!),
                          area: int.parse(args['areaId']!),
                        );
                        if (!ospf.networks.contains(stmt)) {
                          ospf.networks.add(stmt);
                        }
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
    CommandNode.keyword(
      'passive-interface',
      help: 'Suppress routing updates on an interface',
      children: [
        CommandNode.rest(
          'ifSpec',
          help: 'Interface name',
          handler: (_, args) {
            final resolved = CiscoInterfaceParser.resolve(d.device, args['ifSpec']!);
            if (resolved == null) return "% Invalid input detected at '^' marker.";
            d.device.config.ospf?.passiveInterfaces.add(resolved);
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'default-information',
      help: 'Control distribution of default information',
      children: [
        CommandNode.keyword(
          'originate',
          help: 'Distribute a default route',
          handler: (_, _) {
            d.device.config.ospf?.defaultInfoOriginate = true;
            return '';
          },
        ),
      ],
    ),
    CommandNode.keyword(
      'no',
      help: 'Negate a command or set its defaults',
      children: [
        CommandNode.keyword(
          'router-id',
          help: 'Clear manual OSPF router-id',
          handler: (_, _) {
            d.device.config.ospf?.routerId = null;
            return '';
          },
        ),
        CommandNode.keyword(
          'network',
          help: 'Remove an OSPF network statement',
          children: [
            CommandNode.arg(
              'net',
              kind: ArgKind.ipv4,
              help: 'Network number',
              children: [
                CommandNode.arg(
                  'wc',
                  kind: ArgKind.ipv4,
                  help: 'OSPF wild card bits',
                  children: [
                    CommandNode.keyword(
                      'area',
                      help: 'OSPF area ID',
                      children: [
                        CommandNode.arg(
                          'areaId',
                          kind: ArgKind.integer,
                          minInt: 0,
                          maxInt: 4294967295,
                          help: 'Area ID',
                          handler: (_, args) {
                            final stmt = OspfNetworkStatement(
                              network: Ipv4Address.parse(args['net']!),
                              wildcard: Ipv4Address.parse(args['wc']!),
                              area: int.parse(args['areaId']!),
                            );
                            d.device.config.ospf?.networks.remove(stmt);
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
        CommandNode.keyword(
          'passive-interface',
          help: 'Re-enable OSPF on an interface',
          children: [
            CommandNode.rest(
              'ifSpec',
              help: 'Interface name',
              handler: (_, args) {
                final resolved = CiscoInterfaceParser.resolve(d.device, args['ifSpec']!);
                if (resolved == null) return "% Invalid input detected at '^' marker.";
                d.device.config.ospf?.passiveInterfaces.remove(resolved);
                return '';
              },
            ),
          ],
        ),
        CommandNode.keyword(
          'default-information',
          help: 'Stop originating default route',
          children: [
            CommandNode.keyword(
              'originate',
              help: 'Stop originating default route',
              handler: (_, _) {
                d.device.config.ospf?.defaultInfoOriginate = false;
                return '';
              },
            ),
          ],
        ),
      ],
    ),
  ]);

  static CommandTree buildVlanConfig(CiscoIosDialect d) => CommandTree([
    _exitNode(d, IosMode.globalConfig),
    _endNode(d),
    _doNode(d),
    _vlanJumpNode(d),
    CommandNode.keyword(
      'name',
      help: 'Ascii name of the VLAN',
      children: [
        CommandNode.arg(
          'vlanName',
          help: 'The ascii name for the VLAN',
          handler: (_, args) {
            final vid = d.activeVlanId;
            if (vid != null) {
              d.device.config.vlans[vid] = args['vlanName']!;
            }
            return '';
          },
        ),
      ],
    ),
  ]);

  static CommandNode _naclExitNode(CiscoIosDialect d) => CommandNode.keyword(
    'exit',
    help: 'Exit from access-list configuration mode',
    handler: (_, _) {
      d.activeAclName = null;
      d.mode = IosMode.globalConfig;
      return '';
    },
  );

  static CommandNode _naclEndNode(CiscoIosDialect d) => CommandNode.keyword(
    'end',
    help: 'Exit from configure mode',
    handler: (_, _) {
      d.activeAclName = null;
      d.mode = IosMode.privExec;
      return '%SYS-5-CONFIG_I: Configured from console by console';
    },
  );

  static CommandTree buildStdNaclConfig(CiscoIosDialect d) => CommandTree([
    _naclExitNode(d),
    _naclEndNode(d),
    _doNode(d),
    _stdActionNode(
      AclAction.permit,
      (_, entry) => _mutateActiveAcl(d, AclType.standard, entry),
    ),
    _stdActionNode(
      AclAction.deny,
      (_, entry) => _mutateActiveAcl(d, AclType.standard, entry),
    ),
    CommandNode.keyword(
      'no',
      help: 'Negate an access-list entry',
      children: [
        _stdActionNode(
          AclAction.permit,
          (_, entry) => _mutateActiveAcl(d, AclType.standard, entry, remove: true),
        ),
        _stdActionNode(
          AclAction.deny,
          (_, entry) => _mutateActiveAcl(d, AclType.standard, entry, remove: true),
        ),
        CommandNode.arg(
          'seq',
          kind: ArgKind.integer,
          minInt: 1,
          maxInt: 2147483647,
          help: 'Sequence number to delete',
          handler: (_, args) => _removeAclSequence(d, int.parse(args['seq']!)),
        ),
      ],
    ),
  ]);

  static CommandTree buildExtNaclConfig(CiscoIosDialect d) => CommandTree([
    _naclExitNode(d),
    _naclEndNode(d),
    _doNode(d),
    _extActionNode(
      AclAction.permit,
      (_, entry) => _mutateActiveAcl(d, AclType.extended, entry),
    ),
    _extActionNode(
      AclAction.deny,
      (_, entry) => _mutateActiveAcl(d, AclType.extended, entry),
    ),
    CommandNode.keyword(
      'no',
      help: 'Negate an access-list entry',
      children: [
        _extActionNode(
          AclAction.permit,
          (_, entry) => _mutateActiveAcl(d, AclType.extended, entry, remove: true),
        ),
        _extActionNode(
          AclAction.deny,
          (_, entry) => _mutateActiveAcl(d, AclType.extended, entry, remove: true),
        ),
        CommandNode.arg(
          'seq',
          kind: ArgKind.integer,
          minInt: 1,
          maxInt: 2147483647,
          help: 'Sequence number to delete',
          handler: (_, args) => _removeAclSequence(d, int.parse(args['seq']!)),
        ),
      ],
    ),
  ]);

  static const Map<String, int> _aclWellKnownPorts = {
    'www': 80,
    'http': 80,
    'https': 443,
    'dns': 53,
    'domain': 53,
    'telnet': 23,
    'ssh': 22,
    'ftp': 21,
    'ftp-data': 20,
    'smtp': 25,
    'tftp': 69,
    'snmp': 161,
    'bootps': 67,
    'bootpc': 68,
  };

  static int? _parseAclPort(String raw) {
    final named = _aclWellKnownPorts[raw.toLowerCase()];
    if (named != null) return named;
    final numPort = int.tryParse(raw);
    if (numPort != null && numPort >= 1 && numPort <= 65535) return numPort;
    return null;
  }

  static bool _isValidAclPort(String raw) => _parseAclPort(raw) != null;

  static CommandNode _stdActionNode(
    AclAction action,
    String Function(Map<String, String> args, AclEntry entry) onEntry,
  ) =>
      CommandNode.keyword(
        action.name,
        help: 'Specify packets to ${action.name}',
        children: [
          CommandNode.keyword(
            'any',
            help: 'Any source host',
            handler: (_, args) => onEntry(args, AclEntry(action: action)),
          ),
          CommandNode.keyword(
            'host',
            help: 'A single source host',
            children: [
              CommandNode.arg(
                'srcIp',
                kind: ArgKind.ipv4,
                help: 'Source address',
                handler: (_, args) => onEntry(
                  args,
                  AclEntry(
                    action: action,
                    srcIp: Ipv4Address.parse(args['srcIp']!),
                    srcWildcard: Ipv4Address.zero,
                  ),
                ),
              ),
            ],
          ),
          CommandNode.arg(
            'srcIp',
            kind: ArgKind.ipv4,
            help: 'Address to match',
            handler: (_, args) => onEntry(
              args,
              AclEntry(
                action: action,
                srcIp: Ipv4Address.parse(args['srcIp']!),
                srcWildcard: Ipv4Address.zero,
              ),
            ),
            children: [
              CommandNode.arg(
                'srcWc',
                kind: ArgKind.ipv4,
                help: 'Wildcard bits',
                handler: (_, args) => onEntry(
                  args,
                  AclEntry(
                    action: action,
                    srcIp: Ipv4Address.parse(args['srcIp']!),
                    srcWildcard: Ipv4Address.parse(args['srcWc']!),
                  ),
                ),
              ),
            ],
          ),
        ],
      );

  static String _buildExtEntry(
    Map<String, String> args, {
    required AclAction action,
    required AclProtocol proto,
    required String? srcIpKey,
    required String? srcWcKey,
    required bool dstAny,
    required bool dstHost,
    String? portRaw,
    required String Function(Map<String, String> args, AclEntry entry) onEntry,
  }) {
    final srcIp = srcIpKey != null ? Ipv4Address.parse(args[srcIpKey]!) : null;
    final srcWc = srcIp == null
        ? null
        : (srcWcKey != null ? Ipv4Address.parse(args[srcWcKey]!) : Ipv4Address.zero);
    final dstIp = dstAny ? null : Ipv4Address.parse(args['dstIp']!);
    final dstWc = dstAny
        ? null
        : (dstHost ? Ipv4Address.zero : Ipv4Address.parse(args['dstWc']!));
    final port = portRaw == null ? null : _parseAclPort(portRaw);
    return onEntry(
      args,
      AclEntry(
        action: action,
        protocol: proto,
        srcIp: srcIp,
        srcWildcard: srcWc,
        dstIp: dstIp,
        dstWildcard: dstWc,
        dstPortEq: port,
      ),
    );
  }

  static List<CommandNode> _extDstNodes(
    AclAction action,
    AclProtocol proto, {
    String? srcIpKey,
    String? srcWcKey,
    required String Function(Map<String, String> args, AclEntry entry) onEntry,
  }) {
    final allowPort = proto == AclProtocol.tcp || proto == AclProtocol.udp;
    List<CommandNode> eqFor({required bool dstAny, required bool dstHost}) {
      if (!allowPort) return const [];
      return [
        CommandNode.keyword(
          'eq',
          help: 'Match only packets on a given port number',
          children: [
            CommandNode.arg(
              'port',
              kind: ArgKind.custom,
              validator: _isValidAclPort,
              displayToken: '<port|www|http|dns|domain|telnet|ssh>',
              help: 'Port number or name',
              handler: (_, args) => _buildExtEntry(
                args,
                action: action,
                proto: proto,
                srcIpKey: srcIpKey,
                srcWcKey: srcWcKey,
                dstAny: dstAny,
                dstHost: dstHost,
                portRaw: args['port'],
                onEntry: onEntry,
              ),
            ),
          ],
        ),
      ];
    }

    return [
      CommandNode.keyword(
        'any',
        help: 'Any destination host',
        handler: (_, args) => _buildExtEntry(
          args,
          action: action,
          proto: proto,
          srcIpKey: srcIpKey,
          srcWcKey: srcWcKey,
          dstAny: true,
          dstHost: false,
          onEntry: onEntry,
        ),
        children: eqFor(dstAny: true, dstHost: false),
      ),
      CommandNode.keyword(
        'host',
        help: 'A single destination host',
        children: [
          CommandNode.arg(
            'dstIp',
            kind: ArgKind.ipv4,
            help: 'Destination address',
            handler: (_, args) => _buildExtEntry(
              args,
              action: action,
              proto: proto,
              srcIpKey: srcIpKey,
              srcWcKey: srcWcKey,
              dstAny: false,
              dstHost: true,
              onEntry: onEntry,
            ),
            children: eqFor(dstAny: false, dstHost: true),
          ),
        ],
      ),
      CommandNode.arg(
        'dstIp',
        kind: ArgKind.ipv4,
        help: 'Destination address',
        children: [
          CommandNode.arg(
            'dstWc',
            kind: ArgKind.ipv4,
            help: 'Destination wildcard bits',
            handler: (_, args) => _buildExtEntry(
              args,
              action: action,
              proto: proto,
              srcIpKey: srcIpKey,
              srcWcKey: srcWcKey,
              dstAny: false,
              dstHost: false,
              onEntry: onEntry,
            ),
            children: eqFor(dstAny: false, dstHost: false),
          ),
        ],
      ),
    ];
  }

  static CommandNode _extActionNode(
    AclAction action,
    String Function(Map<String, String> args, AclEntry entry) onEntry,
  ) =>
      CommandNode.keyword(
        action.name,
        help: 'Specify packets to ${action.name}',
        children: [
          for (final proto in AclProtocol.values)
            CommandNode.keyword(
              proto.name,
              help: 'Match ${proto.name.toUpperCase()} packets',
              children: [
                CommandNode.keyword(
                  'any',
                  help: 'Any source host',
                  children: _extDstNodes(action, proto, onEntry: onEntry),
                ),
                CommandNode.keyword(
                  'host',
                  help: 'A single source host',
                  children: [
                    CommandNode.arg(
                      'srcIp',
                      kind: ArgKind.ipv4,
                      help: 'Source address',
                      children: _extDstNodes(
                        action,
                        proto,
                        srcIpKey: 'srcIp',
                        onEntry: onEntry,
                      ),
                    ),
                  ],
                ),
                CommandNode.arg(
                  'srcIp',
                  kind: ArgKind.ipv4,
                  help: 'Source address',
                  children: [
                    CommandNode.arg(
                      'srcWc',
                      kind: ArgKind.ipv4,
                      help: 'Source wildcard bits',
                      children: _extDstNodes(
                        action,
                        proto,
                        srcIpKey: 'srcIp',
                        srcWcKey: 'srcWc',
                        onEntry: onEntry,
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      );

  static String _mutateActiveAcl(
    CiscoIosDialect d,
    AclType type,
    AclEntry entry, {
    bool remove = false,
  }) {
    final name = d.activeAclName;
    if (name == null) return '';
    return _mutateAclEntry(d, name, type, entry, remove: remove);
  }

  static String _mutateAclEntry(
    CiscoIosDialect d,
    String aclName,
    AclType type,
    AclEntry entry, {
    bool remove = false,
  }) {
    if (remove) {
      final acl = d.device.config.accessLists[aclName];
      if (acl != null && acl.type == type) {
        acl.entries.remove(entry);
        d.device.runtime.aclHits.remove(aclName);
      }
      return '';
    }
    final existing = d.device.config.accessLists[aclName];
    if (existing != null && existing.type != type) {
      return '% Access list $aclName already exists with a different type.';
    }
    final acl = d.device.config.accessLists.putIfAbsent(
      aclName,
      () => AccessListConfig(name: aclName, type: type),
    );
    if (!acl.entries.contains(entry)) {
      acl.entries.add(entry);
    }
    return '';
  }

  static String _removeAcl(
    CiscoIosDialect d,
    String aclName, {
    AclType? expectedType,
  }) {
    final existing = d.device.config.accessLists[aclName];
    if (existing == null) return '';
    if (expectedType != null && existing.type != expectedType) {
      return '% Access list $aclName is not a ${expectedType.name} ACL.';
    }
    d.device.config.accessLists.remove(aclName);
    d.device.runtime.aclHits.remove(aclName);
    return '';
  }

  static String _removeAclSequence(CiscoIosDialect d, int seq) {
    final name = d.activeAclName;
    if (name == null) return '';
    final acl = d.device.config.accessLists[name];
    if (acl == null || seq % 10 != 0) return '';
    final idx = (seq ~/ 10) - 1;
    if (idx < 0 || idx >= acl.entries.length) return '';
    acl.entries.removeAt(idx);
    d.device.runtime.aclHits.remove(name);
    return '';
  }

  static String _setAccessGroup(
    CiscoIosDialect d,
    String aclName, {
    required bool inbound,
  }) {
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null) continue;
      if (inbound) {
        cfg.aclIn = aclName;
      } else {
        cfg.aclOut = aclName;
      }
    }
    return '';
  }

  static String _clearAccessGroup(
    CiscoIosDialect d,
    String? aclName, {
    required bool inbound,
  }) {
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null) continue;
      if (inbound) {
        if (aclName == null || cfg.aclIn == aclName) {
          cfg.aclIn = null;
        }
      } else {
        if (aclName == null || cfg.aclOut == aclName) {
          cfg.aclOut = null;
        }
      }
    }
    return '';
  }

  static CommandNode _natSourceNode(
    CiscoIosDialect d, {
    required bool remove,
  }) =>
      CommandNode.keyword(
        'nat',
        help: 'NAT configuration commands',
        children: [
          CommandNode.keyword(
            'inside',
            help: 'Inside address translation',
            children: [
              CommandNode.keyword(
                'source',
                help: 'Source address translation',
                children: [
                  CommandNode.keyword(
                    'static',
                    help: 'Specify static local->global mapping',
                    children: [
                      CommandNode.arg(
                        'localIp',
                        kind: ArgKind.ipv4,
                        help: 'Inside local IP address',
                        children: [
                          CommandNode.arg(
                            'globalIp',
                            kind: ArgKind.ipv4,
                            help: 'Inside global IP address',
                            handler: (_, args) => _mutateStaticNat(
                              d,
                              args['localIp']!,
                              args['globalIp']!,
                              remove: remove,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  CommandNode.keyword(
                    'list',
                    help: 'Specify access list describing local addresses',
                    children: [
                      CommandNode.arg(
                        'acl',
                        help: 'Access list number or name',
                        children: [
                          CommandNode.keyword(
                            'interface',
                            help: 'Specify interface for global address',
                            children: [
                              CommandNode.arg(
                                'iface',
                                help: 'Interface name',
                                handler: remove
                                    ? (_, args) => _mutatePatOverload(
                                          d,
                                          args['acl']!,
                                          args['iface']!,
                                          remove: true,
                                        )
                                    : null,
                                children: [
                                  CommandNode.keyword(
                                    'overload',
                                    help: 'Overload an address translation',
                                    handler: (_, args) => _mutatePatOverload(
                                      d,
                                      args['acl']!,
                                      args['iface']!,
                                      remove: remove,
                                    ),
                                  ),
                                  CommandNode.arg(
                                    'ifaceNum',
                                    help: 'Interface number',
                                    handler: remove
                                        ? (_, args) => _mutatePatOverload(
                                              d,
                                              args['acl']!,
                                              '${args['iface']!}${args['ifaceNum']!}',
                                              remove: true,
                                            )
                                        : null,
                                    children: [
                                      CommandNode.keyword(
                                        'overload',
                                        help: 'Overload an address translation',
                                        handler: (_, args) => _mutatePatOverload(
                                          d,
                                          args['acl']!,
                                          '${args['iface']!}${args['ifaceNum']!}',
                                          remove: remove,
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
                  ),
                ],
              ),
            ],
          ),
        ],
      );

  static String _generateRsaKey(CiscoIosDialect d, int bits) {
    final domain = d.device.config.domainName;
    if (domain == null || domain.isEmpty) {
      return '% Please define a domain-name first.';
    }
    d.device.config.rsaKeyBits = bits;
    final keyName = '${d.device.config.hostname}.$domain';
    return '% The name for the keys will be: $keyName\n'
        '% Generating $bits bit RSA keys, keys will be non-exportable...[OK]\n'
        'Key generation complete ($bits bits)';
  }

  static String _setNatRole(CiscoIosDialect d, NatRole role) {
    if (d.device.role == DeviceRole.l2Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    for (final name in d.targetInterfaces) {
      d.device.config.interfaces[name]?.natRole = role;
    }
    return '';
  }

  static String _clearNatRole(CiscoIosDialect d, NatRole expected) {
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg != null && cfg.natRole == expected) {
        cfg.natRole = NatRole.none;
      }
    }
    return '';
  }

  static String _mutateStaticNat(
    CiscoIosDialect d,
    String localStr,
    String globalStr, {
    required bool remove,
  }) {
    if (d.device.role == DeviceRole.l2Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    final localIp = Ipv4Address.parse(localStr);
    final globalIp = Ipv4Address.parse(globalStr);
    final rule = StaticNatRule(insideLocal: localIp, insideGlobal: globalIp);
    if (remove) {
      d.device.config.staticNatRules.remove(rule);
      d.device.runtime.natTranslations.removeWhere(
        (e) =>
            e.isStatic &&
            e.insideLocal == localIp &&
            e.insideGlobal == globalIp,
      );
      return '';
    }
    if (d.device.config.staticNatRules.contains(rule)) return '';
    if (d.device.config.staticNatRules.any(
      (r) => r.insideLocal == localIp || r.insideGlobal == globalIp,
    )) {
      return '% Similar static entry already exists';
    }
    d.device.config.staticNatRules.add(rule);
    return '';
  }

  static String _mutatePatOverload(
    CiscoIosDialect d,
    String aclName,
    String rawIface, {
    required bool remove,
  }) {
    if (d.device.role == DeviceRole.l2Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    final resolved = CiscoInterfaceParser.resolve(d.device, rawIface);
    if (resolved == null) {
      return "% Invalid input detected at '^' marker.";
    }
    final rule = PatOverloadRule(aclName: aclName, outsideInterface: resolved);
    if (remove) {
      d.device.config.patRules.remove(rule);
      final outIp = d.device.config.interfaces[resolved]?.ip;
      if (outIp != null) {
        d.device.runtime.natTranslations.removeWhere(
          (e) => !e.isStatic && e.insideGlobal == outIp,
        );
      }
      return '';
    }
    if (!d.device.config.patRules.contains(rule)) {
      d.device.config.patRules.add(rule);
    }
    return '';
  }

  static String _setDot1q(
    CiscoIosDialect d,
    int vlanId, {
    required bool native,
  }) {
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null || !cfg.isSubInterface) {
        return '% Encapsulation dot1Q is only valid on sub-interfaces.';
      }
      cfg
        ..dot1qVlan = vlanId
        ..dot1qNative = native;
    }
    return '';
  }

  static String _setSwitchport(CiscoIosDialect d, {required bool isRouted}) {
    if (d.device.role != DeviceRole.l3Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null || cfg.isSvi || cfg.isLoopback) continue;
      cfg.isRoutedPort = isRouted;
    }
    d.topology.recomputeLinkStates();
    return '';
  }

  static String _setSwitchportMode(CiscoIosDialect d, SwitchportMode mode) {
    if (d.device.role != DeviceRole.l2Switch &&
        d.device.role != DeviceRole.l3Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null || cfg.isSvi || cfg.isRoutedPort) continue;
      cfg.mode = mode;
      final st = d.device.runtime.portState(name);
      if (mode == SwitchportMode.trunk) {
        st.switchMode = OperationalSwitchMode.trunk;
      } else if (mode == SwitchportMode.access) {
        st.switchMode = OperationalSwitchMode.access;
      }
    }
    d.topology.recomputeLinkStates();
    return '';
  }

  static String _updateAllowedVlans(
    CiscoIosDialect d,
    String spec, {
    required String mode,
  }) {
    final parsed = <int>{};
    for (final part in spec.split(',')) {
      final p = part.trim();
      if (p.isEmpty) continue;
      if (p.contains('-')) {
        final bounds = p.split('-');
        if (bounds.length != 2) return '% Invalid VLAN list.';
        final a = int.tryParse(bounds[0].trim());
        final b = int.tryParse(bounds[1].trim());
        if (a == null || b == null || a < 1 || b > 4094 || a > b) {
          return '% Invalid VLAN list.';
        }
        for (var v = a; v <= b; v++) {
          parsed.add(v);
        }
      } else {
        final v = int.tryParse(p);
        if (v == null || v < 1 || v > 4094) return '% Invalid VLAN list.';
        parsed.add(v);
      }
    }
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null) continue;
      if (mode == 'set') {
        cfg.trunkAllowed = Set<int>.of(parsed);
      } else if (mode == 'add') {
        cfg.trunkAllowed = {...(cfg.trunkAllowed ?? <int>{}), ...parsed};
      } else if (mode == 'remove') {
        final cur = cfg.trunkAllowed ?? Set<int>.of(d.device.config.vlans.keys);
        cur.removeAll(parsed);
        cfg.trunkAllowed = cur;
      }
    }
    d.topology.recomputeLinkStates();
    return '';
  }

  static String _setIpAddress(
    CiscoIosDialect d,
    String ipStr,
    String maskStr,
  ) {
    final ip = Ipv4Address.parse(ipStr);
    final mask = SubnetMask.parse(maskStr);
    final net = mask.networkOf(ip);
    final bcast = mask.broadcastOf(ip);
    if (mask.prefixLength < 31 && (ip == net || ip == bcast)) {
      return '% Bad mask /$mask for address $ip';
    }
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null) continue;
      if (d.device.role == DeviceRole.l2Switch && !cfg.isSvi) {
        return '% Invalid input: L2 switchports cannot hold IP addresses';
      }
      if (d.device.role == DeviceRole.l3Switch &&
          !cfg.isSvi &&
          !cfg.isLoopback &&
          !cfg.isRoutedPort) {
        return '% Invalid input: configure "no switchport" first';
      }
      final conflict = RoutingTable.validateNoOverlap(
        d.device,
        name,
        ip,
        mask,
      );
      if (conflict != null) {
        return '% $net overlaps with $conflict';
      }
      cfg
        ..ip = ip
        ..mask = mask
        ..ipFromDhcp = false;
    }
    d.topology.recomputeLinkStates();
    return '';
  }

  static String _mutatePortSecurity(
    CiscoIosDialect d,
    void Function(InterfaceConfig cfg, OperationalPortState st) mutate,
  ) {
    if (d.device.role != DeviceRole.l2Switch &&
        d.device.role != DeviceRole.l3Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null || cfg.isSvi || cfg.isLoopback || cfg.isRoutedPort) {
        return '% Command rejected: $name is not a switched port.';
      }
      mutate(cfg, d.device.runtime.portState(name));
    }
    return '';
  }

  static String _setShutdown(CiscoIosDialect d, {required bool shutdown}) {
    final msgs = <String>[];
    for (final name in d.targetInterfaces) {
      final cfg = d.device.config.interfaces[name];
      if (cfg == null) continue;
      final st = d.device.runtime.portState(name);
      if (shutdown) {
        st.errDisabled = false;
        st.securityViolations = 0;
        st.secureLearnedMacs.clear();
        st.lastViolationMac = null;
      }
      final wasUp = cfg.adminUp;
      cfg.adminUp = !shutdown;
      if (wasUp != cfg.adminUp) {
        msgs.add(
          shutdown
              ? '%LINK-5-CHANGED: Interface $name, changed state to administratively down'
              : '%LINK-5-CHANGED: Interface $name, changed state to up',
        );
      }
    }
    d.topology.recomputeLinkStates();
    for (final name in d.targetInterfaces) {
      final st = d.device.runtime.portState(name);
      if (!shutdown && st.lineProtocolUp) {
        msgs.add(
          '%LINEPROTO-5-UPDOWN: Line protocol on Interface $name, changed state to up',
        );
        final cfg = d.device.config.interfaces[name];
        if (cfg != null && cfg.ipFromDhcp && cfg.ip == null) {
          d.engine.startDhcpRenew(d.device.id, name);
        }
      } else if (shutdown) {
        msgs.add(
          '%LINEPROTO-5-UPDOWN: Line protocol on Interface $name, changed state to down',
        );
      }
    }
    return msgs.join('\n');
  }

  static StaticRoute? _parseStaticRoute(
    DeviceNode device,
    String netStr,
    String maskStr,
    String targetStr,
  ) {
    final net = Ipv4Address.parse(netStr);
    final mask = SubnetMask.parse(maskStr);
    if (mask.networkOf(net) != net) return null;
    final parts = CommandTree.tokenize(targetStr);
    if (parts.isEmpty || parts.length > 3) return null;

    Ipv4Address? nextHop;
    String? exitIf;
    var ad = 1;

    var idx = 0;
    final maybeIp = Ipv4Address.tryParse(parts[idx]);
    if (maybeIp != null) {
      nextHop = maybeIp;
      idx++;
    } else {
      exitIf = CiscoInterfaceParser.resolve(device, parts[idx]);
      if (exitIf == null) return null;
      idx++;
      if (idx < parts.length) {
        final secondIp = Ipv4Address.tryParse(parts[idx]);
        if (secondIp != null) {
          nextHop = secondIp;
          idx++;
        }
      }
    }

    if (idx < parts.length) {
      final parsedAd = int.tryParse(parts[idx]);
      if (parsedAd == null || parsedAd < 1 || parsedAd > 255) return null;
      ad = parsedAd;
      idx++;
    }
    if (idx != parts.length) return null;

    return StaticRoute(
      network: net,
      mask: mask,
      nextHop: nextHop,
      exitInterface: exitIf,
      ad: ad,
    );
  }

  static String _addStaticRoute(
    CiscoIosDialect d,
    String netStr,
    String maskStr,
    String targetStr,
  ) {
    final route = _parseStaticRoute(d.device, netStr, maskStr, targetStr);
    if (route == null) {
      return '% Inconsistent address and mask';
    }
    d.device.config.staticRoutes.removeWhere(
      (r) =>
          r.network == route.network &&
          r.mask == route.mask &&
          r.nextHop == route.nextHop &&
          r.exitInterface == route.exitInterface,
    );
    d.device.config.staticRoutes.add(route);
    return '';
  }

  static String _removeStaticRoute(
    CiscoIosDialect d,
    String netStr,
    String maskStr,
    String targetStr,
  ) {
    final route = _parseStaticRoute(d.device, netStr, maskStr, targetStr);
    if (route == null) {
      return '% Inconsistent address and mask';
    }
    d.device.config.staticRoutes.removeWhere(
      (r) =>
          r.network == route.network &&
          r.mask == route.mask &&
          r.nextHop == route.nextHop &&
          r.exitInterface == route.exitInterface,
    );
    return '';
  }
}
