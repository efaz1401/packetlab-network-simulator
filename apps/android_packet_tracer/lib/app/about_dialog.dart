import 'package:flutter/material.dart';

/// Displays the clean-room educational About dialog for Android Packet Tracer Beta.
Future<void> showAptAboutDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.hub_outlined),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Android Packet Tracer Beta',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Version 1.1.0-beta',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            SizedBox(height: 10),
            Text(
              'Independent clean-room educational network simulator; not affiliated with Cisco Systems, Inc.',
            ),
            SizedBox(height: 10),
            Text(
              '100% Offline • Multi-Vendor Plugin Architecture (Cisco IOS plugin included; ready for MikroTik, Juniper, Arista, and Huawei plugins).',
            ),
            SizedBox(height: 10),
            Text(
              'Simulated protocols: Ethernet II, IEEE 802.3/LLC/SNAP, Cisco HDLC, ARP, IPv4, ICMP, 802.1Q VLANs, DTP, 802.1D STP, Port Security, CDP, DHCP & DHCP Relay, DNS, TCP/HTTP, Telnet & SSHv2 VTY, IPv4 ACLs, Static NAT & PAT, RIPv2, and Single-Area OSPF.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
