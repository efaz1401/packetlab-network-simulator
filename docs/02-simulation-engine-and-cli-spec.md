# 02 — Clean-Room Simulation Engine & Cisco IOS CLI Specification

This document translates the observed behavioral models of Cisco Packet Tracer 9.0.1 into a **clean-room, vendor-neutral engineering specification** that can be implemented directly in Kotlin (or any strongly typed language) for **Android Packet Tracer Beta**.

---

## 1. Discrete-Event Simulation Core

A network simulator does **not** run real OS network stacks or background threads per device. It runs a deterministic **Discrete-Event Simulation (DES)** driven by a single priority queue ordered by virtual timestamp (`simTimeMs`).

### 1.1 Core Data Structures
```text
SimulationEngine
 ├── clockMs: Long                       // Virtual time in milliseconds
 ├── mode: REALTIME | SIMULATION
 ├── constantDelay: Boolean              // If true, fixed 1 ms per hop (matches PT)
 ├── eventQueue: PriorityQueue<SimEvent> // Min-heap ordered by (timestampMs, seqId)
 ├── historyLog: List<FrameEvent>        // Captured events for Event List & Back-stepping
 ├── activeTimers: Map<TimerId, SimTimer>// Protocol timers (STP Hello, RIP 30s, OSPF 10s, ARP timeout)
 └── activeFilters: Set<ProtocolType>    // UI visibility filter only (filtered PDUs still execute!)
```

### 1.2 Realtime Mode vs. Simulation Mode
- **Realtime Mode:** A coroutine ticker advances `clockMs` smoothly in wall-clock time (e.g., 20–50 ms ticks), draining all `SimEvent`s with `timestampMs <= clockMs`.
  - **Fast Forward Time (+30s):** Advances `clockMs += 30_000` and synchronously executes all queued timer/packet events up to that timestamp (instantly converging STP, OSPF, DHCP, etc.).
  - **Power Cycle Devices:** Clears volatile state (RAM `runningConfig`, ARP tables, MAC CAM tables, routing tables, event queue), reloads `startupConfig` from NVRAM, and restarts device boot timers.
- **Simulation Mode:** Wall-clock ticking pauses.
  - **Capture / Forward (Single Step):** Advances `clockMs` directly to the **next visible event's timestamp**, executes the event batch at that timestamp, records each `FrameInstance`, and triggers hop-by-hop canvas envelope animation.
  - **Auto Capture / Play:** Repeats Capture/Forward on an adjustable animation speed slider.
  - **Back:** Steps the playback cursor backward through `historyLog` to inspect earlier states.
  - **Reset Simulation:** Clears `historyLog` and resets relative simulation time to `0.000s` (also automatically triggered when topology or global config changes).
  - **Critical Rule (Observed in PT):** Hiding a protocol in Event List Filters hides it from UI stepping/display, **but the packet still executes in the network** so routing/ARP/STP never break.

### 1.3 FrameInstance & OSI PDU Inspector Model
Every hop records an immutable `FrameEvent` snapshot for the **PDU Information** sheet:
- `eventId`, `timestampMs`, `protocolType` (`ARP`, `ICMP`, `STP`, `RIP`, `OSPF`, `DHCP`, `DNS`, `HTTP`, `TCP`, `UDP`), `colorHex`
- `lastDeviceId`, `atDeviceId`, `ingressPortId`, `egressPortIds`
- `inboundPdu: PduPacket?` (null if originated on this device)
- `outboundPdu: PduPacket?` (null if accepted/dropped on this device)
- `inLayers: List<OsiLayerStep>` (Layer 1 → Layer 7, displayed bottom-up)
- `outLayers: List<OsiLayerStep>` (Layer 7 → Layer 1, displayed top-down)
- Each `OsiLayerStep` stores: `layerNumber (1..7)`, `summaryTitle`, `explanationLines: List<String>`, and `action: OsiAction` (`ENCAPSULATE`, `DECAPSULATE`, `TRANSFER`, `ACCEPT`, `QUEUE`, `DROP`, `TRANSMIT`) — enabling the optional **Challenge Me** quiz feature cleanly!

