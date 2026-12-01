# 03 — Android Packet Tracer Beta: Architecture, Multi-Vendor Design & Build Roadmap

This document is the practical **"what to build and how to build it"** guide for **Android Packet Tracer Beta**, translating the reverse-engineered Packet Tracer 9.0.1 specification into a clean, realistic Android engineering plan.

---

## 1. Scope Triage: What to Build vs. What to Cut

Desktop Packet Tracer 9.0.1 has **375 classes**, **58 event filters**, **38 router/switch CLI modes**, and **23 PC desktop utilities**. Trying to clone all of it guarantees an unfinished project. Instead, slice into **four vertical milestones** where every milestone is a working, demoable Android APK:

| Tier | Target Scope | What a Student / Teacher Can Actually Do |
| :--- | :--- | :--- |
| **Milestone 1 — Core MVP (`v0.1`)** | Touch canvas, `PC-PT`, `2960` Switch, `1941` Router; Copper Straight/Cross-Over/Auto cables; Link lights; Ethernet + CAM learning + ARP + IPv4 + Static Routes + ICMP; Core Cisco IOS CLI (`en`, `conf t`, `int`, `ip add`, `no shut`, `ip route`, `sh ip int br`, `sh ip route`, `sh run`); PC IP Config + Command Prompt (`ping`, `tracert`, `ipconfig`, `arp -a`). | Build multi-subnet LANs across multiple routers & switches, configure them in real Cisco IOS CLI, verify connectivity with `ping` / `tracert`, and save/load `.apt.json` labs. |
| **Milestone 2 — Visual Simulation (`v0.5`)** | **Simulation Mode** (`Play`, `Pause`, `Step Forward`, `Step Back`, `Reset`, `Fast Forward +30s`), animated packet envelopes traveling over links, **Event List** with protocol filter chips, **Simple PDU** quick-ping tool, and **PDU Information Sheet** (`OSI Model` In/Out Layers + `Inbound/Outbound Header Details`). | Visually step through ARP + ICMP packets hop-by-hop and explain Layer 1/2/3 encapsulation live during your final project presentation! |
| **Milestone 3 — Full Course Labs (`v1.0 Beta`)** | **802.1Q VLANs & Trunks** + **Router-on-a-Stick** sub-interfaces (`g0/0.10`), **STP (PVST)** with Amber blocking lights + convergence, **Dynamic Routing** (**RIPv2** & single-area **OSPF**), **DHCP Server** (Router pool + `Server-PT`), **DNS + HTTP** (`Server-PT` + PC Web Browser), Serial WAN links (`WIC-2T` + `clock rate`), and pre-bundled **Starter Lab Templates**. | Run 90%+ of a standard university Computer Networking / CCNA 1–2 curriculum entirely offline on Android! |
| **Milestone 4 — Multi-Vendor (`v2.0` Future)** | Plug-in `VendorPlugin` architecture adding MikroTik RouterOS, Juniper Junos, Arista EOS, or Huawei VRP dialects on top of the exact same simulation engine. | Mix Cisco + MikroTik/Juniper routers in the same topology without rewriting a single line of Layer 1–7 packet forwarding. |

### Explicit Non-Goals (Cut List for Course Project)
Do **not** waste time on these in `v1.0 Beta`:
- Encrypted `.pkt` / `.pka` file import/export (proprietary format).
- Physical View (City/Building/Wiring Closet/3D Racks) — Logical Workspace only.
- Industrial OT (Modbus, Profinet, REP, PTP), IoT MCUs/SBCs, VoIP/SCCP, 5G/Cellular, Meraki, BGP, IPsec/IKE, ASA Firewall, IPv6 (can be added later once IPv4 is rock-solid).
- Online NetAcad login or Multiuser P2P sockets — **100% offline-first** is a huge advantage for students!

---

## 2. Technology Stack Options (Pick Before Coding)

