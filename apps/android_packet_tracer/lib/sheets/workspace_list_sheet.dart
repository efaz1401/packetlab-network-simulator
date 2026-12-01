import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../canvas/device_icons_painter.dart';
import '../state/workspace_controller.dart';

/// Two-tab workspace overview sheet (`Devices` and `Links`) allowing fast
/// inspection and tap-to-select navigation on crowded topologies.
class WorkspaceListSheet extends StatelessWidget {
  const WorkspaceListSheet({
    super.key,
    required this.controller,
    this.onSelectDevice,
  });

  final WorkspaceController controller;
  final ValueChanged<DeviceNode>? onSelectDevice;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final topo = controller.topology;
          final devices = topo.devices.values.toList();
          final links = topo.links.values.toList();
          final devNoun = devices.length == 1 ? 'device' : 'devices';
          final linkNoun = links.length == 1 ? 'link' : 'links';

          return SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    children: [
                      const Icon(Icons.list_alt_outlined),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Workspace List',
                              style: Theme.of(context).textTheme.titleMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${devices.length} $devNoun • ${links.length} $linkNoun',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close Workspace List',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ],
                  ),
                ),
                const TabBar(
                  tabs: [
                    Tab(text: 'Devices'),
                    Tab(text: 'Links'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildDevicesTab(context, devices),
                      _buildLinksTab(context, topo, links),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDevicesTab(BuildContext context, List<DeviceNode> devices) {
    if (devices.isEmpty) {
      return const Center(
        child: Text('No devices in workspace yet.'),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return ListView.separated(
      itemCount: devices.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final dev = devices[index];
        final isSelected = controller.selectedDeviceId == dev.id;
        final modelLabel =
            controller.registry
                .findTemplate(dev.vendorId, dev.modelId)
                ?.displayName ??
            dev.modelId;
        final roleLabel = _roleLabel(dev.role);
        final primaryIp = _primaryIpLabel(dev);
        final customHost =
            dev.config.hostname != dev.factoryConfig.hostname &&
                dev.config.hostname != dev.displayName
            ? ' (${dev.config.hostname})'
            : '';

        return ListTile(
          selected: isSelected,
          leading: DeviceRoleIcon(
            role: dev.role,
            size: 36,
            selected: isSelected,
            modelBadge: DeviceRoleIcon.badgeForModel(dev.modelId),
          ),
          title: Text('${dev.displayName}$customHost'),
          subtitle: Text(
            '$modelLabel • $roleLabel • $primaryIp',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            isSelected ? Icons.check_circle : Icons.chevron_right,
            color: isSelected ? scheme.primary : null,
          ),
          onTap: () {
            controller.selectDevice(dev.id);
            onSelectDevice?.call(dev);
          },
        );
      },
    );
  }

  Widget _buildLinksTab(
    BuildContext context,
    Topology topo,
    List<Link> links,
  ) {
    if (links.isEmpty) {
      return const Center(
        child: Text('No cables connected yet.'),
      );
    }
    return ListView.separated(
      itemCount: links.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final link = links[index];
        final devA = topo.devices[link.a.deviceId]?.displayName ?? link.a.deviceId;
        final devB = topo.devices[link.b.deviceId]?.displayName ?? link.b.deviceId;
        final portA = CiscoInterfaceParser.abbreviate(link.a.port);
        final portB = CiscoInterfaceParser.abbreviate(link.b.port);
        final lightA = topo.linkLight(link.a);
        final lightB = topo.linkLight(link.b);
        final dceSuffix = link.dce == null
            ? ''
            : ' • DCE: ${topo.devices[link.dce!.deviceId]?.displayName ?? link.dce!.deviceId}';

        return ListTile(
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _lightDot(lightA),
              const SizedBox(width: 4),
              _lightDot(lightB),
            ],
          ),
          title: Text('$devA:$portA ↔ $devB:$portB'),
          subtitle: Text(
            '${_cableLabel(link.cable)} • ${lightA.name.toUpperCase()} / ${lightB.name.toUpperCase()}$dceSuffix',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        );
      },
    );
  }

  static String _roleLabel(DeviceRole role) => switch (role) {
    DeviceRole.router => 'Router',
    DeviceRole.l2Switch => 'L2 Switch',
    DeviceRole.l3Switch => 'L3 Switch',
    DeviceRole.pc => 'PC',
    DeviceRole.server => 'Server',
    DeviceRole.hub => 'Hub',
  };

  static String _cableLabel(CableType cable) => switch (cable) {
    CableType.autoChoose => 'Auto-Choose',
    CableType.copperStraight => 'Copper Straight-Through',
    CableType.copperCross => 'Copper Cross-Over',
    CableType.console => 'Console Cable',
    CableType.serialDce => 'Serial DCE',
    CableType.serialDte => 'Serial DTE',
  };

  static String _primaryIpLabel(DeviceNode dev) {
    InterfaceConfig? fallback;
    for (final iface in dev.config.interfaces.values) {
      if (iface.ip == null) continue;
      if (iface.adminUp) {
        return '${iface.ip} (${CiscoInterfaceParser.abbreviate(iface.name)})';
      }
      fallback ??= iface;
    }
    if (fallback != null) {
      return '${fallback.ip} (${CiscoInterfaceParser.abbreviate(fallback.name)}, down)';
    }
    return 'No IP';
  }

  static Widget _lightDot(LinkLight light) {
    final color = switch (light) {
      LinkLight.up => const Color(0xFF2E7D32),
      LinkLight.down => const Color(0xFFC62828),
      LinkLight.blocking => const Color(0xFFF57C00),
      LinkLight.console => Colors.black87,
    };
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white70, width: 1),
      ),
    );
  }
}
