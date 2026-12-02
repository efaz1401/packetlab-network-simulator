# Android Packet Tracer Beta (`v1.1.0-beta+2`)

> An independent, **100% offline-first** Cisco CCNA-style network simulator built for Android phones and tablets in **Flutter & Dart**, structured around a vendor-neutral discrete-event packet engine (`sim_core`), a generic CLI parser (`cli_framework`), a Cisco IOS dialect plugin (`vendor_cisco`), and a touch-first Material 3 UI (`android_packet_tracer`).

- **Version:** `1.1.0-beta+2` (`com.aptbeta.packettracer`, `minSdk 26` / Android 8.0, `targetSdk 35` / Android 15)
- **Offline Guarantee:** **Zero** `android.permission.INTERNET`, zero telemetry, zero cloud login — verified online and under Android **Airplane Mode**
- **Verified Quality Gate:** `174 / 174` automated tests passing across all 4 packages (`0` analyzer issues), online & offline Android Emulator E2E PASS, `1,000`-event `adb monkey` PASS (`0` crashes / `0` ANRs), R8-shrunk `arm64-v8a` APK **`18.42 MiB`**, live REA static audit `0` exposures ([SQA Report](docs/05-sqa-verification-report.md))

---

## Screenshots

Captured from live runs on `Android Emulator (Medium_Phone_API_36.1)`:

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/01-home-onboarding.png" width="240" alt="Home Onboarding Workspace" /><br />
      <sub><b>1. Home Onboarding</b><br />Empty canvas CTA & bottom Simulation bar</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/02-device-and-cable-drawer.png" width="240" alt="Device and Cable Drawer" /><br />
      <sub><b>2. Devices & Cables Drawer</b><br />Searchable hardware & media palette</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/03-starter-labs.png" width="240" alt="7 Bundled Starter Labs" /><br />
      <sub><b>3. Bundled Starter Labs (01–07)</b><br />Ready-to-run CCNA-style offline labs</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/04-stp-simulation-mode.png" width="240" alt="STP Simulation Mode" /><br />
      <sub><b>4. Simulation Mode & STP</b><br />Amber <code>Altn BLK</code> port, zoom bar & scrubber</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/05-ios-cli-terminal.png" width="240" alt="Cisco IOS CLI Terminal" /><br />
      <sub><b>5. Touch IOS CLI Terminal</b><br />Monospace console + <code>Tab/?/Ctrl+C/Ctrl+Z</code> bar</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/06-quick-config-sync.png" width="240" alt="Quick Config Mirror" /><br />
      <sub><b>6. Quick Config Sync</b><br />GUI edits dispatch live IOS commands</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/07-pdu-osi-inspector.png" width="240" alt="PDU OSI Model Inspector" /><br />
      <sub><b>7. OSI Model PDU Inspector</b><br />In/Out L1–L7 stack & <code>Challenge Me</code> quiz</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/08-pdu-8023-llc-details.png" width="240" alt="Decoded IEEE 802.3 and LLC Headers" /><br />
      <sub><b>8. Frame & PDU Header Decode</b><br />IEEE 802.3, IEEE 802.2 LLC & STP BPDU</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/09-nat-acl-scenario-dock.png" width="240" alt="NAT PAT ACL Scenario Dock" /><br />
      <sub><b>9. Lab 06: NAT/PAT & Extended ACLs</b><br />Scenario PDU Dock & topology auto-fit</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/10-lab07-port-security-ssh.png" width="240" alt="Lab 07 Port Security and SSH" /><br />
      <sub><b>10. Lab 07: Port Security & SSH</b><br />Sticky MAC security + SSHv2 VTY</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/11-complex-pdu-creator.png" width="240" alt="Complex PDU Creator" /><br />
      <sub><b>11. Complex PDU Creator</b><br />Custom L3–L7 protocol, ports & periodicity</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/12-pc-desktop-ssh-client.png" width="240" alt="PC Desktop Telnet and SSH Client" /><br />
      <sub><b>12. PC Desktop Telnet / SSH Client</b><br />VTY management from end-host desktop</sub>
    </td>
  </tr>
</table>

---

## Implemented Capabilities (`v1.1.0-beta+2`)

