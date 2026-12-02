import 'package:cli_framework/cli_framework.dart';
import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../state/workspace_controller.dart';

/// GUI quick-configuration sheet for Cisco routers and switches that dispatches
/// every change through [TerminalSession] and shows the live "Equivalent IOS Commands".
class DeviceConfigSheet extends StatefulWidget {
  const DeviceConfigSheet({
    super.key,
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  @override
  State<DeviceConfigSheet> createState() => _DeviceConfigSheetState();
}

class _DeviceConfigSheetState extends State<DeviceConfigSheet> {
  late final TextEditingController _hostnameCtrl;
  late String _selectedIface;
  late final TextEditingController _ipCtrl;
  late final TextEditingController _maskCtrl;
  late final TextEditingController _routeNetCtrl;
  late final TextEditingController _routeMaskCtrl;
  late final TextEditingController _routeHopCtrl;
  late final TextEditingController _vlanIdCtrl;
  late final TextEditingController _vlanNameCtrl;
  final List<String> _iosLog = [];
  String? _feedback;

  bool get _isSwitch =>
      widget.device.role == DeviceRole.l2Switch ||
      widget.device.role == DeviceRole.l3Switch;
  bool get _isRouter =>
      widget.device.role == DeviceRole.router ||
      widget.device.role == DeviceRole.l3Switch;

  List<String> get _ifaceNames =>
      widget.device.config.interfaces.keys.toList();

  @override
  void initState() {
    super.initState();
    _hostnameCtrl = TextEditingController(text: widget.device.config.hostname);
    _selectedIface = _ifaceNames.isNotEmpty ? _ifaceNames.first : '';
    _ipCtrl = TextEditingController();
    _maskCtrl = TextEditingController();
    _routeNetCtrl = TextEditingController();
    _routeMaskCtrl = TextEditingController(text: '255.255.255.0');
    _routeHopCtrl = TextEditingController();
    _vlanIdCtrl = TextEditingController();
    _vlanNameCtrl = TextEditingController();
    _loadSelectedIfaceFields();
  }

  @override
  void didUpdateWidget(DeviceConfigSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device.id != widget.device.id) {
      _hostnameCtrl.text = widget.device.config.hostname;
      _selectedIface = _ifaceNames.isNotEmpty ? _ifaceNames.first : '';
      _loadSelectedIfaceFields();
      _iosLog.clear();
      _feedback = null;
    }
  }

  void _loadSelectedIfaceFields() {
    final cfg = widget.device.config.interfaces[_selectedIface];
    _ipCtrl.text = cfg?.ip?.toString() ?? '';
    _maskCtrl.text = cfg?.mask?.toString() ?? '';
  }

  @override
  void dispose() {
    _hostnameCtrl.dispose();
    _ipCtrl.dispose();
    _maskCtrl.dispose();
    _routeNetCtrl.dispose();
    _routeMaskCtrl.dispose();
    _routeHopCtrl.dispose();
    _vlanIdCtrl.dispose();
    _vlanNameCtrl.dispose();
    super.dispose();
  }

  void _ensurePrivExec(TerminalSession session, {bool logEnable = false}) {
    final dialect = session.dialect;
    if (dialect is! CiscoIosDialect) return;
    if (dialect.isAwaitingConsolePassword) {
      session.executeLine(
        widget.device.config.lines['con 0']?.password ?? '',
      );
    }
    if (dialect.isAwaitingEnablePassword) {
      session.executeLine(
        widget.device.config.enableSecret ??
            widget.device.config.enablePassword ??
            '',
      );
    }
    if (dialect.mode == IosMode.userExec) {
      session.executeLine('enable');
      if (logEnable) _iosLog.add('enable');
      if (session.isAwaitingPassword) {
        session.executeLine(
          widget.device.config.enableSecret ??
              widget.device.config.enablePassword ??
              '',
        );
      }
    } else if (dialect.mode != IosMode.privExec) {
      session.executeLine('end');
    }
  }

  void _dispatchConfig(List<String> configLines) {
    final session = widget.controller.terminalFor(widget.device.id);
    if (session.dialect is CiscoIosDialect) {
      _ensurePrivExec(session, logEnable: true);
      session.executeLine('configure terminal');
      _iosLog.add('configure terminal');
    }

    String? lastErr;
    for (final line in configLines) {
      final out = session.executeLine(line);
      _iosLog.add(line);
      if (out.startsWith('% ') && !out.startsWith('%LINK') && !out.startsWith('%LINEPROTO')) {
        lastErr = out;
      }
    }
    session.executeLine('end');
    _iosLog.add('end');
    widget.controller.markDirty();
    setState(() {
      _feedback = lastErr ?? 'Applied via IOS CLI.';
    });
  }

  void _dispatchExec(String execCmd) {
    final session = widget.controller.terminalFor(widget.device.id);
    _ensurePrivExec(session);
    final out = session.executeLine(execCmd);
    _iosLog.add(execCmd);
    widget.controller.markDirty();
    setState(() => _feedback = out.isEmpty ? 'Done.' : out.split('\n').last);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.device.config.interfaces[_selectedIface];
    final vlanIds = widget.device.config.vlans.keys.toList()..sort();
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${WorkspaceController.friendlyNameOf(widget.device)} — Quick Config',
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Close Config',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Global Settings
                Text('Global', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                _buildFieldWithAction(
                  context,
                  field: TextField(
                    key: const ValueKey('config_hostname_field'),
                    controller: _hostnameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Hostname',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  action: FilledButton(
                    onPressed: () {
                      final h = _hostnameCtrl.text.trim();
                      if (h.isNotEmpty) _dispatchConfig(['hostname $h']);
                    },
                    child: const Text('Apply Hostname'),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          _dispatchExec('copy running-config startup-config'),
                      icon: const Icon(Icons.save, size: 16),
                      label: const Text('Save NVRAM'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _dispatchExec('erase startup-config'),
                      icon: const Icon(Icons.delete_sweep, size: 16),
                      label: const Text('Erase NVRAM'),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // Interface Config
                if (_ifaceNames.isNotEmpty) ...[
                  Text(
                    'Interface',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey('iface_${widget.device.id}'),
                    initialValue: _selectedIface,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final name in _ifaceNames)
                        DropdownMenuItem(
                          value: name,
                          child: Text(name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        _selectedIface = v;
                        _loadSelectedIfaceFields();
                      });
                    },
                  ),
                  if (cfg != null) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Port Status (no shutdown)'),
                      value: cfg.adminUp,
                      onChanged: (up) => _dispatchConfig([
                        'interface $_selectedIface',
                        up ? 'no shutdown' : 'shutdown',
                      ]),
                    ),
                    if (widget.device.role == DeviceRole.l3Switch &&
                        !cfg.isSvi &&
                        !cfg.isLoopback)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Routed Port (no switchport)'),
                        value: cfg.isRoutedPort,
                        onChanged: (routed) => _dispatchConfig([
                          'interface $_selectedIface',
                          routed ? 'no switchport' : 'switchport',
                        ]),
                      ),
                    if (widget.device.role == DeviceRole.router ||
                        cfg.isSvi ||
                        cfg.isRoutedPort ||
                        cfg.isLoopback) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _ipCtrl,
                              decoration: const InputDecoration(
                                labelText: 'IPv4 Address',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _maskCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Subnet Mask',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.tonal(
                          onPressed: () {
                            final ip = _ipCtrl.text.trim();
                            final mask = _maskCtrl.text.trim();
                            if (ip.isNotEmpty && mask.isNotEmpty) {
                              _dispatchConfig([
                                'interface $_selectedIface',
                                'ip address $ip $mask',
                              ]);
                            }
                          },
                          child: const Text('Apply IP'),
                        ),
                      ),
                    ],
                    if (_isSwitch &&
                        !cfg.isSvi &&
                        !cfg.isRoutedPort &&
                        !cfg.isLoopback) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Access'),
                            selected: cfg.mode == SwitchportMode.access,
                            onSelected: (_) => _dispatchConfig([
                              'interface $_selectedIface',
                              'switchport mode access',
                            ]),
                          ),
                          ChoiceChip(
                            label: const Text('Trunk'),
                            selected: cfg.mode == SwitchportMode.trunk,
                            onSelected: (_) => _dispatchConfig([
                              'interface $_selectedIface',
                              'switchport mode trunk',
                            ]),
                          ),
                          FilterChip(
                            label: const Text('PortFast'),
                            selected: cfg.portFast,
                            onSelected: (v) => _dispatchConfig([
                              'interface $_selectedIface',
                              v
                                  ? 'spanning-tree portfast'
                                  : 'no spanning-tree portfast',
                            ]),
                          ),
                        ],
                      ),
                      if (cfg.mode == SwitchportMode.access) ...[
                        const SizedBox(height: 10),
                        _buildVlanDropdown(
                          keyPrefix: 'access_vlan',
                          label: 'Access VLAN',
                          selectedVlan: cfg.accessVlan,
                          vlanIds: vlanIds,
                          onSelected: (vid) => _dispatchConfig([
                            'interface $_selectedIface',
                            'switchport access vlan $vid',
                          ]),
                        ),
                      ],
                      if (cfg.mode == SwitchportMode.trunk) ...[
                        const SizedBox(height: 10),
                        _buildVlanDropdown(
                          keyPrefix: 'native_vlan',
                          label: 'Native VLAN',
                          selectedVlan: cfg.nativeVlan,
                          vlanIds: vlanIds,
                          onSelected: (vid) => _dispatchConfig([
                            'interface $_selectedIface',
                            'switchport trunk native vlan $vid',
                          ]),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Allowed VLANs: ${cfg.trunkAllowed == null ? 'All (1-1005)' : (cfg.trunkAllowed!.toList()..sort()).join(', ')}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ],
                ],

                // VLAN Database (switches)
                if (_isSwitch) ...[
                  const Divider(height: 24),
                  Text(
                    'VLAN Database',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: TextField(
                          controller: _vlanIdCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'ID',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _vlanNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'VLAN Name',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: () {
                          final vid = int.tryParse(_vlanIdCtrl.text.trim());
                          final name = _vlanNameCtrl.text.trim();
                          if (vid != null && vid >= 1 && vid <= 4094) {
                            _dispatchConfig([
                              'vlan $vid',
                              if (name.isNotEmpty) 'name $name',
                            ]);
                          }
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final vid in vlanIds)
                        Chip(
                          label: Text(
                            'VLAN $vid (${widget.device.config.vlans[vid]})',
                          ),
                          onDeleted: vid == 1
                              ? null
                              : () => _dispatchConfig(['no vlan $vid']),
                          deleteButtonTooltipMessage: vid == 1
                              ? null
                              : 'Delete VLAN $vid',
                        ),
                    ],
                  ),
                ],

                // Static Routes (routers & L3 switches)
                if (_isRouter) ...[
                  const Divider(height: 24),
                  Text(
                    'Static Routes',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _routeNetCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Network',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _routeMaskCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Mask',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildFieldWithAction(
                    context,
                    field: TextField(
                      controller: _routeHopCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Next Hop',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    action: FilledButton.tonal(
                      onPressed: () {
                        final net = _routeNetCtrl.text.trim();
                        final mask = _routeMaskCtrl.text.trim();
                        final hop = _routeHopCtrl.text.trim();
                        if (net.isNotEmpty &&
                            mask.isNotEmpty &&
                            hop.isNotEmpty) {
                          _dispatchConfig(['ip route $net $mask $hop']);
                        }
                      },
                      child: const Text('Add Route'),
                    ),
                  ),
                ],

                if (_feedback != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _feedback!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Live Equivalent IOS Commands box
          Container(
            width: double.infinity,
            color: const Color(0xFF0D1117),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 88,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Equivalent IOS Commands',
                        style: TextStyle(
                          color: Color(0xFF58A6FF),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: SingleChildScrollView(
                          reverse: true,
                          child: Text(
                            _iosLog.isEmpty
                                ? '// Edits made here run directly in IOS CLI'
                                : _iosLog.join('\n'),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFFE6EDF3),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldWithAction(
    BuildContext context, {
    required Widget field,
    required Widget action,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (textScale >= 1.35 && constraints.maxWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: action),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 8),
            action,
          ],
        );
      },
    );
  }

  Widget _buildVlanDropdown({
    required String keyPrefix,
    required String label,
    required int selectedVlan,
    required List<int> vlanIds,
    required ValueChanged<int> onSelected,
  }) {
    final hasSelected = vlanIds.contains(selectedVlan);
    return DropdownButtonFormField<int>(
      key: ValueKey(
        '${keyPrefix}_${_selectedIface}_${selectedVlan}_${vlanIds.join("_")}',
      ),
      initialValue: hasSelected ? selectedVlan : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      hint: hasSelected ? null : Text('VLAN $selectedVlan'),
      items: [
        for (final vid in vlanIds)
          DropdownMenuItem(
            value: vid,
            child: Text(
              'VLAN $vid (${widget.device.config.vlans[vid]})',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (vid) {
        if (vid != null) onSelected(vid);
      },
    );
  }
}
