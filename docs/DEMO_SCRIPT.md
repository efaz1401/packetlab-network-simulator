# Android Packet Tracer Beta (`v1.0.0-beta`) — 5-Minute Live Classroom Demo Script

Use this script to present **Android Packet Tracer Beta** live on an Android phone (mirrored to the projector via scrcpy/USB or HDMI) in **under 5 minutes**, completely offline (airplane mode recommended to prove zero cloud dependency).

---

## Pre-Demo Checklist (30 seconds before presenting)
1. Install `app-release.apk` (`apps/android_packet_tracer/build/app/outputs/flutter-apk/app-release.apk`) onto the demo Android device.
2. Optionally turn on **Airplane Mode** — the app requests zero `INTERNET` permissions and simulates 100% locally on the phone.
3. Open **Android Packet Tracer Beta** to a clean canvas.

---

## Minute 0:00 – 1:00 | Live Build & Realistic Link Lights (L1/L2)
1. Tap **+ Devices** to open the bottom sheet drawer. Show the search filter (`2960`, `1941`, `PC`) and tap **Cisco 1941**, **Catalyst 2960**, and **2× PC** to drop them onto the canvas.
2. Drag devices into a clean triangle, toggle **Port Labels** on the top bar, and wire them using **Auto-Connect** (tap a device → **Connect** → pick port).
3. Point out the realistic **link-status lights**:
   - **Red** on Router `GigabitEthernet0/0` (administratively shutdown by default, just like real Cisco IOS).
   - **Amber** on Switch ports while 802.1D Spanning Tree transitions through Listening/Learning (`15s + 15s`).
   - Tap **+30s** (Fast Forward Time) on the bottom bar and watch the switch lights turn **Green**.

---

## Minute 1:00 – 2:15 | Touch-Optimized Cisco IOS CLI & Live GUI-to-CLI Sync
1. Tap **Cisco 1941** → **CLI** to open the dark monospace terminal.
2. Demonstrate mobile ergonomics on the **accessory bar**:
   - Tap `en`, `conf t`, type `int g0/0` → tap **Tab** to expand `interface GigabitEthernet0/0`, type `ip ?` to show context help.
   - Tap **Paste** and paste a multi-line config block (`ip address 192.168.1.1 255.255.255.0`, `no shutdown`, `end`, `wr`).
   - Watch the Router link light flip from **Red → Green** immediately.
3. Close CLI, tap the Router → **Config**, change the Hostname in the GUI, and point to the bottom **"Equivalent IOS Commands"** box proving every GUI edit routes through the real CLI engine.

---

## Minute 2:15 – 3:30 | Simulation Mode, Animated PDUs & Interactive OSI Quiz
1. Switch the bottom segmented toggle from **Realtime → Simulation**.
2. Tap **Simple PDU**, then tap **PC0 → PC1**.
3. Tap **Step Forward** (or **Play** with the speed slider) to watch the color-coded packet envelopes animate across the cables.
4. Tap an animated envelope (or **Events** → tap an ARP/ICMP event) to open the **3-tab PDU Inspector**:
   - **OSI Model** tab (`In Layers` / `Out Layers` with `<< Prev Layer` / `Next Layer >>`).
   - **Inbound PDU** / **Outbound PDU** decoded headers (Ethernet II, ARP, IPv4, ICMP).
   - Toggle **Challenge Me** and answer an interactive OSI encapsulation/forwarding question live!

---

## Minute 3:30 – 4:30 | Bundled Starter Labs (Router-on-a-Stick, OSPF + DHCP, STP + Web/DNS)
1. Tap the top-right overflow menu (`⋮`) → **Starter Labs**.
2. Load **03 — Router-on-a-Stick Inter-VLAN Routing** (or **04 — OSPF Area 0 & Router DHCP**):
   - Show the collapsible **Lab Instructions** banner and movable yellow subnet notes on the canvas.
   - Tap **+30s** twice, open **R0 → Tables**, and show the live **OSPF Neighbors (`FULL/  -`)** and color-coded **Routing Table (`C`/`S`/`R`/`O`)**.
   - Open **PC-DHCP → Desktop → Command Prompt**, run `ipconfig /renew` (real 4-way DHCP DORA), then `ping 192.168.20.10`.
3. Optionally load **05 — Redundant STP Loop + DNS & Web Server**, press **+30s** twice to show one redundant link turning **Amber (`Altn BLK`)**, and open **PC0 → Desktop → Web Browser** to load `http://web.lab.local/index.html` from **Server**.

---

## Minute 4:30 – 5:00 | Save/Share `.apt.json` & Multi-Vendor Plugin Pitch
1. Tap `⋮` → **Share .apt.json** to demonstrate exporting/sharing an open human-readable lab file with classmates or the instructor (plus automatic background autosave/restore).
2. Tap `⋮` → **About** to show the clean-room educational notice and highlight the software architecture:
   - Strict 4-layer Dart/Flutter monorepo (`sim_core` → `cli_framework` → `vendor_cisco` → `android_packet_tracer`).
   - Vendor-neutral discrete-event packet engine (`Ethernet II`, `HDLC`, `ARP`, `IPv4`, `ICMP`, `802.1Q`, `DTP`, `STP`, `CDP`, `DHCP/Relay`, `DNS`, `TCP/HTTP`, `Telnet`, `RIPv2`, `OSPF`) behind a `VendorPlugin` interface — ready to plug in MikroTik RouterOS, Juniper Junos, Arista EOS, or Huawei VRP without touching a single line of the packet engine.
