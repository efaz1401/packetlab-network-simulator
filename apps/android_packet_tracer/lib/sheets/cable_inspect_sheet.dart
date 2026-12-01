import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

/// Quick sheet shown when tapping a cable line on the canvas.
class CableInspectSheet extends StatelessWidget {
  const CableInspectSheet({
    super.key,
    required this.link,
    required this.topology,
    required this.onDisconnect,
  });

  final Link link;
  final Topology topology;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final lightA = topology.linkLight(link.a);
    final lightB = topology.linkLight(link.b);
    final devAName = topology.devices[link.a.deviceId]?.displayName ?? link.a.deviceId;
    final devBName = topology.devices[link.b.deviceId]?.displayName ?? link.b.deviceId;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Cable Details (${link.cable.name})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: _lightDot(lightA),
              title: Text('$devAName : ${link.a.port}'),
              subtitle: Text(
                'Status: ${lightA.name}${link.dce == link.a ? ' (DCE)' : ''}',
              ),
            ),
            ListTile(
              leading: _lightDot(lightB),
              title: Text('$devBName : ${link.b.port}'),
              subtitle: Text(
                'Status: ${lightB.name}${link.dce == link.b ? ' (DCE)' : ''}',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: onDisconnect,
              icon: const Icon(Icons.link_off),
              label: const Text('Disconnect Cable'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lightDot(LinkLight light) {
    final color = switch (light) {
      LinkLight.up => const Color(0xFF2E7D32),
      LinkLight.down => const Color(0xFFC62828),
      LinkLight.blocking => const Color(0xFFF57C00),
      LinkLight.console => Colors.black87,
    };
    return CircleAvatar(radius: 8, backgroundColor: color);
  }
}
