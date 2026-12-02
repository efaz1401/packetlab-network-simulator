import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Material 3 bottom sheet for creating Complex PDUs (ICMP, TCP, UDP, DNS, HTTP)
/// with custom source/destination ports and One-Shot vs Periodic dispatch.
class ComplexPduSheet extends StatefulWidget {
  const ComplexPduSheet({
    super.key,
    required this.controller,
  });

  final WorkspaceController controller;

  @override
  State<ComplexPduSheet> createState() => _ComplexPduSheetState();
}

class _ComplexPduSheetState extends State<ComplexPduSheet> {
  static const _protocols = <(ProtocolType, String)>[
    (ProtocolType.icmp, 'ICMP'),
    (ProtocolType.tcp, 'TCP'),
    (ProtocolType.udp, 'UDP'),
    (ProtocolType.dns, 'DNS'),
    (ProtocolType.http, 'HTTP'),
  ];

  late final List<DeviceNode> _devices;
  String? _srcId;
  String? _dstId;
  ProtocolType _protocol = ProtocolType.tcp;
  bool _periodic = false;
  final _dstIpCtrl = TextEditingController();
  final _srcPortCtrl = TextEditingController(text: '50000');
  final _dstPortCtrl = TextEditingController(text: '80');
  final _queryCtrl = TextEditingController(text: 'web.lab.local');
  final _pathCtrl = TextEditingController(text: '/index.html');
  final _intervalCtrl = TextEditingController(text: '2000');
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final all = widget.controller.topology.devices.values.toList();
    final endpointDevs =
        all.where((d) => d.role != DeviceRole.hub).toList(growable: false);
    _devices = endpointDevs.isNotEmpty ? endpointDevs : all;
    if (_devices.isNotEmpty) {
      _srcId = _devices.first.id;
      if (_devices.length > 1) {
        _selectDestDevice(_devices.last.id);
      } else {
        _selectDestDevice(_devices.first.id);
      }
    }
  }

  @override
  void dispose() {
    _dstIpCtrl.dispose();
    _srcPortCtrl.dispose();
    _dstPortCtrl.dispose();
    _queryCtrl.dispose();
    _pathCtrl.dispose();
    _intervalCtrl.dispose();
    super.dispose();
  }

  Ipv4Address? _firstIpOf(String deviceId) {
    final dev = widget.controller.topology.devices[deviceId];
    if (dev == null) return null;
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip != null && cfg.adminUp) return cfg.ip;
    }
    return null;
  }

  void _selectDestDevice(String? deviceId) {
    _dstId = deviceId;
    if (deviceId != null) {
      final ip = _firstIpOf(deviceId);
      _dstIpCtrl.text = ip?.toString() ?? '';
    }
  }

  void _onProtocolChanged(ProtocolType next) {
    setState(() {
      _protocol = next;
      _errorMsg = null;
      _dstPortCtrl.text = switch (next) {
        ProtocolType.tcp => '80',
        ProtocolType.udp => '5000',
        ProtocolType.dns => '53',
        ProtocolType.http => '80',
        _ => '',
      };
    });
  }

  void _submit() {
    final srcId = _srcId;
    if (srcId == null) {
      setState(() => _errorMsg = 'Add at least one configured device first.');
      return;
    }
    final ipText = _dstIpCtrl.text.trim();
    Ipv4Address? parsedIp;
    if (ipText.isNotEmpty) {
      parsedIp = Ipv4Address.tryParse(ipText);
      if (parsedIp == null) {
        setState(() => _errorMsg = 'Invalid Destination IPv4 address.');
        return;
      }
    } else if (_dstId == null) {
      setState(() => _errorMsg = 'Select a destination device or enter an IP.');
      return;
    }

    var srcPort = 50000;
    int? dstPort;
    if (_protocol != ProtocolType.icmp) {
      final parsedSrc = int.tryParse(_srcPortCtrl.text.trim());
      final parsedDst = int.tryParse(_dstPortCtrl.text.trim());
      if (parsedSrc == null || parsedSrc < 1 || parsedSrc > 65535) {
        setState(() => _errorMsg = 'Source Port must be between 1 and 65535.');
        return;
      }
      if (parsedDst == null || parsedDst < 1 || parsedDst > 65535) {
        setState(
          () => _errorMsg = 'Destination Port must be between 1 and 65535.',
        );
        return;
      }
      srcPort = parsedSrc;
      dstPort = parsedDst;
    }

    var intervalMs = 0;
    if (_periodic) {
      final parsedInt = int.tryParse(_intervalCtrl.text.trim());
      if (parsedInt == null || parsedInt < 250) {
        setState(
          () => _errorMsg = 'Periodic interval must be at least 250 ms.',
        );
        return;
      }
      intervalMs = parsedInt;
    }

    final err = widget.controller.triggerComplexPdu(
      srcId: srcId,
      dstId: _dstId,
      dstIp: parsedIp,
      protocol: _protocol,
      srcPort: srcPort,
      dstPort: dstPort,
      queryName:
          _protocol == ProtocolType.dns ? _queryCtrl.text.trim() : null,
      httpPath: _protocol == ProtocolType.http ? _pathCtrl.text.trim() : null,
      periodicIntervalMs: intervalMs,
    );
    if (err != null) {
      setState(() => _errorMsg = err);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final insetBottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                const Icon(Icons.send_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Create Complex PDU',
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Close Complex PDU',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              children: [
                if (_devices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Place and configure devices on the canvas before creating a Complex PDU.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _srcId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Source Device',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final d in _devices)
                        DropdownMenuItem(
                          value: d.id,
                          child: Text(
                            WorkspaceController.friendlyNameOf(d),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _srcId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: _dstId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Destination Device',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'Custom IP Address',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final d in _devices)
                        DropdownMenuItem<String?>(
                          value: d.id,
                          child: Text(
                            WorkspaceController.friendlyNameOf(d),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _selectDestDevice(v)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _dstIpCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Destination IP Address',
                      hintText: '192.168.1.10',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Application / Protocol',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (proto, label) in _protocols)
                        ChoiceChip(
                          label: Text(label),
                          selected: _protocol == proto,
                          onSelected: (_) => _onProtocolChanged(proto),
                        ),
                    ],
                  ),
                  if (_protocol != ProtocolType.icmp) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _srcPortCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Source Port',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _dstPortCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Dest Port',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_protocol == ProtocolType.dns) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _queryCtrl,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'DNS Query Hostname',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                  if (_protocol == ProtocolType.http) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pathCtrl,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'HTTP Path',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('One-Shot')),
                      ButtonSegment(value: true, label: Text('Periodic')),
                    ],
                    selected: {_periodic},
                    onSelectionChanged: (s) =>
                        setState(() => _periodic = s.first),
                  ),
                  if (_periodic) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _intervalCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Periodic Interval (ms)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                  if (_errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _errorMsg!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          if (_devices.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + insetBottom),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Icons.send),
                  label: const Text('Create & Send PDU'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
