import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';

import 'cisco_interface_parser.dart';
import 'config_commands.dart';
import 'exec_commands.dart';

/// Cisco IOS CLI modes.
enum IosMode {
  userExec,
  privExec,
  globalConfig,
  interfaceConfig,
  interfaceRangeConfig,
  lineConfig,
  vlanConfig,
  dhcpPoolConfig,
  routerRipConfig,
  routerOspfConfig,
  stdNacl,
  extNacl,
}

enum _AuthPrompt { none, enablePassword, consolePassword, vtyUsername, vtyPassword }

enum _OutputPipeKind { include, exclude, section, begin }

final class _ParsedOutputPipe {
  const _ParsedOutputPipe({
    this.kind,
    this.pattern = '',
    this.error,
    this.isIncomplete = false,
  });

  final _OutputPipeKind? kind;
  final String pattern;
  final String? error;
  final bool isIncomplete;
}

/// Interactive Cisco IOS CLI dialect implementing User/Privileged EXEC,
/// Global/Interface/Line/VLAN/DHCP config modes, password auth, `do`, `Tab`, `?`, and `^`.
class CiscoIosDialect implements CliDialect {
  CiscoIosDialect({
    required this.device,
    required this.topology,
    required this.engine,
    this.isTelnetSession = false,
    this.isSshSession = false,
    String? requireVtyPassword,
    bool requireVtyUsername = false,
    bool rejectVtyAuth = false,
  })  : _vtyExpectedPassword = requireVtyPassword,
        _rejectVtyAuth = rejectVtyAuth {
    _userExecTree = CiscoExecCommands.buildUserExec(this);
    _privExecTree = CiscoExecCommands.buildPrivExec(this);
    _globalConfigTree = CiscoConfigCommands.buildGlobalConfig(this);
    _interfaceConfigTree = CiscoConfigCommands.buildInterfaceConfig(this);
    _lineConfigTree = CiscoConfigCommands.buildLineConfig(this);
    _vlanConfigTree = CiscoConfigCommands.buildVlanConfig(this);
    _dhcpPoolConfigTree = CiscoConfigCommands.buildDhcpPoolConfig(this);
    _routerRipConfigTree = CiscoConfigCommands.buildRouterRipConfig(this);
    _routerOspfConfigTree = CiscoConfigCommands.buildRouterOspfConfig(this);
    _stdNaclTree = CiscoConfigCommands.buildStdNaclConfig(this);
    _extNaclTree = CiscoConfigCommands.buildExtNaclConfig(this);
    if (isTelnetSession) {
      if (requireVtyUsername) {
        _authPrompt = _AuthPrompt.vtyUsername;
      } else if (_vtyExpectedPassword != null || _rejectVtyAuth) {
        _authPrompt = _AuthPrompt.vtyPassword;
      }
    } else {
      _initConsoleGate();
    }
  }

  final DeviceNode device;
  final Topology topology;
  final SimulationEngine engine;
  final bool isTelnetSession;
  final bool isSshSession;
  String? _vtyExpectedPassword;
  bool _rejectVtyAuth;

  bool sessionClosed = false;
  IosMode mode = IosMode.userExec;
  String? activeInterface;
  List<String> activeInterfaceRange = const [];
  String activeLine = 'con 0';
  int? activeVlanId;
  String? activeDhcpPool;
  String? activeAclName;

  _AuthPrompt _authPrompt = _AuthPrompt.none;
  int _authAttempts = 0;
  CiscoIosDialect? _telnetDialect;

  void attachTelnet(CiscoIosDialect remote) {
    _telnetDialect = remote;
  }

  late final CommandTree _userExecTree;
  late final CommandTree _privExecTree;
  late final CommandTree _globalConfigTree;
  late final CommandTree _interfaceConfigTree;
  late final CommandTree _lineConfigTree;
  late final CommandTree _vlanConfigTree;
  late final CommandTree _dhcpPoolConfigTree;
  late final CommandTree _routerRipConfigTree;
  late final CommandTree _routerOspfConfigTree;
  late final CommandTree _stdNaclTree;
  late final CommandTree _extNaclTree;

  DhcpPoolConfig? get currentDhcpPool {
    final name = activeDhcpPool;
    if (name == null) return null;
    for (final p in device.config.dhcpPools) {
      if (p.name == name) return p;
    }
    return null;
  }

  List<String> get targetInterfaces {
    if (mode == IosMode.interfaceRangeConfig) return activeInterfaceRange;
    if (activeInterface != null) return [activeInterface!];
    return const [];
  }