---

## 2. Physical Layer, Cables & Link Lights

### 2.1 Cable Compatibility Matrix (Observed)

| Cable Type | Valid Port Pairs | Notes |
| :--- | :--- | :--- |
| **Auto-Choose** | Any compatible pair | Automatically picks Straight-Through, Cross-Over, Fiber, or Serial DCE based on device layers & port types |
| **Copper Straight-Through** | Different OSI layers (PC↔Switch, Switch↔Router, Hub↔Router) | 10/100/1000BASE-T RJ-45 ports; modern Auto-MDIX switches (e.g., 2960 with `mdix auto`) also tolerate cross-over |
| **Copper Cross-Over** | Same OSI layer (Switch↔Switch, Router↔Router, PC↔PC, PC↔Router) | 10/100/1000BASE-T RJ-45 ports |
| **Console** | PC `RS-232` ↔ Router/Switch `Console` | Enables Terminal session; checks matching baud/data/parity/stop bits |
| **Fiber (SM / MM)** | Optical SFP / Fiber ports | 100BASE-FX / 1000BASE-SX/LX (v1.0 stretch) |
| **Serial DCE / DTE** | Router `Serial` ↔ Router `Serial` | First clicked port gets DCE (clock icon) when choosing Serial DCE; requires `clock rate` on DCE side to bring line protocol `up` |

### 2.2 Link Light Status Indicators (Observed)
Every cable endpoint renders one of 5 visual indicators:
1. **Green Up Triangle:** Physical layer & link status `up` (blinks during active traffic).
2. **Red Down Triangle:** Physical link `down` or interface `administratively down` (`shutdown`).
3. **Amber Circle:** Switch port in **STP Blocking / Listening / Learning** state (drops user frames, only processes BPDUs).
4. **Black Circle:** Console cable properly attached.

### 2.3 Device Defaults (Authentic Cisco Behavior)
- **Routers (e.g., 1941 / 2911):** All interfaces default to `shutdown` (`administratively down / down`).
- **Switches (e.g., 2960-24TT):** All switchports default to `no shutdown`, `switchport mode access`, `VLAN 1`, STP enabled (`pvst`).
- **PCs / Servers:** Single `FastEthernet0` port, link `up`, auto-generated unique MAC (`0030.xxxx.xxxx`), Static IP empty (`0.0.0.0`) or DHCP.

---

## 3. OSI Layer 1–7 Protocol Behavioral Specs

### 3.1 Exact Protocol Time Constants (Observed from PT 9.0.1)

| Protocol / Subsystem | Timer Name | Value |
| :--- | :--- | :--- |
| **Ethernet Switch** | MAC (CAM) Table Entry Timeout | `300 s` (5 min) |
| **ARP** | ARP Request Retry Timeout | `2 s` |
| **ARP** | ARP Cache Entry Timeout | `14,400 s` (4 hr) |
| **ICMP** | Processing / Base Delay | `1 ms` |
| **STP (802.1D / PVST)** | Hello / Forward Delay / Max Age | `2 s` / `15 s` / `20 s` (30 s Listening+Learning) |
| **RIP / RIPv2** | Update / Timeout / Hold-down / Flush | `30 s` / `180 s` / `180 s` / `240 s` |
| **OSPF** | Hello / Dead Interval | `10 s` / `40 s` |
| **OSPF** | SPF Delay / SPF Hold Time | `5 s` / `10 s` |
| **DHCP** | Client Request Timeout / Discovery Timeout | `5 s` / `55 s` |
| **DNS** | Query Timeout | `3 s` |
| **CDP** | Update Interval / Hold-down Timer | `60 s` / `180 s` |
| **TCP** | Initial RTO / Connection Timeout | `300 ms` / `60 s` |
| **NAT** | ICMP / UDP / TCP Translation Timeout | `60 s` / `300 s` / `86,400 s` |

### 3.2 Core Forwarding Algorithms (Clean-Room Pipeline)

#### Layer 1 (Hub / Repeater)
- On frame arrival on port $p$: flood unaltered signal out all other active ports $q \neq p$. (Track collision if half-duplex simultaneous transmit.)