### 1. Hardware Catalog & Interactive Canvas
- **7 Device Models:** `Cisco 1941` (2× GigE + 2× Serial), `Cisco 2911` (3× GigE + 2× Serial), `Catalyst 2960` (24× Fa + 2× Gig), `Catalyst 3560` (24× Fa + 2× Gig L3 MLS), `PC`, `Server` (DHCP / DNS / HTTP), and `6-Port Hub`.
- **Cables & Link Lights:** `Auto-Choose`, `Copper Straight-Through`, `Copper Cross-Over`, `Serial DCE`/`DTE` (with `clock rate`), `Console` (RS-232); authentic link lights (**Green** up/forwarding, **Amber** STP blocking/listening/learning, **Red** `administratively down` / `err-disabled`).
- **Mobile Workspace UX:** Smooth pan/zoom canvas with auto-fit on lab load, floating zoom bar (`-`, `Fit`, `+`), toggleable outer-normal port labels, sticky lab notes, Light/Dark/System themes, Workspace List (`Inspect`), and bottom `SimulationBar` (zero overlapping controls in portrait & landscape).

### 2. Clean-Room L1–L7 Protocol Engine (`sim_core`)
- **Layer 1 & 2:** Ethernet II, IEEE 802.3/802.2 LLC/SNAP (BPDU/CDP/DTP), Cisco HDLC, CAM table learning & 300s MAC aging, **IEEE 802.1Q** trunks & sub-interfaces (Router-on-a-Stick), **DTP**, **802.1D STP** convergence & blocking, **Port Security** (`maximum`, `mac-address sticky` / static, `protect`/`restrict`/`shutdown` → `err-disabled`), **CDP**.
- **Layer 3 & Routing:** **ARP** (with cold-ARP packet queueing & multi-hop retry), **IPv4** strict validation, duplicate-IP check, **ICMP** (`Echo Request/Reply`, `TTL Exceeded`, `Destination Unreachable`, Admin Prohibited on ACL deny), Connected/Static Routes with Administrative Distance failover, **RIPv2**, and **Single-Area OSPF** (cost & priority).
- **Security & Address Translation:** **Standard & Extended IPv4 ACLs** (numbered & named, ingress/egress interface binding, per-entry hit counters, OSI drop inspection) and **Static NAT & PAT Overload** (`ip nat inside` / `outside`, `ip nat inside source static`, `ip nat inside source list ... interface ... overload`) with live Router `NAT` table.
- **Layer 4–7 & Services:** **DHCP** pools + **DHCP Relay** (`ip helper-address`), **DNS** (`A` & `CNAME` records, loop guard), **TCP & HTTP** (`Server-PT` web pages + reactive PC `Web Browser`), **Telnet** (`port 23`), and **SSHv2** (`port 22`, local users, RSA key-size gating, `transport input ssh`).

### 3. Touch-Optimized Cisco IOS CLI & PC Desktop
- **IOS CLI (`cli_framework` + `vendor_cisco`):** User EXEC (`>`), Privileged EXEC (`#`), Global Config (`(config)#`), Interface, Sub-interface, VLAN, DHCP Pool, Router RIP/OSPF, Named/Standard/Extended ACL, and Line (`con 0`, `vty 0 4`) modes with shortest-prefix matching, `?` help, `Tab` completion, `^` error carets, `no`/`do` prefixes, `banner motd ^C`, universal `| include` / `exclude` / `begin` / `section` output pipes, multi-line paste, console password lock, and accessory bar (`Tab`, `?`, `/`, `↑`, `↓`, `Ctrl+C`, `Ctrl+Z`).
- **Quick Config & Live Tables:** Every GUI Quick Config change dispatches real IOS commands; role-tailored `Live Tables` sheets inspect `Routing`, `ARP`, `MAC Table`, `STP`, `VLANs`, `CDP`, `NAT`, and `OSPF` state.
- **PC Desktop (5 Applets):** `IP Configuration` (Static / DHCP), `Command Prompt` (`ping`, `tracert`, `ipconfig`, `arp`, `nslookup`, `telnet`, `ssh`), `Web Browser`, `Telnet / SSH Client`, and `Terminal` (RS-232 serial console with baud/data/parity/stop/flow parameters + Console0 lock enforcement).