  LineConfig get currentLineConfig =>
      device.config.lines.putIfAbsent(activeLine, () => LineConfig());

  @override
  bool get isAwaitingPassword =>
      _telnetDialect?.isAwaitingPassword ??
      (_authPrompt != _AuthPrompt.none && _authPrompt != _AuthPrompt.vtyUsername);

  /// True when the local console session is awaiting `line con 0` authentication.
  bool get isAwaitingConsolePassword =>
      _telnetDialect == null && _authPrompt == _AuthPrompt.consolePassword;

  /// True when the local console session is awaiting `enable` password authentication.
  bool get isAwaitingEnablePassword =>
      _telnetDialect == null && _authPrompt == _AuthPrompt.enablePassword;

  @override
  String get bootBanner {
    final buf = StringBuffer();
    buf.writeln('Android Packet Tracer Beta — Simulated IOS Engine');
    buf.writeln('Device: ${device.displayName} (${device.modelId})');
    if (device.config.bannerMotd != null &&
        device.config.bannerMotd!.isNotEmpty) {
      buf.writeln();
      buf.writeln(device.config.bannerMotd);
    }
    return buf.toString().trimRight();
  }

  @override
  String get prompt {
    if (_telnetDialect != null) return _telnetDialect!.prompt;
    if (_authPrompt == _AuthPrompt.vtyUsername) return 'Username: ';
    if (isAwaitingPassword) return 'Password: ';
    final h = device.config.hostname;
    switch (mode) {
      case IosMode.userExec:
        return '$h>';
      case IosMode.privExec:
        return '$h#';
      case IosMode.globalConfig:
        return '$h(config)#';
      case IosMode.interfaceConfig:
        final isSub = activeInterface?.contains('.') ?? false;
        return isSub ? '$h(config-subif)#' : '$h(config-if)#';
      case IosMode.interfaceRangeConfig:
        return '$h(config-if-range)#';
      case IosMode.lineConfig:
        return '$h(config-line)#';
      case IosMode.vlanConfig:
        return '$h(config-vlan)#';
      case IosMode.dhcpPoolConfig:
        return '$h(dhcp-config)#';
      case IosMode.routerRipConfig:
      case IosMode.routerOspfConfig:
        return '$h(config-router)#';
      case IosMode.stdNacl:
        return '$h(config-std-nacl)#';
      case IosMode.extNacl:
        return '$h(config-ext-nacl)#';
    }
  }

  CommandTree get _currentTree {
    switch (mode) {
      case IosMode.userExec:
        return _userExecTree;
      case IosMode.privExec:
        return _privExecTree;
      case IosMode.globalConfig:
        return _globalConfigTree;
      case IosMode.interfaceConfig:
      case IosMode.interfaceRangeConfig:
        return _interfaceConfigTree;
      case IosMode.lineConfig:
        return _lineConfigTree;
      case IosMode.vlanConfig:
        return _vlanConfigTree;
      case IosMode.dhcpPoolConfig:
        return _dhcpPoolConfigTree;
      case IosMode.routerRipConfig:
        return _routerRipConfigTree;
      case IosMode.routerOspfConfig:
        return _routerOspfConfigTree;
      case IosMode.stdNacl:
        return _stdNaclTree;
      case IosMode.extNacl:
        return _extNaclTree;
    }
  }

  void _initConsoleGate() {
    final con = device.config.lines['con 0'];
    if (con != null && con.login && con.password != null) {
      _authPrompt = _AuthPrompt.consolePassword;
      _authAttempts = 0;
    } else {
      _authPrompt = _AuthPrompt.none;
    }
  }

  String handleEnable() {
    final expected =
        device.config.enableSecret ?? device.config.enablePassword;
    if (expected != null) {
      _authPrompt = _AuthPrompt.enablePassword;
      _authAttempts = 0;
      return '';
    }
    mode = IosMode.privExec;
    return '';
  }

  String handleLogout() {
    mode = IosMode.userExec;
    if (isTelnetSession) {
      sessionClosed = true;
      return '[Connection closed by foreign host]';
    }
    final con = device.config.lines['con 0'];
    if (con != null && con.login && con.password != null) {
      _authPrompt = _AuthPrompt.consolePassword;
      _authAttempts = 0;
      return 'User Access Verification';
    }
    return '';
  }

  String enterDhcpPool(String poolName) {
    var exists = false;
    for (final p in device.config.dhcpPools) {
      if (p.name == poolName) {
        exists = true;
        break;
      }
    }
    if (!exists) {
      device.config.dhcpPools.add(DhcpPoolConfig(name: poolName));
    }
    activeDhcpPool = poolName;
    mode = IosMode.dhcpPoolConfig;
    return '';
  }