#### Layer 2 (Ethernet Switch + 802.1Q VLANs + STP)
1. **Drop checks:** Drop if port is down, port is in STP Blocking/Listening (unless BPDU), or frame's VLAN is not configured / not allowed on trunk.
2. **VLAN Tag resolution:**
   - Access port → tag internally with port's `accessVlan`.
   - Trunk port → read 802.1Q tag (or `nativeVlan` if untagged).
3. **MAC Learning:** Record `(vlanId, srcMac) → ingressPort` with 300s TTL (if port is in Learning/Forwarding state).
4. **Local delivery:** If `dstMac` is the switch's own SVI MAC (`interface vlan X`), pass up to Layer 3.
5. **Forwarding decision (per-VLAN CAM table):**
   - **Broadcast (`FF:FF:FF:FF:FF:FF`) or Unknown Unicast:** Flood to all other Forwarding ports carrying `vlanId`.
   - **Known Unicast:** Send only to matched egress port (drop if egress == ingress).
6. **Egress tagging:** Strip 802.1Q tag on access ports and on trunk native VLAN; insert/preserve 802.1Q tag on tagged trunk VLANs.

#### Layer 2.5 — ARP (`ArpProcess`)
- Before transmitting an IPv4 packet out an Ethernet interface toward `nextHopIp`:
  1. Look up `nextHopIp` in the interface's ARP cache.
  2. **Hit:** Encapsulate in Ethernet II frame (`dstMac = cachedMac`, `etherType = 0x0800`) and transmit.
  3. **Miss:** Buffer the IP packet (up to timeout `2 s`), broadcast an ARP Request (`Who has nextHopIp? Tell srcIp`), and send the buffered packet once the ARP Reply arrives. (On first ping in a cold lab, ICMP #1 often times out waiting for ARP — authentic Cisco behavior!)

#### Layer 3 — IPv4 Forwarding & ICMP (`RoutingProcess`, `IcmpProcess`)
- **Fields actively simulated (matches PT model):** `srcIp`, `dstIp`, `ttl` (default 128 on PC, 255 on Cisco IOS), `protocol` (`1=ICMP`, `6=TCP`, `17=UDP`, `89=OSPF`), `dscp/tos`, `headerLength`, `totalLength`.
- **On receiving IPv4 packet:**
  1. If `dstIp` matches any local active interface (or broadcast): deliver to Layer 4 / ICMP (`Echo Request` → generate `Echo Reply`; `Echo Reply` → notify `PingProcess` with RTT).
  2. Else if device is a **Host (non-routing)**: drop.
  3. Else if device is a **Router / L3 Switch (`ip routing`)**:
     - Decrement `ttl`. If `ttl == 0`: drop and send **ICMP Time Exceeded (Type 11, Code 0)** back to `srcIp` (this makes `tracert` / `traceroute` work automatically!).
     - Perform **Longest-Prefix Match (LPM)** in the Routing Information Base (RIB), ordered by:
       1. Longest subnet mask prefix length (`/32` down to `/0`).
       2. Lowest **Administrative Distance (AD)**: Connected (`0`) < Static (`1`) < EIGRP (`90`) < OSPF (`110`) < RIP (`120`).
       3. Lowest protocol metric (hop count / cost).
     - If no route found: drop and send **ICMP Destination Host/Net Unreachable (Type 3)** back to `srcIp`.
     - Resolve `nextHopIp` (directly `dstIp` for Connected routes, or gateway IP for Static/Dynamic routes) via ARP and transmit out egress interface.

#### Dynamic Routing Protocols (Beta v0.5+)
- **RIPv2:** Distance-vector (`UDP/520`, multicast `224.0.0.9`), max hop count `15` (`16` = infinity), split horizon with poison reverse, `no auto-summary` classless support, 30s periodic updates + triggered updates.
- **OSPF (Single Area 0 first, Multi-Area stretch):** Link-state (`IP proto 89`, multicast `224.0.0.5`), Hello/Dead neighbor state machine (`Down → Init → 2-Way → ExStart → Exchange → Loading → Full`), LSDB flooding, Dijkstra Shortest Path First (SPF) using cost `10^8 / bandwidthBps`.

#### Layer 4–7 Core Services (MVP / Beta)
- **DHCP (`UDP 67/68`):** Full 4-way **DORA** (`Discover → Offer → Request → Ack`) running on either a Cisco Router (`ip dhcp pool`) or Server-PT, supporting excluded addresses, default-router, DNS server, and subnet mask.
- **DNS (`UDP 53`):** `A` and `CNAME` record resolution on Server-PT, supporting PC `nslookup` and Web Browser domain lookups.
- **HTTP (`TCP 80`):** Simplified TCP 3-way handshake (`SYN → SYN-ACK → ACK`) + `HTTP GET` returning configurable HTML text rendered in PC Web Browser.
- **Router-on-a-Stick (802.1Q Sub-interfaces):** `interface g0/0.10` + `encapsulation dot1Q 10` + `ip address ...` — essential for almost every university networking lab!

---

## 4. Cisco IOS CLI Grammar & Mode State Machine

### 4.1 Parser Requirements (What Makes It *Feel* Like Real Cisco IOS)
Every networking teacher and student notices these immediately:
1. **Unambiguous Shortest-Prefix Matching:** `en` → `enable`, `conf t` → `configure terminal`, `int g0/0` → `interface GigabitEthernet0/0`, `sh ip int br` → `show ip interface brief`, `wr` → `write memory`.
2. **Authentic Error Messages:**
   - Unrecognized token: `% Invalid input detected at '^' marker.` (with `^` aligned under the exact bad token!)
   - Ambiguous prefix (e.g., `sh i`): `% Ambiguous command: "sh i"`
   - Incomplete command: `% Incomplete command.`
3. **Contextual `?` Help & `Tab` Auto-Completion:** Typing `show ?` or `sh?` lists valid next tokens and one-line descriptions without pressing Enter; `Tab` completes unambiguous tokens.
4. **`no` Form Negation:** Every config command registers its inverse (`no shutdown`, `no ip address`, `no ip route ...`, `no vlan 10`).
5. **`do <exec-cmd>` Support:** Run `show` / `ping` commands directly from any `(config*)#` mode (e.g., `do sh ip int br`, `do wr`).
6. **Command History & Shortcuts:** `Up`/`Down` arrow history, `Ctrl+C` / `Ctrl+Z` / `end` to jump back to Privileged EXEC (`#`), `exit` to step up one mode.
7. **Live Console Syslogs:** Emit `%LINK-5-CHANGED`, `%LINEPROTO-5-UPDOWN`, `%SYS-5-CONFIG_I`, `%OSPF-5-ADJCHG`.
8. **`running-config` vs `startup-config`:** Config edits modify RAM (`running-config`); `copy running-config startup-config` (or `wr`) persists to NVRAM (`startup-config`) so Power Cycle preserves them!

### 4.2 Mode Hierarchy & Prompts

| Mode | Prompt | Entry Command | Exit |
| :--- | :--- | :--- | :--- |
| **User EXEC** | `<host>>` | Initial login / `disable` | `logout` |
| **Privileged EXEC** | `<host>#` | `enable` | `disable` / `exit` |
| **Global Config** | `<host>(config)#` | `configure terminal` | `exit` / `end` / `Ctrl+Z` |
| **Interface Config** | `<host>(config-if)#` | `interface <type><slot/port>` | `exit` → Global |
| **Sub-Interface Config** | `<host>(config-subif)#` | `interface <type><slot/port>.<id>` | `exit` → Global |
| **VLAN Config** | `<host>(config-vlan)#` | `vlan <1-1005>` | `exit` → Global |
| **Router Protocol Config** | `<host>(config-router)#` | `router rip` / `router ospf <pid>` | `exit` → Global |
| **DHCP Pool Config** | `<host>(dhcp-config)#` | `ip dhcp pool <name>` | `exit` → Global |
| **Line Config** | `<host>(config-line)#` | `line console 0` / `line vty 0 4` | `exit` → Global |

### 4.3 Priority Cisco IOS Command Set (Mapped Directly to Course Labs)

- **User / Privileged EXEC:** `enable`, `disable`, `ping <ip>`, `traceroute <ip>`, `show running-config`, `show startup-config`, `show version`, `show ip interface brief`, `show interfaces [id]`, `show ip route`, `show arp`, `show mac address-table`, `show vlan brief`, `show interfaces trunk`, `show spanning-tree`, `show ip protocols`, `show ip ospf neighbor`, `show ip dhcp binding`, `show cdp neighbors`, `copy running-config startup-config` (`wr`), `erase startup-config`, `reload`, `clear mac address-table`, `clear arp-cache`.
- **Global Config:** `hostname <name>`, `enable secret <pw>`, `banner motd <delim><msg><delim>`, `ip route <net> <mask> <next-hop | exit-if> [ad]`, `ip default-gateway <ip>` (switches), `ip routing` (L3 switches), `ip dhcp excluded-address <low> [high]`, `ip dhcp pool <name>`, `vlan <id>`, `router rip`, `router ospf <pid>`, `access-list <1-99> permit|deny ...` (v1.0 stretch), `ip nat inside source ...` (v1.0 stretch).
- **Router Interface / Sub-Interface:** `ip address <ip> <mask>`, `ip address dhcp`, `shutdown` / `no shutdown`, `description <text>`, `clock rate <bps>` (Serial DCE), `encapsulation dot1Q <vlan-id> [native]` (sub-interfaces), `ip helper-address <ip>`, `ip ospf priority <n>`, `ip nat inside|outside`.
- **Switch Interface:** `switchport mode access|trunk`, `switchport access vlan <id>`, `switchport trunk allowed vlan <list>`, `switchport trunk native vlan <id>`, `spanning-tree portfast`, `shutdown` / `no shutdown`, `description <text>`.
- **Router RIP / OSPF:** `version 2`, `network <net> [wildcard area <id>]`, `no auto-summary`, `passive-interface <if>`, `default-information originate`, `router-id <ip>`.
- **DHCP Pool:** `network <net> <mask>`, `default-router <ip>`, `dns-server <ip>`.
- **PC Command Prompt (`HostCli`):** `help` / `?`, `ipconfig [/all | /release | /renew]`, `ping <ip|host>`, `tracert <ip|host>`, `arp -a`, `nslookup <host>`, `telnet <ip>` (stretch).

---

## 5. Open Portable Save Format (`.apt.json`)

Instead of trying to read/write Cisco's encrypted `.pkt` format, **Android Packet Tracer Beta** uses a clean, versioned JSON format (`.apt.json`) that students can export, share via WhatsApp/Telegram/Classroom, or open directly on any Android device:

```json
{
  "format": "android-packet-tracer",
  "schemaVersion": 1,
  "metadata": {
    "title": "Lab 03 - Inter-VLAN Routing",
    "createdAt": "2026-12-01T12:00:00Z",
    "vendorCatalogVersion": "cisco-v1"
  },
  "devices": [
    {
      "id": "dev-r1",
      "vendor": "cisco",
      "model": "1941",
      "displayName": "Router0",
      "x": 400.0,
      "y": 300.0,
      "poweredOn": true,
      "modules": ["HWIC-2T"],
      "startupConfig": ["hostname R1", "interface GigabitEthernet0/0", " ip address 192.168.1.1 255.255.255.0", " no shutdown"],
      "runningConfig": ["..."]
    }
  ],
  "links": [
    {
      "id": "lnk-1",
      "cableType": "COPPER_STRAIGHT_THROUGH",
      "endpointA": { "deviceId": "dev-r1", "portName": "GigabitEthernet0/0" },
      "endpointB": { "deviceId": "dev-sw1", "portName": "FastEthernet0/1" }
    }
  ],
  "annotations": [],
  "scenarios": [
    {
      "name": "Scenario 0",
      "pdus": [
        { "sourceDeviceId": "dev-pc0", "destDeviceId": "dev-r1", "type": "ICMP", "color": "#4CAF50" }
      ]
    }
  ]
}
```