### 4. Simulation Mode, PDU Inspector & Bundled Labs
- **Simulation Controls:** `Back`, `Play/Pause`, `Step Forward`, `Reset`, adjustable speed (`0.5×`–`4×`), `Constant Delay` deterministic vs. jitter toggle, protocol filter chips, 1,000-event ring-buffered **Event List**, **Scenario PDU Dock**, and **Complex PDU Creator** (`ICMP`/`TCP`/`UDP`/`DNS`/`HTTP`, custom ports, custom IP targets, one-shot & periodic).
- **3-Tab PDU Inspector:** `OSI Model` (`In Layers` / `Out Layers` + `<< Prev` / `Next >>` layer explanations + **Challenge Me** quiz) alongside decoded `Inbound PDU` & `Outbound PDU` headers.
- **7 Starter Labs & `.apt.json` Storage:** Includes `01_basic_lan` through `07_port_security_and_ssh`, human-readable JSON import/export via Android SAF + share sheet, background autosave/restore, and dirty-lab confirmation guards (`New Lab`, `Starter Labs`, `Open .apt.json`).

---

## Architecture (`4`-Package Dart / Flutter Workspace)

```text
android-packet-tracer/
 ├── packages/sim_core/           # Pure Dart DES engine, PDUs, L1-L7 modules, ACL/NAT, .apt.json serializer
 ├── packages/cli_framework/      # Pure Dart vendor-neutral CommandTree, TerminalSession & VendorPlugin API
 ├── packages/vendor_cisco/       # Pure Dart Cisco hardware catalog, IOS dialects, Host CLI & running-config
 ├── apps/android_packet_tracer/  # Flutter Material 3 Android app, interactive Canvas, sheets & starter labs
 ├── docs/                        # Verification reports, RE notes, demo script, screenshots
 └── tool/                        # Workspace check runner, lab & adaptive launcher-icon generators
```

All simulation modules inside `sim_core` depend solely on pure Dart + `collection` (zero Flutter or Android imports) and are decoupled from CLI parsing via `VendorPlugin`, allowing future vendor dialects (`MikroTik`, `Juniper`, `Arista`, `Huawei`) to reuse the exact same L1–L7 forwarding engine.

---

## Limitations & Known Constraints

To stay transparent for grading, testing, and future contributors:

### Clean-Room & Feature Non-Goals (Intentional Course Scope)
- **No `.pkt` / `.pka` / `.pkz` support:** Proprietary encrypted Cisco archives are not supported. Topologies save and share using the open human-readable `.apt.json` (`Schema v1`) format.
- **No Cisco IOS firmware or NetAcad login:** Runs a from-scratch clean-room behavioral simulator with zero network access (`0` `INTERNET` permission).
- **Logical Workspace only:** Does not include Physical View (City/Building/Wiring Closet/3D Rack), Multiuser P2P sockets, or Activity Wizard auto-grading.
- **IPv4-only stack:** IPv6 addressing, SLAAC/ICMPv6 ND, OSPFv3, and RIPng are not implemented yet.
- **Protocols out of scope:** BGP, EIGRP, multi-area OSPF (DR/BDR election & multi-hop LSA MaxAge withdrawal), RSTP/MSTP/per-VLAN PVST+ bridge roots, VTP, EtherChannel (`LACP`/`PAgP`), LLDP, HSRP/VRRP, SPAN, PPP CHAP/PAP, Frame Relay, MPLS, IPsec/VPN, Wireless/WLC/5G, VoIP/SCCP, FTP/TFTP/SMTP/POP3, NAT pools (`ip nat pool`), Industrial OT (`Modbus`/`Profinet`), and IoT MCUs/SBCs.