  String enterRouterRip() {
    if (device.role != DeviceRole.router && device.role != DeviceRole.l3Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    device.config.rip ??= RipConfig();
    mode = IosMode.routerRipConfig;
    return '';
  }

  String enterRouterOspf(int processId) {
    if (device.role != DeviceRole.router && device.role != DeviceRole.l3Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    if (device.config.ospf == null) {
      device.config.ospf = OspfConfig(processId: processId);
    } else {
      device.config.ospf!.processId = processId;
    }
    mode = IosMode.routerOspfConfig;
    return '';
  }

  String enterNamedAcl(String name, AclType type) {
    final numId = int.tryParse(name);
    if (numId != null) {
      final validStd = type == AclType.standard &&
          ((numId >= 1 && numId <= 99) || (numId >= 1300 && numId <= 1999));
      final validExt = type == AclType.extended &&
          ((numId >= 100 && numId <= 199) || (numId >= 2000 && numId <= 2699));
      if (!validStd && !validExt) {
        return "% Invalid input detected at '^' marker.";
      }
    }
    final existing = device.config.accessLists[name];
    if (existing != null && existing.type != type) {
      return '% Access list $name already exists with a different type.';
    }
    device.config.accessLists.putIfAbsent(
      name,
      () => AccessListConfig(name: name, type: type),
    );
    activeAclName = name;
    mode = type == AclType.standard ? IosMode.stdNacl : IosMode.extNacl;
    return '';
  }

  String handleReload() {
    device.reload();
    engine.restartStack(device.id);
    reset();
    return 'Proceed with reload? [confirm]\nReloading system...';
  }

  String enterInterface(String spec) {
    final resolved = CiscoInterfaceParser.resolve(
      device,
      spec,
      allowCreateLogical: true,
    );
    if (resolved == null) {
      return "% Invalid input detected at '^' marker.";
    }
    device.config.interfaces.putIfAbsent(
      resolved,
      () => InterfaceConfig(
        name: resolved,
        adminUp: !resolved.startsWith('Vlan'),
      ),
    );
    activeInterface = resolved;
    activeInterfaceRange = const [];
    mode = IosMode.interfaceConfig;
    topology.recomputeLinkStates();
    return '';
  }

  String enterVlan(int vlanId) {
    if (device.role != DeviceRole.l2Switch &&
        device.role != DeviceRole.l3Switch) {
      return "% Invalid input detected at '^' marker.";
    }
    device.config.vlans.putIfAbsent(
      vlanId,
      () => 'VLAN${vlanId.toString().padLeft(4, '0')}',
    );
    activeVlanId = vlanId;
    mode = IosMode.vlanConfig;
    topology.recomputeLinkStates();
    return '';
  }

  String enterInterfaceRange(String rangeSpec) {
    final resolved = CiscoInterfaceParser.resolveRange(device, rangeSpec);
    if (resolved.isEmpty) {
      return "% Invalid input detected at '^' marker.";
    }
    activeInterface = null;
    activeInterfaceRange = resolved;
    mode = IosMode.interfaceRangeConfig;
    return '';
  }

  String executeDo(String rawExec, TerminalSession session) {
    return _executeExecLine(_privExecTree, rawExec, session, promptLength: 0);
  }

  @override
  String execute(String line, TerminalSession session) {
    if (_telnetDialect != null) {
      final out = _telnetDialect!.execute(line, session);
      if (_telnetDialect!.sessionClosed) {
        _telnetDialect = null;
      }
      return out;
    }

    if (_authPrompt == _AuthPrompt.enablePassword) {
      final expected =
          device.config.enableSecret ?? device.config.enablePassword;
      if (line.trim() == expected) {
        _authPrompt = _AuthPrompt.none;
        _authAttempts = 0;
        mode = IosMode.privExec;
        return '';
      }
      _authAttempts++;
      if (_authAttempts >= 3) {
        _authPrompt = _AuthPrompt.none;
        _authAttempts = 0;
        mode = IosMode.userExec;
        return '% Bad secrets';
      }
      return '';
    }

    if (_authPrompt == _AuthPrompt.vtyUsername) {
      final user = line.trim();
      final expected = device.config.localUsers[user];
      _vtyExpectedPassword = expected;
      _rejectVtyAuth = expected == null;
      _authPrompt = _AuthPrompt.vtyPassword;
      return '';
    }

    if (_authPrompt == _AuthPrompt.vtyPassword) {
      if (!_rejectVtyAuth && line.trim() == _vtyExpectedPassword) {
        _authPrompt = _AuthPrompt.none;
        _authAttempts = 0;
        mode = IosMode.userExec;
        return '';
      }
      _authAttempts++;
      if (_authAttempts >= 3) {
        sessionClosed = true;
        return '% Bad passwords\n[Connection closed by foreign host]';
      }
      return '';
    }

    if (_authPrompt == _AuthPrompt.consolePassword) {
      final expected = device.config.lines['con 0']?.password;
      if (line.trim() == expected) {
        _authPrompt = _AuthPrompt.none;
        _authAttempts = 0;
        mode = IosMode.userExec;
        return '';
      }
      _authAttempts++;
      if (_authAttempts >= 3) {
        _authAttempts = 0;
        return '% Bad passwords';
      }
      return '';
    }

    final trimmed = line.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('!')) return ''; // Ignore IOS comment lines on paste.

    final tokens = CommandTree.tokenize(trimmed);
    return _dispatchWithFallback(trimmed, tokens, session);
  }

  bool get _isInConfigSubmode =>
      mode != IosMode.userExec &&
      mode != IosMode.privExec &&
      mode != IosMode.globalConfig;

  String _dispatchWithFallback(
    String rawInput,
    List<String> tokens,
    TerminalSession session,
  ) {
    final promptLen = prompt.length;
    if (mode == IosMode.userExec || mode == IosMode.privExec) {
      return _executeExecLine(
        _currentTree,
        rawInput,
        session,
        promptLength: promptLen,
      );
    }
    final match = _currentTree.match(tokens);
    if (match.status == MatchStatus.exact && match.handler != null) {
      return _invokeMatch(match, rawInput, tokens, session);
    }
    // Like real Cisco IOS, a valid Global Config command entered from a
    // submode (e.g. pasting `show running-config` output) exits to globalConfig.
    if (_isInConfigSubmode && match.status == MatchStatus.invalid) {
      final globalMatch = _globalConfigTree.match(tokens);
      if (globalMatch.status == MatchStatus.exact &&
          globalMatch.handler != null) {
        mode = IosMode.globalConfig;
        activeInterface = null;
        activeInterfaceRange = const [];
        activeVlanId = null;
        activeDhcpPool = null;
        activeAclName = null;
        return _invokeMatch(globalMatch, rawInput, tokens, session);
      }
    }
    return match.errorMessage(rawInput, promptLength: promptLen);
  }

  String _executeExecLine(
    CommandTree tree,
    String rawInput,
    TerminalSession session, {
    required int promptLength,
  }) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return '% Incomplete command.';
    final pipeIdx = trimmed.indexOf('|');
    if (pipeIdx < 0) {
      final tokens = CommandTree.tokenize(trimmed);
      return _dispatch(tree, trimmed, tokens, session, promptLength: promptLength);
    }

    final lhs = trimmed.substring(0, pipeIdx).trim();
    final pipeSpec = trimmed.substring(pipeIdx + 1).trim();
    final lhsTokens = CommandTree.tokenize(lhs);
    if (lhsTokens.isEmpty || !'show'.startsWith(lhsTokens.first.toLowerCase())) {
      final tokens = CommandTree.tokenize(trimmed);
      return _dispatch(tree, trimmed, tokens, session, promptLength: promptLength);
    }

    final match = tree.match(lhsTokens);
    if (match.status != MatchStatus.exact || match.handler == null) {
      return match.errorMessage(lhs, promptLength: promptLength);
    }

    final parsed = _parseOutputPipe(pipeSpec);
    if (parsed.error != null) {
      if (parsed.isIncomplete) return '% Incomplete command.';
      final pipeStart = trimmed.indexOf(pipeSpec, pipeIdx + 1);
      final spaces = promptLength + (pipeStart >= 0 ? pipeStart : pipeIdx + 1);
      return "${' ' * spaces}^\n% Invalid input detected at '^' marker.";
    }

    final output = _invokeMatch(match, lhs, lhsTokens, session);
    return _applyOutputPipe(output, pipeSpec);
  }

