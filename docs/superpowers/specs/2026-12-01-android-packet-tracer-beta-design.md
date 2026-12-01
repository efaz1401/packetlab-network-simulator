# Android Packet Tracer Beta — Flutter Design Specification (v2)

**Date:** 2026-12-02
**Status:** Ready for Plan Execution (Synced with v2 vertical-slice master plan)
**Reference Research:** [01-reverse-engineering-findings.md](../../01-reverse-engineering-findings.md), [02-simulation-engine-and-cli-spec.md](../../02-simulation-engine-and-cli-spec.md)

---

## 1. Intent & Why

Build **Android Packet Tracer Beta**, a portable, 100% offline Android network simulator inspired by Cisco Packet Tracer 9.0.1 for a Computer Networking university course final project. Because Cisco discontinued its official Packet Tracer Mobile app years ago, students currently have no maintained Android tool to build topologies, configure Cisco IOS via CLI, and inspect simulated packets hop-by-hop away from a desktop PC.

This first release (**v1.0 Beta**) supports **Cisco devices only**, while isolating vendor specifics behind a clean `VendorPlugin` contract so additional vendors (MikroTik RouterOS, Juniper Junos, Arista EOS, Huawei VRP) can be added later without modifying the packet simulation engine.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Authentic Cisco networking behavior:** Unambiguous prefix-matched Cisco IOS CLI (`en`, `conf t`, `int g0/0`, `int range`, `ip add`, `no shut`, `?`, `Tab`, `^` error marker, `no` forms, `do` exec, `enable secret` / `line con 0` password prompts, `running-config` vs `startup-config` NVRAM, live syslog messages, multi-line config paste).
- **Real discrete-event packet simulation:** Deterministic virtual clock, priority event queue, pluggable `DeviceStack` protocol modules, Realtime Mode (with Fast Forward `+30s` and Power Cycle), and Simulation Mode (step forward/back, play/pause, speed slider, protocol filter chips, animated flying packet envelopes, Event List with 1,000-event ring buffer, and 3-tab OSI PDU Inspector with `Challenge Me`).
- **Course-ready protocol suite:** Ethernet II & Serial HDLC point-to-point framing, per-VLAN CAM table, 802.1Q VLANs & Trunks + DTP (`dynamic auto`/`desirable`/`nonegotiate`), Router-on-a-Stick sub-interfaces, L3 Switch SVIs & routed ports (`no switchport`), shared 802.1D STP (Amber blocking → Green forwarding link lights), CDP neighbors, ARP (including cold-ARP `.!!!!`), IPv4 longest-prefix match + recursive static routes + subnet overlap checks, ICMP (`ping` / `traceroute`), RIPv2, single-area point-to-point OSPF, DHCP (DORA on Router & Server + `ip helper-address` relay + APIPA fallback), DNS (`A`/`CNAME` + hostname `ping`/`tracert`), HTTP (PC Web Browser ↔ Server-PT), and lightweight simulated Telnet (`line vty 0 4`).
- **Mobile-first ergonomics:** Smooth 60fps pan/zoom touch canvas, port-picker cable wiring, Show Port Labels toggle, Tap-a-cable sheet, Canvas text notes, Undo delete SnackBar, landscape CLI support, and a pinned Cisco CLI accessory keyboard bar (`Tab`, `?`, `/`, `↑`, `↓`, `Ctrl+Z`, `Ctrl+C`, quick macros).
- **Portable open save files & resilience:** Human-readable `.apt.json` (schema v1) save/load/share, automatic background/periodic autosave + launch restore, Android `PopScope` unsaved-changes guard, and 5 bundled starter labs with instructions.

### Non-Goals (Explicitly Excluded from v1.0 Beta)
- Proprietary encrypted `.pkt` / `.pka` / `.pkz` import or export.
- Physical Workspace (City / Building / Wiring Closet / 3D Rack View) — Logical Workspace only.
- Industrial OT (Modbus, Profinet, REP, PTP), IoT MCUs/SBCs, VoIP/SCCP, 5G/Cellular, Meraki Cloud, ASA Firewall, BGP, IPsec/IKE, IPv6, NAT/ACLs, per-VLAN PVST+ and OSPF DR/BDR election (post-v1.0 roadmap).
- Online accounts, NetAcad OAuth, or Multiuser P2P networking.

### Anti-Goals (Failure Modes Even If Code Compiles)
- **Fake "shortcut" ping:** Checking graph reachability with BFS instead of running real ARP, Switch CAM lookup, 802.1Q tagging, HDLC framing, Router LPM lookup, and TTL decrement. Every packet MUST traverse the real L1–L7 stack.
- **Unusable touchscreen CLI:** Forcing users to hunt for `?`, `/`, `Tab`, `Ctrl+Z`, or command history on a standard Android soft keyboard, or freezing when pasting a 20-line config.
- **UI-coupled simulation logic:** Putting protocol state inside Flutter Widgets so headless unit testing becomes impossible or vendor extensions break UI code.

---

## 3. Global Constraints