### Simulation Fidelity & Edge-Case Caveats
- **Simulated SSHv2 & RSA crypto:** `crypto key generate rsa` records key modulus length (`>= 768` bits for SSHv2) and enforces local credentials + `transport input ssh` in simulation without running real TLS/SSH sockets or asymmetric byte encryption.
- **ACL line deletion granularity:** Removing an individual sequence line inside a numbered/named ACL requires clearing and re-entering the ACL block (`no access-list <n>` / `no ip access-list ...`).
- **Complex HTTP PDU target port:** Simulated HTTP server listens on port `80`; sending Complex HTTP PDUs to non-`80` destination ports accurately triggers TCP `RST` / tests ACLs rather than spawning arbitrary HTTP listener ports.
- **STP host silence & single instance:** End hosts (`PC`, `Server`) correctly ignore switch STP/DTP/CDP control frames; switching runs a single 802.1D STP spanning instance globally.
- **Periodic PDU cold restore:** Saved periodic Complex PDUs preserve their interval and metadata across `.apt.json` save/load cleanly (interrupted `inProgress` status restores as ready/non-spinning `failed`), and require tapping `Fire` in `Scenario PDUs` to re-arm periodic timers after reload.

### Scale, Hardware & UI Notes
- **Classroom Scale & Ring Buffer:** Designed and benchmarked for **5–50 device** labs (`< 500 ms` 50-node OSPF+STP+ICMP stress run); Simulation Mode caps history at a `1,000`-event FIFO ring buffer.
- **Device Testing Coverage:** Android E2E (online + Airplane Mode), 1,000-event `adb monkey`, and R8 cold-launch verification ran on `Android Emulator x86_64` (`Medium_Phone_API_36.1`, Android API 36). Split `arm64-v8a` / `armeabi-v7a` release APKs passed `aapt2`, `apksigner`, and static `rea` audits, **but have not yet been smoke-tested on a physical ARM handset**.
- **Minor UI Polish Deferred (`v1.2+`):** Under extreme `2.0×` system font scaling on narrow `360dp` portrait screens, VLAN Database chip rows wrap tightly without overflow; unwrapped CLI scrollback (`Wrap: Off`) renders eager `Column` rows bounded by the 2,000-line buffer cap.

---

## Build, Test & Verification

### Prerequisites
- Dart SDK `^3.12.0` & Flutter SDK (`3.41+` / workspace pub resolution enabled)
- Android SDK (`minSdk 26`, `targetSdk 35`, `compileSdk 36`) for APK builds

### Run Full Analyzer & All Tests
```powershell
dart pub get
dart run tool/check.dart
```
Verified output on `v1.1.0-beta+2`:
- `packages/sim_core`: `56 / 56` PASS (`0` analyzer issues)
- `packages/cli_framework`: `4 / 4` PASS (`0` analyzer issues)
- `packages/vendor_cisco`: `39 / 39` PASS (`0` analyzer issues)
- `apps/android_packet_tracer`: `75 / 75` PASS (`0` analyzer issues)
- **Total: `174 / 174 PASS`**

### Build Release APKs (R8 Shrunk)
```powershell
cd apps/android_packet_tracer
flutter build apk --release --split-per-abi
flutter build apk --release
```
Observed rebuilt artifacts (`bbcd808`):
- `app-arm64-v8a-release.apk`: `19,310,962` bytes (`18.42 MiB`)
- `app-armeabi-v7a-release.apk`: `16,805,508` bytes (`16.03 MiB`)
- `app-x86_64-release.apk`: `20,768,785` bytes (`19.81 MiB`)
- `app-release.apk` (universal): `55,519,681` bytes (`52.95 MiB`)

---

## Documentation Index

- **[SQA Verification & Release Sign-Off Report](docs/05-sqa-verification-report.md)** — Full test inventory, R8 metrics, APK SHA-256 hashes, Airplane Mode E2E, Monkey results, and live REA Evidence IDs (`ev_856a99...` / `ev_118aea...`, `0` exposures).
- **[5-Minute Live Classroom Demo Script](docs/DEMO_SCRIPT.md)** — Offline presentation walkthrough.
- **[Reverse-Engineering & Design Archive](docs/01-reverse-engineering-findings.md)** — Historical RE baseline (`docs/01`, `docs/02`, `docs/03`) and milestone plans (`docs/superpowers/`).

---

## Legal & Clean-Room Notice

This project is an **independent educational reimplementation** for Computer Networking coursework and is **not affiliated with, endorsed by, or derived from Cisco Systems, Inc.** All protocol state machines, CLI parsers, starter labs, adaptive icons, and Flutter UI views are implemented cleanly from scratch using public RFCs, public CLI references, and behavioral specifications. No proprietary Cisco IOS images, binaries, `.pkt` codecs, or copyrighted icons are included.
