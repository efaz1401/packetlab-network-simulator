import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../state/workspace_controller.dart';

/// Live tabbed device inspection tables (`ARP`, `Routing`, `MAC Table`,
/// `VLANs`, `STP`, `CDP`, `OSPF`, `NAT`).
enum _DeviceTableKind { arp, routing, mac, vlans, stp, cdp, ospf, nat }

class DeviceTablesSheet extends StatelessWidget {
  const DeviceTablesSheet({
    super.key,
    required this.controller,
    required this.device,
  });

  final WorkspaceController controller;
  final DeviceNode device;

  List<_DeviceTableKind> get _tableKinds => switch (device.role) {
    DeviceRole.l2Switch => const [
      _DeviceTableKind.mac,
      _DeviceTableKind.stp,
      _DeviceTableKind.vlans,
      _DeviceTableKind.cdp,
      _DeviceTableKind.arp,
    ],
    DeviceRole.l3Switch => const [
      _DeviceTableKind.routing,
      _DeviceTableKind.mac,
      _DeviceTableKind.vlans,
      _DeviceTableKind.stp,
      _DeviceTableKind.arp,
      _DeviceTableKind.ospf,
      _DeviceTableKind.cdp,
      _DeviceTableKind.nat,
    ],
    DeviceRole.router => const [
      _DeviceTableKind.routing,
      _DeviceTableKind.arp,
      _DeviceTableKind.ospf,
      _DeviceTableKind.nat,
      _DeviceTableKind.cdp,
    ],
    DeviceRole.pc || DeviceRole.server || DeviceRole.hub => const [
      _DeviceTableKind.arp,
      _DeviceTableKind.routing,
    ],
  };

  String _tabTitle(_DeviceTableKind kind) => switch (kind) {
    _DeviceTableKind.arp => 'ARP',
    _DeviceTableKind.routing => 'Routing',
    _DeviceTableKind.mac => 'MAC Table',
    _DeviceTableKind.vlans => 'VLANs',
    _DeviceTableKind.stp => 'STP',
    _DeviceTableKind.cdp => 'CDP',
    _DeviceTableKind.ospf => 'OSPF',
    _DeviceTableKind.nat => 'NAT',
  };

  Widget _tabView(BuildContext context, _DeviceTableKind kind) =>
      switch (kind) {
        _DeviceTableKind.arp => _buildArpTab(),
        _DeviceTableKind.routing => _buildRoutingTab(context),
        _DeviceTableKind.mac => _buildMacTab(),
        _DeviceTableKind.vlans => _buildVlanTab(),
        _DeviceTableKind.stp => _buildStpTab(),
        _DeviceTableKind.cdp => _buildCdpTab(),
        _DeviceTableKind.ospf => _buildOspfTab(),
        _DeviceTableKind.nat => _buildNatTab(),
      };