  static _ParsedOutputPipe _parseOutputPipe(String pipeSpec) {
    final trimmed = pipeSpec.trimLeft();
    if (trimmed.isEmpty) {
      return const _ParsedOutputPipe(error: 'incomplete', isIncomplete: true);
    }
    final m = RegExp(r'^(\S+)(?:\s+(.*))?$').firstMatch(trimmed);
    if (m == null) {
      return const _ParsedOutputPipe(error: 'invalid');
    }
    final verb = m.group(1)!.toLowerCase();
    final pattern = (m.group(2) ?? '').trim();

    final _OutputPipeKind kind;
    if ('include'.startsWith(verb)) {
      kind = _OutputPipeKind.include;
    } else if ('exclude'.startsWith(verb)) {
      kind = _OutputPipeKind.exclude;
    } else if ('section'.startsWith(verb)) {
      kind = _OutputPipeKind.section;
    } else if ('begin'.startsWith(verb)) {
      kind = _OutputPipeKind.begin;
    } else {
      return const _ParsedOutputPipe(error: 'invalid');
    }

    if (pattern.isEmpty) {
      return const _ParsedOutputPipe(error: 'incomplete', isIncomplete: true);
    }
    return _ParsedOutputPipe(kind: kind, pattern: pattern);
  }

  static bool Function(String) _compilePipeMatcher(String pattern) {
    try {
      final re = RegExp(pattern, caseSensitive: false);
      return re.hasMatch;
    } on FormatException {
      final lower = pattern.toLowerCase();
      return (line) => line.toLowerCase().contains(lower);
    }
  }