- **Toolchain:** Flutter `3.44.9` (stable) / Dart `3.12.2` (`D:\flutter\bin`); Android SDK at `C:\Users\MSI\AppData\Local\Android\Sdk` (verified via `flutter doctor -v` in Slice 1 Task 1).
- **Target Android SDK:** `minSdk = 26` (Android 8.0 Oreo), `targetSdk = 35`, `compileSdk = 35`, app label `"Android Packet Tracer Beta"`, applicationId `com.aptbeta.packettracer`.
- **Desktop Dev Target:** Windows desktop supported for rapid hot-reload during development; Android APK is the primary deliverable.
- **Offline-First:** Zero `INTERNET` permission in the main `AndroidManifest.xml`; zero runtime external API calls.
- **Clean-Room & Licensing:** Zero copied Cisco code, icons, IOS firmware images, or `.pkt` parsers. Original vector icons and original boot banner; educational disclaimer in About dialog.
- **Monorepo Package Isolation:** `packages/sim_core`, `packages/cli_framework`, and `packages/vendor_cisco` MUST have zero `package:flutter` imports and pass `dart test` headlessly. Dependency DAG is strictly `vendor_cisco → cli_framework → sim_core`.
- **Simulation Timers (exact defaults from PT 9.0.1, ms):** MAC CAM aging `300_000`; ARP request retry `2_000`; ARP cache TTL `14_400_000`; ICMP base delay `1`; STP Hello `2_000` / Forward Delay `15_000` / Max Age `20_000`; RIP update `30_000` / timeout `180_000` / flush `240_000`; OSPF Hello `10_000` / Dead `40_000`; DHCP timeout `5_000`; DNS timeout `3_000`; echo timeout IOS `2_000` / PC `4_000`.
- **Default TTL:** PC/Server `128`; Cisco routers/switches `255`.
- **Save File Format:** `.apt.json` with `"format": "android-packet-tracer"` and `"schemaVersion": 1`.

---

## 4. Approaches Considered & Selected Approach

| Approach | Trade-Offs | Decision |
| :--- | :--- | :--- |
| **A. Native Kotlin + Jetpack Compose** | Best native Android ergonomics, pure Kotlin JVM engine; Android-only unless KMP added. | Not chosen |
| **B. Flutter (Dart) + Pure Dart Simulation Packages** | Single Dart codebase across Android APK & Windows desktop hot-reload; 60fps `InteractiveViewer` + `CustomPainter` canvas; pure Dart `dart test` engine; Flutter 3.44.9 already installed on user's PC. Requires intentional mobile terminal keyboard bar engineering. | **Selected by user** |
| **C. Flutter UI + Rust/C++ Engine via FFI** | Unnecessary FFI/NDK build complexity for 5–50 node classroom topologies. | Rejected |

---

## 5. Architecture & Module Boundaries

The project is a **Dart Pub Workspace** (`pubspec.yaml` workspace root) with 4 packages:

```text
packet tracer/                          # Repo root (pub workspace root)
 ├── pubspec.yaml                       # workspace: packages/*, apps/android_packet_tracer
 ├── analysis_options.yaml
 ├── tool/check.ps1                     # Runs dart/flutter analyze + all package & app tests
 ├── packages/
 │    ├── sim_core/                     # Pure Dart: DES engine, DeviceStack/ProtocolModules, DeviceConfig/Runtime, jobs, .apt.json
 │    ├── cli_framework/                # Pure Dart: CommandTree, CliJob streaming, TerminalSession, VendorPlugin API
 │    └── vendor_cisco/                 # Pure Dart: 7 Cisco/end templates, CiscoIosDialect, HostCliSession, config renderer
 └── apps/
      └── android_packet_tracer/        # Flutter app: Canvas, sheets, IOS terminal, PC desktop, Simulation UI, autosave, starter labs
```

### Multi-Vendor Extensibility Contract (`VendorPlugin`)
- `sim_core` operates exclusively on vendor-neutral `DeviceConfig`, `DeviceRuntime`, `DeviceStack`, and `ProtocolModule` abstractions.
- `cli_framework` defines `abstract interface class VendorPlugin` (`vendorId`, `displayName`, `deviceTemplates`, `instantiate`, `createCliDialect`, `renderRunningConfig`).
- Adding MikroTik, Juniper, or Arista later requires only creating `packages/vendor_<name>` implementing `VendorPlugin` and registering it in `VendorRegistry` — proven in Slice 1 by a headless multi-vendor ping test using a mock second vendor plugin.

---

## 6. Builder Calls (Sensible Defaults Made on User's Behalf)

