import 'package:flutter/material.dart';

/// Metadata for a bundled offline starter lab in `assets/labs/`.
class StarterLabMeta {
  const StarterLabMeta({
    required this.assetPath,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String assetPath;
  final String title;
  final String subtitle;
  final IconData icon;
}

const List<StarterLabMeta> bundledStarterLabs = [
  StarterLabMeta(
    assetPath: 'assets/labs/01_basic_lan.apt.json',
    title: '01 — Basic Switched LAN',
    subtitle: '2 PCs + Catalyst 2960 Switch (ARP, MAC learning, ICMP)',
    icon: Icons.lan,
  ),
  StarterLabMeta(
    assetPath: 'assets/labs/02_static_routing.apt.json',
    title: '02 — Static Routing over Serial WAN',
    subtitle: '2× Cisco 1941 over Serial DCE/DTE + static ip route',
    icon: Icons.alt_route,
  ),
  StarterLabMeta(
    assetPath: 'assets/labs/03_router_on_a_stick.apt.json',
    title: '03 — Router-on-a-Stick Inter-VLAN Routing',
    subtitle: 'VLAN 10 & 20 + 802.1Q trunk + Cisco 1941 sub-interfaces',
    icon: Icons.account_tree,
  ),
  StarterLabMeta(
    assetPath: 'assets/labs/04_ospf_and_dhcp.apt.json',
    title: '04 — OSPF Area 0 & Router DHCP',
    subtitle: '2× Cisco 1941 OSPF Area 0 + Router DHCP pool + PC',
    icon: Icons.hub,
  ),
  StarterLabMeta(
    assetPath: 'assets/labs/05_stp_and_web_dns.apt.json',
    title: '05 — Redundant STP Loop + DNS & Web Server',
    subtitle: '2× Catalyst 2960 STP blocking + Server-PT DNS & HTTP',
    icon: Icons.public,
  ),
  StarterLabMeta(
    assetPath: 'assets/labs/06_nat_pat_and_acl.apt.json',
    title: '06 — NAT/PAT & Extended ACL Firewall',
    subtitle: 'Static NAT + PAT Overload + Extended ACL firewall filtering',
    icon: Icons.security,
  ),
  StarterLabMeta(
    assetPath: 'assets/labs/07_port_security_and_ssh.apt.json',
    title: '07 — Switch Port Security & SSH Management',
    subtitle: 'Catalyst 2960 sticky MAC security + SSHv2 + RSA keys',
    icon: Icons.vpn_lock,
  ),
];

/// Modal sheet allowing one-tap loading of any of the 7 bundled starter labs.
class StarterLabsSheet extends StatelessWidget {
  const StarterLabsSheet({
    super.key,
    required this.onSelectAsset,
  });

  final ValueChanged<String> onSelectAsset;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                const Icon(Icons.school_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Starter Labs',
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Close Starter Labs',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: bundledStarterLabs.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final lab = bundledStarterLabs[index];
                return ListTile(
                  leading: CircleAvatar(
                    child: Icon(lab.icon, size: 20),
                  ),
                  title: Text(lab.title),
                  subtitle: Text(lab.subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onSelectAsset(lab.assetPath),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
