# PacketLab — Free Online & Offline Cisco IOS Network Simulator (`v1.1.0-beta`)

> **Learn Computer Networking & CCNA labs on ANY device — no Android phone, no Windows installer, and no Cisco NetAcad login required.**

<p align="center">
  <a href="https://efaz1401.github.io/packetlab-network-simulator/app/"><strong>▶ Launch Live Simulator in Browser (No Install)</strong></a>
  &nbsp;&nbsp;•&nbsp;&nbsp;
  <a href="https://efaz1401.github.io/packetlab-network-simulator/"><strong>🌐 Project Site &amp; FAQ</strong></a>
  &nbsp;&nbsp;•&nbsp;&nbsp;
  <a href="https://github.com/efaz1401/packetlab-network-simulator/releases/latest"><strong>⬇ Download Offline Android APK (18.4 MB)</strong></a>
</p>

**PacketLab** *(formerly Android Packet Tracer Beta)* is an independent, clean-room, open-source network simulator written in **Flutter & Dart**. It combines a discrete-event L1–L7 packet engine (`sim_core`), a vendor-neutral CLI framework (`cli_framework`), a Cisco-style IOS dialect (`vendor_cisco`), and a touch-and-desktop UI that runs **100% client-side in any web browser** or as an **offline Android APK with zero `INTERNET` permission**.

---

## Learn Anywhere — Zero Hardware Barriers

Many students want to practice Cisco IOS routing, switching, VLANs, DHCP, NAT, and ACL labs, but hit a wall: desktop Cisco Packet Tracer requires a PC install and NetAcad login, while Android-only apps leave out people without an Android phone.