| Option | Stack | Pros | Trade-offs |
| :--- | :--- | :--- | :--- |
| **Option A (Recommended)** | **Native Android: Kotlin + Jetpack Compose + Pure Kotlin Simulation Engine** | Zero JNI/bridge overhead; Jetpack Compose `Canvas` gives silky 60fps pan/zoom/animation; pure Kotlin `sim-core` JVM module runs unit tests in milliseconds on your PC without even starting an Android emulator; native Material 3 bottom sheets & custom terminal keyboard bar; easy to inspect & grade in Android Studio. | Android-only (iOS would need KMP later — though keeping `sim-core` in pure Kotlin makes Kotlin Multiplatform trivial if desired!). |
| **Option B** | **Flutter (Dart) + Pure Dart Simulation Engine** | Cross-platform (Android + iOS + Desktop) from one codebase; great custom canvas (`CustomPainter`). | Slightly heavier custom CLI terminal keyboard & text-selection ergonomics on Android compared to native Compose; less idiomatic if your course specifically evaluates Android apps. |
| **Option C** | **Kotlin/Compose UI + Rust/C++ Engine via JNI** | Closest to desktop Packet Tracer's native C++ core; blazing speed for 500+ node topologies. | Massive build/debugging complexity (NDK, JNI bindings, serialization boundary) with zero real benefit for 5–50 node classroom topologies. |

**Recommendation:** **Option A (Kotlin + Jetpack Compose + pure Kotlin `:sim-core` module)** — fastest path to a rock-solid, testable, genuinely working Android app, and `:sim-core` stays 100% platform-independent JVM/KMP Kotlin!

---

## 3. Clean Modular & Multi-Vendor Architecture

Because you plan to support **Cisco first, and other vendors later**, separate the codebase into **4 Gradle modules** from Day 1:

```text
android-packet-tracer/
 ├── sim-core/          (Pure Kotlin — ZERO Android imports! Fast JUnit tests)
 │    ├── engine/       SimulationEngine, SimClock, EventQueue, FrameEvent, OsiLayerStep
 │    ├── model/        Topology, DeviceNode, Port, Link, CableType, LinkLightState
 │    ├── pdu/          EthernetFrame, Dot1qTag, ArpPacket, Ipv4Packet, IcmpPacket,
 │    │                 UdpDatagram, TcpSegment, RipPacket, OspfPacket, DhcpPacket, DnsPacket
 │    ├── process/      SwitchEngine (CAM + VLAN + STP), ArpProcess, RoutingTable (LPM),
 │    │                 IcmpProcess, RipProcess, OspfProcess, DhcpProcess, DnsProcess, HttpProcess
 │    └── persistence/  AptJsonSerializer (.apt.json v1 schema)
 │
 ├── cli-framework/     (Pure Kotlin — Vendor-neutral CLI engine)
 │    ├── CommandTree, CommandNode, TokenMatcher (prefix matching, ?, Tab, error caret ^)
 │    ├── TerminalSession (mode stack, prompt, history, syslog stream, output buffer)
 │    └── VendorPlugin interface:
 │         ├── vendorId: String             // e.g., "cisco"
 │         ├── deviceTemplates: List<DeviceTemplate>
 │         ├── createCliDialect(device): CliDialect
 │         └── renderRunningConfig(device): String
 │
 ├── vendor-cisco/      (Pure Kotlin — Implements VendorPlugin for Cisco IOS!)
 │    ├── catalog/      Cisco1941, Cisco2911, Catalyst2960, Catalyst3560, GenericPc, GenericServer
 │    ├── ios/          CiscoIosDialect (User/Exec/Global/If/SubIf/Vlan/Router/Dhcp/Line modes)
 │    └── serializer/   CiscoRunningConfigRenderer (`show running-config` output)
 │
 └── app/               (Android — Jetpack Compose Material 3 UI)
      ├── canvas/       Interactive pan/zoom TopologyCanvas, drag devices, cable drawing, link lights, animated PDUs
      ├── sheets/       ComponentDrawerSheet, CablePickerSheet, DeviceInspectorSheet, PduInspectorSheet
      ├── terminal/     IosTerminalScreen + Mobile Accessory Bar (Tab, ?, /, |, ↑, ↓, Ctrl+Z, macros)
      ├── desktop/      PcDesktopScreen (IP Config, Command Prompt, Console Terminal, Web Browser)
      └── labs/         Starter lab browser + Import/Export `.apt.json` via Android SAF
```

