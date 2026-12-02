import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Server-PT Services configuration view (`DHCP`, `DNS`, `HTTP`).
class ServerServicesSheet extends StatefulWidget {
  const ServerServicesSheet({
    super.key,
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  @override
  State<ServerServicesSheet> createState() => _ServerServicesSheetState();
}

class _ServerServicesSheetState extends State<ServerServicesSheet> {
  final _poolName = TextEditingController(text: 'serverPool');
  final _poolNet = TextEditingController(text: '192.168.1.0');
  final _poolMask = TextEditingController(text: '255.255.255.0');
  final _poolStart = TextEditingController(text: '192.168.1.10');
  final _poolGw = TextEditingController(text: '192.168.1.1');
  final _poolDns = TextEditingController();

  final _dnsName = TextEditingController();
  final _dnsValue = TextEditingController();
  DnsRecordType _dnsType = DnsRecordType.a;

  final _httpPath = TextEditingController(text: '/index.html');
  late final TextEditingController _httpBody;

  ServerServicesConfig get _services =>
      widget.device.config.services ??= ServerServicesConfig();

  @override
  void initState() {
    super.initState();
    _httpBody = TextEditingController(
      text: _services.httpPages['/index.html'] ??
          '<h1>Android Packet Tracer Beta</h1><p>Welcome to your local lab web server.</p>',
    );
  }

  @override
  void dispose() {
    _poolName.dispose();
    _poolNet.dispose();
    _poolMask.dispose();
    _poolStart.dispose();
    _poolGw.dispose();
    _poolDns.dispose();
    _dnsName.dispose();
    _dnsValue.dispose();
    _httpPath.dispose();
    _httpBody.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'DHCP'),
              Tab(text: 'DNS'),
              Tab(text: 'HTTP'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildDhcpTab(),
                _buildDnsTab(),
                _buildHttpTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDhcpTab() {
    final pools = widget.device.config.dhcpPools;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('DHCP Service'),
          value: _services.dhcpEnabled,
          onChanged: (v) {
            setState(() => _services.dhcpEnabled = v);
            widget.controller.markDirty();
          },
        ),
        TextField(
          controller: _poolName,
          decoration: const InputDecoration(
            labelText: 'Pool Name',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _poolNet,
                decoration: const InputDecoration(
                  labelText: 'Network',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _poolMask,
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
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _poolStart,
                decoration: const InputDecoration(
                  labelText: 'Start IP',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _poolGw,
                decoration: const InputDecoration(
                  labelText: 'Default Gateway',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _poolDns,
          decoration: const InputDecoration(
            labelText: 'DNS Server (optional)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.tonal(
          onPressed: () {
            final net = Ipv4Address.tryParse(_poolNet.text.trim());
            final mask = SubnetMask.tryParse(_poolMask.text.trim());
            if (net == null || mask == null || _poolName.text.trim().isEmpty) {
              return;
            }
            setState(() {
              pools.removeWhere((p) => p.name == _poolName.text.trim());
              pools.add(
                DhcpPoolConfig(
                  name: _poolName.text.trim(),
                  network: net,
                  mask: mask,
                  startIp: Ipv4Address.tryParse(_poolStart.text.trim()),
                  defaultRouter: Ipv4Address.tryParse(_poolGw.text.trim()),
                  dnsServer: Ipv4Address.tryParse(_poolDns.text.trim()),
                ),
              );
            });
            widget.controller.markDirty();
          },
          child: const Text('Save DHCP Pool'),
        ),
        const Divider(height: 20),
        for (final p in pools)
          ListTile(
            dense: true,
            title: Text('${p.name} (${p.network}/${p.mask?.prefixLength ?? 0})'),
            subtitle: Text(
              'GW: ${p.defaultRouter ?? '-'}  DNS: ${p.dnsServer ?? '-'}',
            ),
            trailing: IconButton(
              tooltip: 'Delete DHCP pool',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () {
                setState(() => pools.remove(p));
                widget.controller.markDirty();
              },
            ),
          ),
      ],
    );
  }

  Widget _buildDnsTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('DNS Service'),
          value: _services.dnsEnabled,
          onChanged: (v) {
            setState(() => _services.dnsEnabled = v);
            widget.controller.markDirty();
          },
        ),
        TextField(
          controller: _dnsName,
          decoration: const InputDecoration(
            labelText: 'Domain Name (e.g. www.lab.local)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            DropdownButton<DnsRecordType>(
              value: _dnsType,
              items: const [
                DropdownMenuItem(value: DnsRecordType.a, child: Text('A')),
                DropdownMenuItem(value: DnsRecordType.cname, child: Text('CNAME')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _dnsType = v);
              },
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _dnsValue,
                decoration: InputDecoration(
                  labelText:
                      _dnsType == DnsRecordType.a ? 'IPv4 Address' : 'Target Host',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () {
            final name = _dnsName.text.trim();
            final val = _dnsValue.text.trim();
            if (name.isEmpty || val.isEmpty) return;
            setState(() {
              _services.dnsRecords.add(
                DnsRecord(name: name, type: _dnsType, value: val),
              );
              _dnsName.clear();
              _dnsValue.clear();
            });
            widget.controller.markDirty();
          },
          child: const Text('Add DNS Record'),
        ),
        const Divider(height: 20),
        for (final r in _services.dnsRecords)
          ListTile(
            dense: true,
            title: Text('${r.name}  [${r.type.name.toUpperCase()}]'),
            subtitle: Text(r.value),
            trailing: IconButton(
              tooltip: 'Delete DNS record',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () {
                setState(() => _services.dnsRecords.remove(r));
                widget.controller.markDirty();
              },
            ),
          ),
      ],
    );
  }

  Widget _buildHttpTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('HTTP Service (Port 80)'),
          value: _services.httpEnabled,
          onChanged: (v) {
            setState(() => _services.httpEnabled = v);
            widget.controller.markDirty();
          },
        ),
        TextField(
          controller: _httpPath,
          decoration: const InputDecoration(
            labelText: 'Page Path',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _httpBody,
          maxLines: 6,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(
            labelText: 'HTML Content',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.tonal(
          onPressed: () {
            final path = _httpPath.text.trim();
            if (path.isEmpty) return;
            setState(() {
              _services.httpPages[path] = _httpBody.text;
            });
            widget.controller.markDirty();
          },
          child: const Text('Save Page'),
        ),
      ],
    );
  }
}
