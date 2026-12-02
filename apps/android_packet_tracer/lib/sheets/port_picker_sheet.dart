import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../state/workspace_controller.dart';

/// Displays compatible physical ports on [device], disabling occupied ports.
class PortPickerSheet extends StatelessWidget {
  const PortPickerSheet({
    super.key,
    required this.device,
    required this.topology,
    required this.cableType,
    this.onSelected,
  });

  final DeviceNode device;
  final Topology topology;
  final CableType cableType;
  final void Function(String portName)? onSelected;

  @override
  Widget build(BuildContext context) {
    final compatiblePorts = device.ports
        .where((p) => Topology.isMediaCompatible(p.media, cableType))
        .toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Select Port on ${WorkspaceController.friendlyNameOf(device)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (compatiblePorts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No compatible ports on this device.'),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: compatiblePorts.length,
                  itemBuilder: (context, idx) {
                    final port = compatiblePorts[idx];
                    final ref = PortRef(device.id, port.name);
                    final existing = topology.linkAt(ref);
                    final occupied = existing != null;
                    final String peerText;
                    if (occupied) {
                      final other = existing.otherEnd(ref);
                      final peerName = WorkspaceController.friendlyDeviceNameFor(
                        topology,
                        other.deviceId,
                      );
                      final peerPort = CiscoInterfaceParser.abbreviate(other.port);
                      peerText = 'In use ($peerName:$peerPort)';
                    } else {
                      peerText = port.media.name.toUpperCase();
                    }

                    return ListTile(
                      enabled: !occupied,
                      leading: Icon(
                        port.media == PortMedia.serial
                            ? Icons.bolt
                            : (port.media == PortMedia.console
                                  ? Icons.settings_input_hdmi
                                  : Icons.settings_ethernet),
                      ),
                      title: Text(port.name),
                      subtitle: Text(peerText),
                      onTap: occupied
                          ? null
                          : () {
                              if (onSelected != null) {
                                onSelected!(port.name);
                              } else {
                                Navigator.of(context).pop(port.name);
                              }
                            },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