**Why this separation is magic:**
1. **Engine is 100% vendor-neutral.** `RoutingTable.addStaticRoute(...)` or `VlanTable.assignAccessPort(...)` has no idea whether the user typed Cisco `ip route 0.0.0.0 0.0.0.0 10.0.0.1`, MikroTik `/ip route add dst-address=0.0.0.0/0 gateway=10.0.0.1`, or Juniper `set routing-options static route 0.0.0.0/0 next-hop 10.0.0.1`. Each vendor plugin translates its CLI commands into calls on the exact same `sim-core` API!
2. **Headless lab testing.** You can write JUnit integration tests that build a 3-router OSPF lab, feed Cisco IOS CLI strings line-by-line into `TerminalSession.execute(...)`, call `engine.fastForward(30_000)`, and assert `pc0.ping("192.168.3.10").success == true` — verifying your entire networking engine before even touching Android UI!

---

## 4. Mobile-First UX Redesign (Solving Desktop PT's Phone Problem)

Desktop Packet Tracer's 10 crowded toolbars and floating sub-windows are unusable on a 6-inch touchscreen. **Android Packet Tracer Beta** should keep 100% of Packet Tracer's conceptual workflow while adapting the ergonomics for touch:

1. **Full-Screen Touch Canvas (85%+ of screen):**
   - Two-finger pinch-to-zoom and pan; snap-to-grid optional; tap device to open contextual floating action pill (`CLI`, `Config`, `Connect`, `Inspect Tables`, `Delete`).
   - **Wiring Mode:** Tap `Connect` → choose cable type (or `Auto-Choose`) → tap Device A → pick Port (bottom sheet showing free/used ports!) → tap Device B → pick Port. Zero frustrating pixel-hunting on tiny icons!
2. **Collapsible Bottom Sheet Drawer (replaces desktop Component Box):**
   - Swipe up (or tap `+` FAB) to pick **Cisco Routers**, **Cisco Switches**, **End Devices**, or **Cables**, with instant search. Tap-to-place or drag onto canvas.
