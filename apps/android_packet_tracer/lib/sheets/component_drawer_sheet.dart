import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../canvas/device_icons_painter.dart';
import '../state/workspace_controller.dart';

/// Searchable bottom sheet for placing Cisco devices or choosing cable tools.
class ComponentDrawerSheet extends StatefulWidget {
  const ComponentDrawerSheet({
    super.key,
    required this.controller,
    required this.onPicked,
    this.spawnPosition,
  });

  final WorkspaceController controller;
  final VoidCallback onPicked;
  final Offset? spawnPosition;

  @override
  State<ComponentDrawerSheet> createState() => _ComponentDrawerSheetState();
}

class _ComponentDrawerSheetState extends State<ComponentDrawerSheet> {
  String _query = '';
  String _selectedCategory = 'All';

  static const _categories = [
    'All',
    'Routers',
    'Switches',
    'End Devices',
    'Hubs',
    'Cables',
  ];

  static const _cables = [
    (CableType.autoChoose, 'Auto-Choose Connection', 'Automatically picks straight/cross/serial'),
    (CableType.copperStraight, 'Copper Straight-Through', 'Connects dissimilar Ethernet devices'),
    (CableType.copperCross, 'Copper Cross-Over', 'Connects like Ethernet devices'),
    (CableType.serialDce, 'Serial DCE', 'WAN serial cable with DCE clock end'),
    (CableType.console, 'Console Cable', 'Connects PC RS232 to Router/Switch Console0'),
  ];

  Offset _nextSpawnOffset() {
    if (widget.spawnPosition != null) return widget.spawnPosition!;
    final count = widget.controller.topology.devices.length;
    final col = count % 4;
    final row = count ~/ 4;
    return Offset(140.0 + col * 140.0, 140.0 + row * 130.0);
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final templates = widget.controller.registry.allTemplates.where((t) {
      if (_selectedCategory == 'Cables') return false;
      if (_selectedCategory != 'All' && t.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.displayName.toLowerCase().contains(q) ||
          t.id.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.description.toLowerCase().contains(q);
    }).toList();

    final showCables =
        _selectedCategory == 'All' || _selectedCategory == 'Cables';
    final filteredCables = showCables
        ? _cables.where((c) {
            if (q.isEmpty) return true;
            return c.$2.toLowerCase().contains(q) ||
                c.$3.toLowerCase().contains(q);
          }).toList()
        : const <(CableType, String, String)>[];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add Device or Cable',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search Cisco 1941, 2960, PC, Serial...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final cat in _categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(cat),
                        selected: _selectedCategory == cat,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final tmpl in templates)
                    ListTile(
                      leading: DeviceRoleIcon(role: tmpl.role, size: 36),
                      title: Text(tmpl.displayName),
                      subtitle: Text(
                        tmpl.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        widget.controller.addDeviceFromTemplate(
                          tmpl.vendorId,
                          tmpl.id,
                          _nextSpawnOffset(),
                        );
                        widget.onPicked();
                      },
                    ),
                  if (filteredCables.isNotEmpty) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Text(
                        'Cables',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    for (final cable in filteredCables)
                      ListTile(
                        leading: const Icon(Icons.cable),
                        title: Text(cable.$2),
                        subtitle: Text(cable.$3),
                        onTap: () {
                          widget.controller.setActiveTool(
                            WorkspaceTool.wire,
                            cableType: cable.$1,
                          );
                          widget.onPicked();
                        },
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