| Your Situation | How to Run PacketLab | Requirements |
| :--- | :--- | :--- |
| **No Android phone** (School lab PC, Chromebook, Mac, Linux, iPad, iPhone) | **[Open Live Browser Simulator](https://efaz1401.github.io/packetlab-network-simulator/app/)** | Any modern web browser — zero download, zero account |
| **No PC or laptop** (Android phone or tablet only) | **[Download `app-arm64-v8a-release.apk` (`18.4 MB`)](https://github.com/efaz1401/packetlab-network-simulator/releases/latest)** | Android 8.0+ (`minSdk 26`), 100% offline (`0` `INTERNET` permission) |
| **Want to study offline in class or during exams** | Install the Android APK or run `flutter build web` locally | Zero backend, zero cloud telemetry, zero login |

- **Verified Quality Gate:** `174 / 174` automated tests passing across all 4 packages (`0` analyzer issues), online & Airplane Mode Android Emulator E2E PASS, `1,000`-event `adb monkey` PASS (`0` crashes / `0` ANRs), R8-shrunk `arm64-v8a` APK **`18.42 MiB`**, live REA static audit `0` exposures ([SQA Verification Report](docs/05-sqa-verification-report.md)).

---

## Screenshots

Captured from live verification runs:

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/01-home-onboarding.png" width="240" alt="PacketLab Home Onboarding Workspace" /><br />
      <sub><b>1. Home Onboarding</b><br />Empty canvas CTA &amp; bottom Simulation bar</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/02-device-and-cable-drawer.png" width="240" alt="Device and Cable Drawer" /><br />
      <sub><b>2. Devices &amp; Cables Drawer</b><br />Searchable hardware &amp; media palette</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/03-starter-labs.png" width="240" alt="7 Bundled CCNA Starter Labs" /><br />
      <sub><b>3. 7 Guided Starter Labs</b><br />Ready-to-run CCNA-style offline labs</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/04-stp-simulation-mode.png" width="240" alt="STP Simulation Mode with Amber Blocking Link" /><br />
      <sub><b>4. Simulation Mode &amp; STP</b><br />Amber <code>Altn BLK</code> port, zoom bar &amp; scrubber</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/05-ios-cli-terminal.png" width="240" alt="Interactive Cisco IOS CLI Terminal" /><br />
      <sub><b>5. Interactive IOS CLI Terminal</b><br />Monospace console + <code>Tab/?/Ctrl+C/Ctrl+Z</code> bar</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/06-quick-config-sync.png" width="240" alt="Quick Config Live IOS Command Sync" /><br />
      <sub><b>6. Quick Config Sync</b><br />GUI edits dispatch live IOS commands</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/07-pdu-osi-inspector.png" width="240" alt="OSI Model PDU Inspector and Challenge Me Quiz" /><br />
      <sub><b>7. OSI Model PDU Inspector</b><br />In/Out L1–L7 stack &amp; <code>Challenge Me</code> quiz</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/08-pdu-8023-llc-details.png" width="240" alt="Decoded IEEE 802.3 and LLC Frame Details" /><br />
      <sub><b>8. Frame &amp; PDU Header Decode</b><br />IEEE 802.3, IEEE 802.2 LLC &amp; STP BPDU</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/09-nat-acl-scenario-dock.png" width="240" alt="Lab 06 NAT PAT and Extended ACL Scenario Dock" /><br />
      <sub><b>9. Lab 06: NAT/PAT &amp; Extended ACLs</b><br />Scenario PDU Dock &amp; topology auto-fit</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/10-lab07-port-security-ssh.png" width="240" alt="Lab 07 Switch Port Security and SSH Management" /><br />
      <sub><b>10. Lab 07: Port Security &amp; SSH</b><br />Sticky MAC security + SSHv2 VTY</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/11-complex-pdu-creator.png" width="240" alt="Complex PDU Creator" /><br />
      <sub><b>11. Complex PDU Creator</b><br />Custom L3–L7 protocol, ports &amp; periodicity</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/12-pc-desktop-ssh-client.png" width="240" alt="PC Desktop Telnet and SSH Client" /><br />
      <sub><b>12. PC Desktop Telnet / SSH Client</b><br />VTY management from end-host desktop</sub>
    </td>
  </tr>
</table>

---

## Implemented Capabilities (`v1.1.0-beta`)

### 1. Hardware Catalog & Interactive Canvas
- **7 Device Models:** `Cisco 1941` (2× GigE + 2× Serial), `Cisco 2911` (3× GigE + 2× Serial), `Catalyst 2960` (24× Fa + 2× Gig), `Catalyst 3560` (24× Fa + 2× Gig L3 MLS), `PC`, `Server` (DHCP / DNS / HTTP), and `6-Port Hub`.
- **Cables & Link Lights:** `Auto-Choose`, `Copper Straight-Through`, `Copper Cross-Over`, `Serial DCE`/`DTE` (with `clock rate`), `Console` (RS-232); authentic link lights (**Green** up/forwarding, **Amber** STP blocking/listening/learning, **Red** `administratively down` / `err-disabled`).
- **Workspace UX:** Pan/zoom canvas with auto-fit on lab load, floating zoom bar (`-`, `Fit`, `+`), outer-normal port labels, sticky notes, Light/Dark/System themes, Workspace List (`Inspect`), and non-overlapping bottom `SimulationBar`.

### 2. Clean-Room L1–L7 Protocol Engine (`sim_core`)
- **Layer 1 & 2:** Ethernet II, IEEE 802.3/802.2 LLC/SNAP (BPDU/CDP/DTP), Cisco HDLC, CAM table learning & 300s MAC aging, **IEEE 802.1Q** trunks & sub-interfaces (Router-on-a-Stick), **DTP**, **802.1D STP** convergence & blocking, **Port Security** (`maximum`, `mac-address sticky` / static, `protect`/`restrict`/`shutdown` → `err-disabled`), **CDP**.
- **Layer 3 & Routing:** **ARP** (cold-ARP queueing & multi-hop retry), strict **IPv4** validation, duplicate-IP check, **ICMP** (`Echo Request/Reply`, `TTL Exceeded`, `Destination Unreachable`, Admin Prohibited on ACL deny), Connected/Static Routes with Administrative Distance failover, **RIPv2**, and **Single-Area OSPF** (cost & priority).
- **Security & Address Translation:** **Standard & Extended IPv4 ACLs** (numbered & named, ingress/egress binding, hit counters, OSI drop inspection) and **Static NAT & PAT Overload** (`ip nat inside` / `outside`, `ip nat inside source static`, `ip nat inside source list ... interface ... overload`) with live Router `NAT` table.
- **Layer 4–7 & Services:** **DHCP** server pools + **DHCP Relay** (`ip helper-address`), **DNS** (`A` & `CNAME` records, loop guard), **TCP & HTTP** (`Server` web pages + reactive PC `Web Browser`), **Telnet** (`port 23`), and **SSHv2** (`port 22`, local users, RSA key-size gating, `transport input ssh`).

### 3. Interactive Cisco IOS CLI & PC Desktop
- **12 IOS CLI Modes (`cli_framework` + `vendor_cisco`):** User EXEC (`>`), Privileged EXEC (`#`), Global Config (`(config)#`), Interface, Interface Range, Sub-interface, VLAN, DHCP Pool, Router RIP/OSPF, Standard/Extended Named ACL, and Line (`con 0`, `vty 0 4`) with shortest-prefix matching, `?` help, `Tab` completion, `^` error carets, `no`/`do` prefixes, `banner motd ^C`, universal `| include` / `exclude` / `begin` / `section` output pipes, multi-line paste, console password lock, and touch accessory bar.
- **Quick Config & Live Tables:** GUI edits dispatch real IOS commands; role-tailored `Live Tables` sheets inspect `Routing`, `ARP`, `MAC Table`, `STP`, `VLANs`, `CDP`, `NAT`, and `OSPF` state.
- **PC Desktop (5 Applets):** `IP Configuration` (Static / DHCP), `Command Prompt` (`ping`, `tracert`, `ipconfig`, `arp`, `nslookup`, `telnet`, `ssh`), `Web Browser`, `Telnet / SSH Client`, and `Terminal` (RS-232 serial console).

### 4. Simulation Mode, PDU Inspector & 7 Starter Labs
- **Simulation Controls:** `Back`, `Play/Pause`, `Step Forward`, `Reset`, adjustable speed (`0.5×`–`4×`), `Constant Delay` toggle, 15 protocol filter chips, 1,000-event ring-buffered **Event List**, **Scenario PDU Dock**, and **Complex PDU Creator**.
- **3-Tab PDU Inspector:** `OSI Model` (`In Layers` / `Out Layers` + **Challenge Me** quiz) alongside decoded `Inbound PDU` & `Outbound PDU` headers.
- **7 Guided Starter Labs:** `01_basic_lan`, `02_static_routing`, `03_router_on_a_stick`, `04_ospf_and_dhcp`, `05_stp_and_web_dns`, `06_nat_pat_and_acl`, and `07_port_security_and_ssh`, plus `.apt.json` save/share/autosave on Android.

---

## Architecture (`4`-Package Dart / Flutter Monorepo)

```text
packetlab-network-simulator/
 ├── packages/sim_core/           # Pure Dart DES engine, PDUs, L1-L7 modules, ACL/NAT, .apt.json serializer
 ├── packages/cli_framework/      # Pure Dart vendor-neutral CommandTree, TerminalSession & VendorPlugin API
 ├── packages/vendor_cisco/       # Pure Dart Cisco hardware catalog, IOS dialects, Host CLI & running-config
 ├── apps/android_packet_tracer/  # Flutter Material 3 app (Web + Android), Canvas, sheets & 7 starter labs
 ├── site/                        # SEO landing page, JSON-LD schema, sitemap.xml & robots.txt (GitHub Pages)
 ├── docs/                        # SQA verification report, RE notes, demo script & screenshots
 └── tool/                        # Workspace check runner, lab & adaptive launcher-icon generators
```

`sim_core` depends solely on pure Dart + `collection` (zero Flutter or platform imports) and decouples CLI syntax through `VendorPlugin`, enabling future vendor plugins (`MikroTik`, `Juniper`, `Arista`, `Huawei`) without modifying L1–L7 packet forwarding.

---

## Frequently Asked Questions

**Can I practice Cisco networking labs without an Android phone or Windows PC?**  
Yes — open the **[Live Browser Simulator](https://efaz1401.github.io/packetlab-network-simulator/app/)** on any Chromebook, school PC, Mac, Linux machine, iPad, or iPhone. No install and no login required.

**Can I use PacketLab completely offline without Wi-Fi?**  
Yes — download the `18.4 MB` `app-arm64-v8a-release.apk` on Android (`0` `INTERNET` permission, verified under Android Airplane Mode) or run the web build locally.

**Is this compatible with Cisco `.pkt` or `.pka` files?**  
No. PacketLab is an independent clean-room simulator and uses open `.apt.json` files rather than proprietary encrypted `.pkt`/`.pka` archives.

---

## Limitations & Known Constraints

### Clean-Room & Intentional Non-Goals
- **No `.pkt` / `.pka` / `.pkz` import/export:** Uses open `.apt.json` (`Schema v1`) instead of Cisco's encrypted format.
- **Logical Workspace only:** No Physical View (City/Building/3D Rack), Multiuser P2P sockets, or Activity Wizard auto-grading.
- **IPv4-only stack:** IPv6, SLAAC/ND, OSPFv3, and RIPng are not implemented yet.
- **Protocols out of scope:** BGP, EIGRP, multi-area OSPF (DR/BDR & multi-hop LSA MaxAge withdrawal), per-VLAN PVST+/RSTP/MSTP, VTP, EtherChannel (`LACP`/`PAgP`), LLDP, HSRP/VRRP, SPAN, PPP CHAP/PAP, Frame Relay, MPLS, IPsec/VPN, Wireless/WLC/5G, VoIP/SCCP, FTP/TFTP/SMTP/POP3, dynamic NAT pools (`ip nat pool`), Industrial OT, and IoT MCUs.

### Simulation Fidelity & Platform Notes
- **Simulated SSHv2 & RSA crypto:** `crypto key generate rsa` validates key modulus length (`>= 768` bits) and enforces local credentials + `transport input ssh` offline without real cryptographic sockets.
- **ACL line deletion granularity:** Removing an individual line requires clearing and re-entering the ACL (`no access-list ...` / `no ip access-list ...`).
- **HTTP server port binding:** Simulated `Server` HTTP listens on port `80` (non-`80` Complex HTTP PDUs trigger TCP `RST` for testing ACLs/ports).
- **Web vs. Android file storage:** Browser sessions keep labs in memory; full `.apt.json` disk export, Android SAF picker, share sheet, and autosave are available in the Android APK.
- **Scale & hardware testing:** Benchmarked for `5–50` device classroom labs (`1,000`-event FIFO ring buffer); Android E2E, Airplane Mode, Monkey, and R8 checks ran on `x86_64` Android Emulator (`API 36`), while split ARM APKs passed `aapt2`/`apksigner`/`rea` static audits (not yet tested on a physical ARM handset).

---

## Build & Run Locally

### Run Full Static Analysis & Tests (`174 / 174`)
```powershell
dart pub get
dart run tool/check.dart
```

### Run in Your Browser (Web)
```powershell
cd apps/android_packet_tracer
flutter run -d chrome
# Or build a static web bundle:
flutter build web --release --no-wasm-dry-run
```

### Build Offline Android APKs (R8 Shrunk)
```powershell
cd apps/android_packet_tracer
flutter build apk --release --split-per-abi
flutter build apk --release
```

---

## Documentation Index

- **[SQA Verification & Release Sign-Off Report](docs/05-sqa-verification-report.md)** — Full test inventory (`174/174`), R8 metrics, APK SHA-256 hashes, Airplane Mode E2E, 1,000-event Monkey results, and live REA Evidence IDs (`0` exposures).
- **[5-Minute Live Classroom Demo Script](docs/DEMO_SCRIPT.md)** — Offline presentation walkthrough.
- **[Reverse-Engineering & Design Archive](docs/01-reverse-engineering-findings.md)** — Clean-room behavioral specifications (`docs/01`–`03`) and engineering plans (`docs/superpowers/`).

---

## License & Clean-Room Notice

Released under the **[MIT License](LICENSE)**.  
PacketLab is an **independent educational project** and is **not affiliated with, endorsed by, or derived from Cisco Systems, Inc.** No proprietary Cisco IOS images, binaries, `.pkt` codecs, or copyrighted icons are included.