3. **Touch-Friendly Cisco IOS CLI Terminal (The #1 Differentiator!):**
   - Typing Cisco IOS on a normal Android keyboard is painful because `Tab`, `?`, `/`, `|`, `Up`, and `Ctrl+Z` are buried.
   - Add a **pinned horizontal accessory key bar** right above the Android soft keyboard:
     `[Tab]` `[?]` `[/]` `[↑]` `[↓]` `[Ctrl+Z]` `[conf t]` `[no shut]` `[sh ip int br]` `[do wr]`
   - Monospace terminal with color-coded prompts, syntax error `^` highlight, copy/paste config snippet import, and pinch-to-resize font size.
4. **Compact Simulation Mode Bar + Slide-Up OSI PDU Card:**
   - Top pill toggle: `Realtime` | `Simulation` (+ `⚡ +30s` Fast Forward button in Realtime).
   - In Simulation Mode: bottom media-player scrubber (`⏮ Back`, `▶ Play / ⏸ Pause`, `⏭ Step`, `↺ Reset`, `Filter Chips` button, `Event List` drawer).
   - Tapping any flying envelope (or Event List row) opens a clean **Material 3 Modal Sheet** with 3 tabs (`OSI Model` | `Inbound PDU` | `Outbound PDU`) — showing In/Out layers side-by-side in landscape/tablet or stacked cleanly in portrait!

---

## 5. Phased Implementation Plan & Verification Checklist

### Phase 1: `sim-core` Foundation (Days 1–4)
- Implement `SimulationEngine` (priority queue, virtual clock, timers, Realtime/Fast-Forward/Step).
- Implement `Topology`, `DeviceNode`, `Port`, `Link`, `CableType`, `LinkLightState`.
- Implement L1–L3 pipeline: `EthernetFrame`, `SwitchEngine` (MAC learning + flooding), `ArpProcess`, `RoutingTable` (LPM + AD), `IcmpProcess` (`Echo Request/Reply`, `TTL Exceeded`, `Dest Unreachable`).
- **Verification Test:** JUnit test passes `PC0 → Switch0 → Router0 → Router1 → Switch1 → PC1` ping + traceroute with static routes and cold ARP cache.

### Phase 2: `cli-framework` & `vendor-cisco` IOS Engine (Days 5–8)
- Build generic `CommandTree` parser (unambiguous prefix matching, `?` help, `Tab` completion, `^` error caret, `no` form, `do` prefix, mode stack, history).
- Implement `CiscoIosDialect` for `1941`/`2911` Router & `2960` Switch (User, Enable, Global, Interface, Sub-Interface, VLAN, Line modes) + `show running-config` renderer.
- Implement `HostCli` (`ipconfig`, `ping`, `tracert`, `arp -a`, `nslookup`).
- **Verification Test:** Feed real Cisco lab CLI script verbatim into `Router0` and `Switch0`, assert `show ip int brief`, `show ip route`, and `ping` outputs match Packet Tracer behavior.

### Phase 3: Android Jetpack Compose App — Canvas, CLI & PC Desktop (Days 9–14)
- Scaffold Android Gradle project (`minSdk 26`, `targetSdk 35`, Kotlin 2.x, Jetpack Compose Material 3).
- Build interactive `TopologyCanvas` (pan/zoom, device placement, link rendering with live Green/Red/Amber link lights, tap actions, wiring workflow).
- Build `IosTerminalScreen` with pinned Cisco accessory keyboard bar and live console syslog updates.
- Build `DeviceConfigScreen` (GUI quick-config mirroring IOS commands just like PT's Config tab!) and `PcDesktopScreen` (`IP Config`, `Command Prompt`, `Console Terminal`).
- **Verification Test:** Run on Android Emulator / physical phone via `adb` — place Router + Switch + 2 PCs, wire them, configure via mobile IOS CLI, and ping end-to-end.

### Phase 4: Simulation Mode, Animated Envelopes & PDU Inspector (Days 15–19)
- Wire `SimulationEngine` step events into Compose animated packet envelopes moving smoothly along canvas link vectors.
- Build **Simulation Control Bar**, **Event List Drawer** with protocol filter chips, and **Simple PDU** quick-ping tool.
- Build **PDU Information Sheet** (`OSI Model` In/Out Layers with step-by-step explanations + `Inbound/Outbound PDU Details` header tables + optional `Challenge Me` quiz).
- **Verification Test:** Step frame-by-frame through ARP broadcast → ARP reply → ICMP Echo Request → ICMP Echo Reply and verify every OSI layer detail matches live Packet Tracer 9.0.1.

### Phase 5: Course-Essential Protocols, Persistence & Polish (Days 20–26)
- Add **802.1Q VLANs & Trunks** + **Router-on-a-Stick** sub-interfaces (`encapsulation dot1Q`).
- Add **STP (PVST)** election & Blocking/Listening/Learning/Forwarding state transitions (Amber → Green link lights + Fast Forward +30s).
- Add **RIPv2** and single-area **OSPF** dynamic routing (`show ip route` showing `R` and `O` routes).
- Add **DHCP Server** (Router pool + `Server-PT`) and **DNS + HTTP** (`Server-PT` + PC Web Browser).
- Implement `.apt.json` Save/Load + **5 Pre-Loaded Starter Labs** (Basic LAN, Static Routing, Inter-VLAN Router-on-a-Stick, OSPF + DHCP, STP Loop Prevention).

---

## 6. Course Project Demo Rubric (How to Impress Your Teacher)

Prepare a crisp 5-minute live demo on an Android phone/tablet (or mirrored screen):
1. **Live Build (1 min):** Drop a Cisco 1941 Router, Catalyst 2960 Switch, and 2 PCs; wire them with Auto-Choose; point out the **Red** router interface light and **Amber → Green** STP convergence on the switch.
2. **Real Cisco IOS CLI on Mobile (1.5 min):** Open Router CLI, demo `Tab` completion, `?` help, `conf t`, `int g0/0.10`, `encapsulation dot1Q 10`, `ip add ...`, `no shut`, and live `%LINK-5-CHANGED` syslog — showcasing the custom mobile CLI accessory bar.
3. **Simulation Mode + OSI PDU Inspection (1.5 min):** Switch to Simulation Mode, tap Simple PDU (`PC0 → PC1`), step forward to watch ARP & ICMP animate hop-by-hop, tap the envelope at the Switch and Router to show **In/Out OSI Layers** and **Ethernet/IP/ICMP headers**.
4. **Architecture & Future Multi-Vendor Pitch (1 min):** Show the saved `.apt.json` file and the `VendorPlugin` boundary demonstrating how Cisco IOS is plugged in cleanly today and MikroTik/Juniper can be added without modifying the simulation engine.