  String _applyOutputPipe(String output, String pipeSpec) {
    if (output.isEmpty) return '';
    final parsed = _parseOutputPipe(pipeSpec);
    final kind = parsed.kind;
    if (kind == null) return output;

    final matches = _compilePipeMatcher(parsed.pattern);
    final lines = output.split('\n');
    switch (kind) {
      case _OutputPipeKind.include:
        return lines.where(matches).join('\n');
      case _OutputPipeKind.exclude:
        return lines.where((l) => !matches(l)).join('\n');
      case _OutputPipeKind.begin:
        final start = lines.indexWhere(matches);
        return start < 0 ? '' : lines.sublist(start).join('\n');
      case _OutputPipeKind.section:
        final out = <String>[];
        var i = 0;
        while (i < lines.length) {
          final line = lines[i];
          if (line.startsWith(' ') || line.startsWith('\t')) {
            if (matches(line)) out.add(line);
            i++;
            continue;
          }
          var end = i + 1;
          while (end < lines.length &&
              (lines[end].startsWith(' ') || lines[end].startsWith('\t'))) {
            end++;
          }
          final block = lines.sublist(i, end);
          if (block.any(matches)) {
            out.addAll(block);
          }
          i = end;
        }
        return out.join('\n');
    }
  }

  String _invokeMatch(
    CommandMatchResult match,
    String rawInput,
    List<String> tokens,
    TerminalSession session,
  ) {
    final ctx = CommandContext(
      rawInput: rawInput,
      tokens: tokens,
      userData: session,
    );
    final res = match.handler!(ctx, match.args);
    return res is String ? res : '';
  }

  String _dispatch(
    CommandTree tree,
    String rawInput,
    List<String> tokens,
    TerminalSession session, {
    required int promptLength,
  }) {
    final match = tree.match(tokens);
    if (match.status != MatchStatus.exact || match.handler == null) {
      return match.errorMessage(rawInput, promptLength: promptLength);
    }
    return _invokeMatch(match, rawInput, tokens, session);
  }

  @override
  TabCompleteResult tabComplete(String input) =>
      _telnetDialect?.tabComplete(input) ?? _currentTree.complete(input);

  @override
  List<CliHelpItem> contextHelp(String input) =>
      _telnetDialect?.contextHelp(input) ?? _currentTree.helpFor(input);

  @override
  void ctrlZ(TerminalSession session) {
    if (_telnetDialect != null) {
      _telnetDialect!.ctrlZ(session);
      return;
    }
    if (_authPrompt != _AuthPrompt.none) {
      _authPrompt = _AuthPrompt.none;
      _authAttempts = 0;
      return;
    }
    if (mode != IosMode.userExec && mode != IosMode.privExec) {
      mode = IosMode.privExec;
      session.appendOutput('%SYS-5-CONFIG_I: Configured from console by console');
    }
  }

  @override
  void ctrlC(TerminalSession session) {
    if (_telnetDialect != null) {
      _telnetDialect!.ctrlC(session);
      return;
    }
    if (_authPrompt != _AuthPrompt.none) {
      _authPrompt = _AuthPrompt.none;
      _authAttempts = 0;
      return;
    }
    if (mode != IosMode.userExec && mode != IosMode.privExec) {
      mode = IosMode.privExec;
    }
  }

  @override
  void reset() {
    _telnetDialect = null;
    mode = IosMode.userExec;
    activeInterface = null;
    activeInterfaceRange = const [];
    activeLine = 'con 0';
    activeVlanId = null;
    activeDhcpPool = null;
    activeAclName = null;
    _initConsoleGate();
  }
}
