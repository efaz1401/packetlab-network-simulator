import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../state/workspace_controller.dart';
import '../terminal/ios_terminal_sheet.dart';
import 'server_services_sheet.dart';

const String _kOverloadErrorMsg =
    'Simulation paused due to high traffic (possible broadcast storm).';

enum _PcDesktopApp {
  home,
  ipConfig,
  commandPrompt,
  webBrowser,
  consoleTerminal,
  serverServices,
}

/// Packet Tracer-style PC/Server Desktop utility sheet with IP Configuration,
/// Command Prompt, and RS232 Console Terminal.
class PcDesktopSheet extends StatefulWidget {
  const PcDesktopSheet({
    super.key,
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  @override
  State<PcDesktopSheet> createState() => _PcDesktopSheetState();
}

class _PcDesktopSheetState extends State<PcDesktopSheet> {
  _PcDesktopApp _activeApp = _PcDesktopApp.home;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: Column(
          children: [
            AppBar(
              primary: false,
              automaticallyImplyLeading: false,
              leading: _activeApp == _PcDesktopApp.home
                  ? null
                  : IconButton(
                      tooltip: 'Back to Desktop',
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () =>
                          setState(() => _activeApp = _PcDesktopApp.home),
                    ),
              title: Text(
                '${WorkspaceController.friendlyNameOf(widget.device)} — ${_appTitle(_activeApp)}',
              ),
              actions: [
                IconButton(
                  tooltip: 'Close Desktop',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
            Expanded(
              child: switch (_activeApp) {
                _PcDesktopApp.home => _buildHomeGrid(),
                _PcDesktopApp.ipConfig => _IpConfigView(
                  controller: widget.controller,
                  device: widget.device,
                ),
                _PcDesktopApp.commandPrompt => _HostPromptView(
                  controller: widget.controller,
                  device: widget.device,
                ),
                _PcDesktopApp.webBrowser => _WebBrowserView(
                  controller: widget.controller,
                  device: widget.device,
                ),
                _PcDesktopApp.consoleTerminal => _ConsoleTerminalView(
                  controller: widget.controller,
                  device: widget.device,
                ),
                _PcDesktopApp.serverServices => ServerServicesSheet(
                  controller: widget.controller,
                  device: widget.device,
                ),
              },
            ),
          ],
        ),
      ),
    );
  }

  String _appTitle(_PcDesktopApp app) => switch (app) {
    _PcDesktopApp.home => 'Desktop',
    _PcDesktopApp.ipConfig => 'IP Configuration',
    _PcDesktopApp.commandPrompt => 'Command Prompt',
    _PcDesktopApp.webBrowser => 'Web Browser',
    _PcDesktopApp.consoleTerminal => 'Terminal',
    _PcDesktopApp.serverServices => 'Services',
  };

  Widget _buildHomeGrid() {
    return GridView.count(
      padding: const EdgeInsets.all(16),
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.35,
      children: [
        _DesktopTile(
          icon: Icons.lan_outlined,
          label: 'IP Configuration',
          onTap: () => setState(() => _activeApp = _PcDesktopApp.ipConfig),
        ),
        _DesktopTile(
          icon: Icons.terminal,
          label: 'Command Prompt',
          onTap: () => setState(() => _activeApp = _PcDesktopApp.commandPrompt),
        ),
        _DesktopTile(
          icon: Icons.public,
          label: 'Web Browser',
          onTap: () => setState(() => _activeApp = _PcDesktopApp.webBrowser),
        ),
        _DesktopTile(
          icon: Icons.settings_input_hdmi,
          label: 'Terminal',
          onTap: () =>
              setState(() => _activeApp = _PcDesktopApp.consoleTerminal),
        ),
        if (widget.device.role == DeviceRole.server)
          _DesktopTile(
            icon: Icons.dns_outlined,
            label: 'Services',
            onTap: () =>
                setState(() => _activeApp = _PcDesktopApp.serverServices),
          ),
      ],
    );
  }
}

class _DesktopTile extends StatelessWidget {
  const _DesktopTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IpConfigView extends StatefulWidget {
  const _IpConfigView({
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  @override
  State<_IpConfigView> createState() => _IpConfigViewState();
}

class _IpConfigViewState extends State<_IpConfigView> {
  late final TextEditingController _ipCtrl;
  late final TextEditingController _maskCtrl;
  late final TextEditingController _gwCtrl;
  late final TextEditingController _dnsCtrl;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    final nic = widget.device.config.interfaces['FastEthernet0'];
    final host = widget.device.config.host ?? HostIpConfig();
    _ipCtrl = TextEditingController(text: nic?.ip?.toString() ?? '');
    _maskCtrl = TextEditingController(text: nic?.mask?.toString() ?? '');
    _gwCtrl = TextEditingController(text: host.gateway?.toString() ?? '');
    _dnsCtrl = TextEditingController(text: host.dns?.toString() ?? '');
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    _maskCtrl.dispose();
    _gwCtrl.dispose();
    _dnsCtrl.dispose();
    super.dispose();
  }

  void _autoFillClassfulMask(String ipStr) {
    if (_maskCtrl.text.trim().isNotEmpty) return;
    final parsed = Ipv4Address.tryParse(ipStr.trim());
    if (parsed == null) return;
    final firstOctet = (parsed.raw >> 24) & 0xFF;
    if (firstOctet >= 1 && firstOctet <= 126) {
      _maskCtrl.text = '255.0.0.0';
    } else if (firstOctet >= 128 && firstOctet <= 191) {
      _maskCtrl.text = '255.255.0.0';
    } else if (firstOctet >= 192 && firstOctet <= 223) {
      _maskCtrl.text = '255.255.255.0';
    }
  }

  void _save() {
    final ipText = _ipCtrl.text.trim();
    final maskText = _maskCtrl.text.trim();
    final gwText = _gwCtrl.text.trim();
    final dnsText = _dnsCtrl.text.trim();

    Ipv4Address? ip;
    SubnetMask? mask;
    if (ipText.isNotEmpty) {
      ip = Ipv4Address.tryParse(ipText);
      if (ip == null) {
        setState(() => _statusMsg = 'Invalid IPv4 address.');
        return;
      }
      mask = SubnetMask.tryParse(maskText);
      if (mask == null) {
        setState(() => _statusMsg = 'Invalid Subnet Mask.');
        return;
      }
    }

    Ipv4Address? gw;
    if (gwText.isNotEmpty) {
      gw = Ipv4Address.tryParse(gwText);
      if (gw == null) {
        setState(() => _statusMsg = 'Invalid Default Gateway.');
        return;
      }
    }

    Ipv4Address? dns;
    if (dnsText.isNotEmpty) {
      dns = Ipv4Address.tryParse(dnsText);
      if (dns == null) {
        setState(() => _statusMsg = 'Invalid DNS Server.');
        return;
      }
    }

    final nic = widget.device.config.interfaces['FastEthernet0']!;
    nic
      ..ip = ip
      ..mask = mask
      ..adminUp = true;
    widget.device.config.host ??= HostIpConfig();
    widget.device.config.host!
      ..dhcp = false
      ..gateway = gw
      ..dns = dns;
    widget.device.runtime.ipConflictWarning = null;
    widget.controller.topology.recomputeLinkStates();
    widget.controller.markDirty();
    setState(() => _statusMsg = 'IP configuration saved.');
  }

  void _requestDhcp() {
    widget.device.runtime.ipConflictWarning = null;
    try {
      final job = widget.controller.engine.startDhcpRenew(
        widget.device.id,
        'FastEthernet0',
      );
      if (widget.controller.engine.mode == SimMode.realtime) {
        widget.controller.engine.runUntil(() => job.isDone, maxMs: 6000);
      }
      final nic = widget.device.config.interfaces['FastEthernet0'];
      final host = widget.device.config.host ?? HostIpConfig();
      _ipCtrl.text = nic?.ip?.toString() ?? '';
      _maskCtrl.text = nic?.mask?.toString() ?? '';
      _gwCtrl.text = host.gateway?.toString() ?? '';
      _dnsCtrl.text = host.dns?.toString() ?? '';
      widget.controller.markDirty();
      setState(() {
        _statusMsg = job.succeeded
            ? 'DHCP request successful.'
            : (job.assignedApipa
                  ? 'DHCP failed. APIPA is being used.'
                  : 'DHCP request in progress (step simulation).');
      });
    } on SimulationOverloadException {
      setState(() {
        _statusMsg = _kOverloadErrorMsg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDhcp = widget.device.config.host?.dhcp ?? false;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      children: [
        ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final conflict = widget.device.runtime.ipConflictWarning;
            if (conflict == null || conflict.isEmpty) {
              return const SizedBox.shrink();
            }
            final scheme = Theme.of(context).colorScheme;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                key: const ValueKey('ip_conflict_warning'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        conflict,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Static')),
            ButtonSegment(value: true, label: Text('DHCP')),
          ],
          selected: {isDhcp},
          onSelectionChanged: (s) {
            if (s.first) {
              _requestDhcp();
            } else {
              widget.device.config.host ??= HostIpConfig();
              widget.device.config.host!.dhcp = false;
              setState(() => _statusMsg = 'Switched to Static IP mode.');
            }
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ipCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'IPv4 Address',
            hintText: '192.168.1.10',
            border: OutlineInputBorder(),
          ),
          onEditingComplete: () => _autoFillClassfulMask(_ipCtrl.text),
          onChanged: _autoFillClassfulMask,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _maskCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Subnet Mask',
            hintText: '255.255.255.0',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _gwCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Default Gateway',
            hintText: '192.168.1.1',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _dnsCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'DNS Server',
            hintText: '192.168.1.5',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.save),
          label: const Text('Apply Configuration'),
        ),
        if (_statusMsg != null) ...[
          const SizedBox(height: 10),
          Text(
            _statusMsg!,
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ],
      ],
    );
  }
}

class _HostPromptView extends StatefulWidget {
  const _HostPromptView({
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  @override
  State<_HostPromptView> createState() => _HostPromptViewState();
}

class _HostPromptViewState extends State<_HostPromptView> {
  late final HostCliSession _session;
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    _session = widget.controller.hostCliFor(widget.device.id);
    _sub = _session.onChanged.listen((_) {
      if (!mounted) return;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _submit(String line) {
    if (_session.isJobRunning) return;
    _session.executeLine(line);
    widget.controller.markDirty();
    _input.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final insetBottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insetBottom),
      child: Container(
        color: const Color(0xFF0D1117),
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(10),
                itemCount: _session.outputLines.length,
                itemBuilder: (_, i) => SelectableText(
                  _session.outputLines[i],
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    color: Color(0xFFE6EDF3),
                  ),
                ),
              ),
            ),
            Container(
              color: const Color(0xFF161B22),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: [
                  Text(
                    _session.prompt,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      color: Color(0xFF7EE787),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('host_cmd_field'),
                      controller: _input,
                      enabled: !_session.isJobRunning,
                      autocorrect: false,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        color: Colors.white,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'ping 192.168.1.1',
                        hintStyle: TextStyle(color: Colors.white38),
                      ),
                      onSubmitted: _submit,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _session.ctrlC(),
                    child: const Text('Ctrl+C'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebBrowserView extends StatefulWidget {
  const _WebBrowserView({
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  @override
  State<_WebBrowserView> createState() => _WebBrowserViewState();
}

class _WebBrowserViewState extends State<_WebBrowserView> {
  final _urlCtrl = TextEditingController(text: 'http://');
  HttpResponseResult? _response;
  bool _loading = false;
  HttpGetJob? _activeJob;
  StreamSubscription<String>? _jobSub;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _jobSub?.cancel();
    _urlCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final job = _activeJob;
    if (!mounted || job == null) return;
    if (job.isDone && (_loading || !identical(_response, job.response))) {
      setState(() {
        _loading = false;
        _response = job.response;
      });
    }
  }

  void _go() {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) return;
    _jobSub?.cancel();
    _jobSub = null;
    setState(() {
      _loading = true;
      _response = null;
    });
    try {
      final job = widget.controller.engine.startHttpGet(widget.device.id, url);
      _activeJob = job;
      if (!job.isDone) {
        _jobSub = job.lineStream.listen(
          (_) {},
          onDone: () {
            if (!mounted || !identical(_activeJob, job)) return;
            setState(() {
              _loading = false;
              _response = job.response;
            });
          },
        );
      }
      if (widget.controller.engine.mode == SimMode.realtime && !job.isDone) {
        widget.controller.engine.runUntil(() => job.isDone, maxMs: 10000);
      }
      if (job.isDone) {
        _jobSub?.cancel();
        _jobSub = null;
      }
      setState(() {
        _loading = !job.isDone;
        _response = job.response;
      });
    } on SimulationOverloadException {
      _jobSub?.cancel();
      _jobSub = null;
      _activeJob = null;
      setState(() {
        _loading = false;
        _response = const HttpResponseResult(
          statusCode: 0,
          body: '',
          error: _kOverloadErrorMsg,
        );
      });
    }
  }

  static String _stripHtml(String html) => html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|h1|h2|h3|div|li)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .trim();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('browser_url_field'),
                  controller: _urlCtrl,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'URL',
                    hintText: 'http://site.local/index.html',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _go(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _go, child: const Text('Go')),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: _loading
                  ? const Center(child: Text('Waiting for HTTP response...'))
                  : _response == null
                      ? const Center(
                          child: Text('Enter a lab URL (e.g. http://web.lab.local) and tap Go.'),
                        )
                      : _response!.error != null
                          ? Center(
                              child: Text(
                                _response!.error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            )
                          : SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'HTTP ${_response!.statusCode}',
                                    style: Theme.of(context).textTheme.labelSmall,
                                  ),
                                  const Divider(),
                                  SelectableText(
                                    _stripHtml(_response!.body),
                                    style: Theme.of(context).textTheme.bodyLarge,
                                  ),
                                ],
                              ),
                            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsoleTerminalView extends StatelessWidget {
  const _ConsoleTerminalView({
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final peer = controller.topology.findPeer(PortRef(device.id, 'RS232'));
        if (peer == null || peer.link.cable != CableType.console) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.settings_input_hdmi, size: 48),
                  SizedBox(height: 12),
                  Text(
                    'No Console Connection',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Connect a Console cable from this PC RS232 port to a Cisco Router or Switch Console0 port.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }
        return IosTerminalSheet(
          controller: controller,
          device: peer.device,
          embedded: true,
        );
      },
    );
  }
}