1. **Vertical-Slice Delivery:** Work is organized into **6 vertical slices** (33 tasks total), where every slice ends with a green `tool/check.ps1` and a working Android APK. Stopping after Slice 2 gives a demoable IOS + Simulation Mode MVP; stopping after Slice 3 covers most university labs.
2. **State Management:** Lightweight `ChangeNotifier` / `ListenableBuilder` controllers owned above orientation rebuilds (zero codegen overhead).
3. **Device Catalog & Pre-Installed Serial Modules:** 7 devices — `Cisco 1941` (2×GE + 2×Serial pre-installed via `HWIC-2T` + Console), `Cisco 2911` (3×GE + 2×Serial + Console), `Catalyst 2960-24TT` (24×FE + 2×GE + Console), `Catalyst 3560-24PS` (L3 switch, 24×FE + 2×GE + Console), `PC-PT` (1×FE + `RS232`), `Server-PT` (1×FE, DHCP/DNS/HTTP), `Hub-PT` (6×FE). Pre-installing `HWIC-2T` eliminates tedious physical chassis module dragging on phones.
4. **Offline File Sharing:** `file_picker` + `share_plus` + `path_provider` for Android SAF `.apt.json` import/export without legacy storage permissions.
5. **What's Left to the Builder:** Material 3 palette tokens, exact vector geometry for original device icons, canvas grid snap spacing, and starter lab node coordinates.

---

## 7. Vertical Slice Plan Breakdown

Master index: **[2026-12-02-android-packet-tracer-beta-master.md](../plans/2026-12-02-android-packet-tracer-beta-master.md)**

1. **[Slice 1 — First Ping MVP](../plans/2026-12-02-slice-1-first-ping-mvp.md)** (12 tasks)
2. **[Slice 2 — Simulation Mode, PDU Inspector & Persistence](../plans/2026-12-02-slice-2-simulation-mode.md)** (6 tasks)
3. **[Slice 3 — VLANs, Trunks, DTP, STP, GUI Config & Tables](../plans/2026-12-02-slice-3-vlans-stp.md)** (5 tasks)
4. **[Slice 4 — DHCP, DNS, HTTP & Telnet Services](../plans/2026-12-02-slice-4-services.md)** (4 tasks)
5. **[Slice 5 — Dynamic Routing (RIPv2 & Single-Area OSPF)](../plans/2026-12-02-slice-5-dynamic-routing.md)** (3 tasks)
6. **[Slice 6 — Starter Labs, Hardening & Signed Release APK](../plans/2026-12-02-slice-6-labs-release.md)** (3 tasks)

---

## 8. Engineering Decisions & Bounded Scope Cuts

1. **D1 Vertical Slices:** Every slice ends with green `tool/check.ps1`, a debug/release APK build, and a phone smoke test.
2. **D2 Config / Runtime Split:** `DeviceNode.config` is the sole running-config source of truth; `startupConfig` is a nullable snapshot (`wr` copies config → startup; `reload` restores startup or `factoryConfig` and clears `runtime`). `.apt.json` saves only `DeviceConfig`, topology layout, notes, and scenarios — never runtime tables.
3. **D3 Pluggable `DeviceStack` & `LinkFrame`:** `DeviceStack.receive(port, LinkFrame)` dispatches `EthernetFrame` to `HubModule`/`SwitchModule`/`NicModule` and `HdlcFrame` on `PortMedia.serial` straight to `Ipv4Module` (bypassing ARP). Each protocol is an isolated `ProtocolModule` wired in `StackFactory`.
4. **D4 Deterministic Virtual Time & MACs:** Integer millisecond virtual clock (`1 ms` fixed per-hop when `constantDelay == true`, else seeded `Random(seed)` 1–4 ms). Port MACs are deterministically derived from `(deviceId, portName)` (with optional `macOverride` in `InterfaceConfig`) so `.apt.json` reloads never alter STP tie-breakers.
5. **D5 Async Engine Jobs:** `ping`, `traceroute`/`tracert`, `ipconfig /renew`, and `nslookup` run as `CliJob`s driven by virtual time and stream lines to the terminal (interruptible with `Ctrl+C`). In Simulation Mode, jobs advance strictly on user steps.
6. **D6 Shared 802.1D STP Scope:** Single spanning-tree instance across all VLANs (displayed as `VLAN0001`, default priority `32768 + 1 = 32769`); `spanning-tree vlan <n> priority|root` updates the shared instance. Per-VLAN PVST+ is deferred post-v1.0.
7. **D7 Single-Area Point-to-Point OSPF Scope:** Area 0 only, point-to-point adjacencies (`FULL/  -`, no DR/BDR election), Router-LSA flooding with sequence numbers, Dijkstra SPF (`max(1, 10^8 ~/ bandwidthBps)`), `passive-interface`, and standard Router-ID election (`router-id` → highest active `Loopback` → highest active physical IP).
8. **D8 Memory & Loop Guards:** `SimulationEngine` enforces both a per-advance safety cap (`maxEventsPerStep = 5_000`, throwing `SimulationOverloadException`) and a `historyLog` ring-buffer cap (`maxHistoryEvents = 1_000`, flagging `bufferFull` like PT's Simulation Buffer Full). `TerminalSession` caps scrollback at `2_000` lines.
9. **D9 Autosave & Back-Navigation Safety:** App writes `autosave.apt.json` on `AppLifecycleState.paused` and every 60 s when dirty, offers restore on next launch, and guards Android Back exit via `PopScope` when unsaved changes exist.
10. **D10 Static Golden Oracle:** CLI output formatting is tested against static normalized `.txt` goldens captured once from local Packet Tracer 9.0.1 and checked into `packages/vendor_cisco/test/goldens/` (zero runtime dependency on Packet Tracer).