  @override
  Widget build(BuildContext context) {
    final kinds = _tableKinds;
    final tabs = [for (final k in kinds) Tab(text: _tabTitle(k))];

    return DefaultTabController(
      length: tabs.length,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final views = [for (final k in kinds) _tabView(context, k)];
          return SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${WorkspaceController.friendlyNameOf(device)} — Live Tables',
                          style: Theme.of(context).textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close Tables',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ],
                  ),
                ),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: tabs,
                ),
                Expanded(child: TabBarView(children: views)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildArpTab() {
    final entries = device.runtime.arp.values.toList()
      ..sort((a, b) => a.ip.compareTo(b.ip));
    if (entries.isEmpty) {
      return const Center(child: Text('ARP table is empty.'));
    }
    return ListView.separated(
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final e = entries[i];
        return ListTile(
          dense: true,
          title: Text('${e.ip}  ->  ${e.mac.toCiscoString()}'),
          subtitle: Text(
            '${e.interfaceName} (${e.isStatic ? 'Static' : 'Dynamic'})',
          ),
        );
      },
    );
  }

  Widget _buildRoutingTab(BuildContext context) {
    final rib = RoutingTable.buildFor(device, controller.topology);
    if (rib.entries.isEmpty) {
      return const Center(child: Text('Routing table is empty.'));
    }
    return ListView.separated(
      itemCount: rib.entries.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final r = rib.entries[i];
        final code = switch (r.source) {
          RouteSource.connected => 'C',
          RouteSource.staticRoute => 'S',
          RouteSource.rip => 'R',
          RouteSource.ospf => 'O',
        };
        final badgeColor = switch (r.source) {
          RouteSource.connected => Colors.teal,
          RouteSource.staticRoute => Colors.indigo,
          RouteSource.rip => Colors.lightGreen.shade800,
          RouteSource.ospf => Colors.deepOrange,
        };
        return ListTile(
          dense: true,
          leading: CircleAvatar(
            radius: 14,
            backgroundColor: badgeColor,
            child: Text(
              code,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          title: Text('${r.network}/${r.mask.prefixLength}'),
          subtitle: Text(
            r.nextHop != null
                ? 'via ${r.nextHop} [${r.adminDistance}/${r.metric}] ${r.egressInterface ?? ''}'
                : 'directly connected, ${r.egressInterface ?? ''}',
          ),
        );
      },
    );
  }

  Widget _buildMacTab() {
    final entries = device.runtime.cam.values.toList()
      ..sort((a, b) => a.vlanId.compareTo(b.vlanId));
    if (entries.isEmpty) {
      return const Center(child: Text('MAC address table is empty.'));
    }
    return ListView.separated(
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final e = entries[i];
        return ListTile(
          dense: true,
          title: Text(e.mac.toCiscoString()),
          subtitle: Text(
            'VLAN ${e.vlanId}  |  ${CiscoInterfaceParser.abbreviate(e.portName)}  (${e.isStatic ? 'STATIC' : 'DYNAMIC'})',
          ),
        );
      },
    );
  }

  Widget _buildVlanTab() {
    final ids = device.config.vlans.keys.toList()..sort();
    return ListView.separated(
      itemCount: ids.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final vid = ids[i];
        final name = device.config.vlans[vid]!;
        final ports = device.ports
            .where((p) {
              final c = device.config.interfaces[p.name];
              final st = device.runtime.portState(p.name);
              return p.media == PortMedia.copper &&
                  c != null &&
                  !c.isRoutedPort &&
                  c.mode != SwitchportMode.trunk &&
                  st.switchMode != OperationalSwitchMode.trunk &&
                  c.accessVlan == vid;
            })
            .map((p) => CiscoInterfaceParser.abbreviate(p.name))
            .join(', ');
        return ListTile(
          dense: true,
          title: Text('VLAN $vid — $name'),
          subtitle: Text(ports.isEmpty ? 'No access ports' : ports),
        );
      },
    );
  }

  Widget _buildStpTab() {
    final stp = device.runtime.stp;
    final activePorts = stp.portStates.entries
        .where((e) => e.value != StpPortState.disabled)
        .toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'VLAN0001  |  Root: ${stp.rootPriority}.${stp.rootMac.toCiscoString()}\n'
              '${stp.isRootBridge ? 'This bridge is the Root Bridge' : 'Root Cost: ${stp.rootCost} via ${stp.rootPortName ?? '-'}'}',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        for (final entry in activePorts)
          ListTile(
            dense: true,
            title: Text(CiscoInterfaceParser.abbreviate(entry.key)),
            subtitle: Text(
              'Role: ${stp.portRoles[entry.key] ?? '-'}   State: ${entry.value.name.toUpperCase()}',
            ),
          ),
      ],
    );
  }

  Widget _buildCdpTab() {
    final neighbors = device.runtime.cdpNeighbors;
    if (neighbors.isEmpty) {
      return const Center(child: Text('No CDP neighbors discovered yet.'));
    }
    return ListView.separated(
      itemCount: neighbors.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final n = neighbors[i];
        return ListTile(
          dense: true,
          title: Text('${n.deviceId} (${n.platform})'),
          subtitle: Text(
            'Local: ${CiscoInterfaceParser.abbreviate(n.localPort)}  ->  Remote: ${CiscoInterfaceParser.abbreviate(n.remotePort)}',
          ),
        );
      },
    );
  }

  Widget _buildOspfTab() {
    final neighbors = device.runtime.ospf.neighbors.values.toList();
    if (neighbors.isEmpty) {
      return const Center(child: Text('No OSPF neighbors adjacent.'));
    }
    return ListView.separated(
      itemCount: neighbors.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final n = neighbors[i];
        return ListTile(
          dense: true,
          title: Text('Router-ID ${n.routerId}  (${n.state})'),
          subtitle: Text('Peer ${n.peerIp} on ${n.interfaceName}'),
        );
      },
    );
  }

  Widget _buildNatTab() {
    final nowMs = controller.engine.clockMs;
    final staticRules = device.config.staticNatRules;
    final patRules = device.config.patRules;
    final dynamicEntries = device.runtime.natTranslations
        .where((e) => e.isStatic || e.expiresAtMs > nowMs)
        .toList();

    if (staticRules.isEmpty &&
        dynamicEntries.isEmpty &&
        patRules.isEmpty &&
        device.runtime.natHits == 0 &&
        device.runtime.natMisses == 0) {
      return const Center(child: Text('NAT translation table is empty.'));
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Active: ${staticRules.length + dynamicEntries.length} '
              '(${staticRules.length} static, ${dynamicEntries.length} dynamic)\n'
              'Hits: ${device.runtime.natHits}   Misses: ${device.runtime.natMisses}'
              '${patRules.isEmpty ? '' : '\nPAT Rules: ${patRules.map((r) => 'ACL ${r.aclName} -> ${CiscoInterfaceParser.abbreviate(r.outsideInterface)} overload').join(', ')}'}',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        if (staticRules.isEmpty && dynamicEntries.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 24),
            child: Center(child: Text('No active NAT translations.')),
          ),
        for (final r in staticRules)
          ListTile(
            dense: true,
            leading: const CircleAvatar(
              radius: 14,
              backgroundColor: Colors.deepPurple,
              child: Text(
                'S',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text('${r.insideLocal}  <->  ${r.insideGlobal}'),
            subtitle: const Text('STATIC (1:1 Inside Local <-> Inside Global)'),
          ),
        for (final e in dynamicEntries)
          ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 14,
              backgroundColor: Colors.teal,
              child: Text(
                e.protocol.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              '${e.insideLocal}:${e.insideLocalPort}  ->  ${e.insideGlobal}:${e.insideGlobalPort}',
            ),
            subtitle: Text(
              '${e.protocol.toUpperCase()}  |  Outside ${e.outsideLocal}:${e.outsidePort}',
            ),
          ),
      ],
    );
  }
}
