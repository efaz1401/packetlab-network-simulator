# Android Packet Tracer Beta — Master Implementation Plan (v2.1)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Execute the 6 slice plans **in order**; each slice ends with a runnable APK and green tests. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship **Android Packet Tracer Beta v1.0** — an offline Flutter Android network simulator with real L1–L7 packet simulation, an authentic Cisco IOS CLI, a touch-first topology canvas, and a visual Simulation Mode with an OSI PDU Inspector — behind a vendor-plugin boundary so non-Cisco vendors can be added later.

**Architecture:** A Dart pub workspace with three pure-Dart packages (`sim_core`, `cli_framework`, `vendor_cisco`) and one Flutter app (`apps/android_packet_tracer`). The engine is a deterministic discrete-event simulator; each device runs a `DeviceStack` of pluggable `ProtocolModule`s over `LinkFrame` (`EthernetFrame` + `HdlcFrame`); device state is strictly split into persistent `DeviceConfig` and volatile `DeviceRuntime`. Work is delivered in **6 vertical slices (33 tasks total)**, each ending in a demoable APK.

**Tech Stack:** Flutter 3.44.9 (stable), Dart 3.12.2, `package:test`, `flutter_test`, `fake_async`, `collection`, `file_picker`, `share_plus`, `path_provider`, Android SDK (`minSdk = 26`, `targetSdk = 35`, `compileSdk = 35`).

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md) — read Sections 3, 5, and 8 before starting any task.

---

## Key Improvements Integrated in v2.1

- **Vertical slices (6 slices, 33 right-sized TDD tasks):** Runnable Android APK after Slice 1 (Task 12), instead of waiting until the very end.
- **Single source of truth (`DeviceConfig` / `DeviceRuntime`):** Host IP/mask live solely in `InterfaceConfig` (no duplicate fields on `HostIpConfig`), runtime link/DTP/counter states live in `DeviceRuntime.ports`, and port MACs are deterministic from `(deviceId, portName)` so `.apt.json` reloads preserve STP root tie-breakers.
- **Ethernet + Serial HDLC framing (`LinkFrame`):** Serial WAN links use `HdlcFrame` and bypass ARP cleanly.
- **Pluggable `DeviceStack` + async `CliJob` streaming:** Protocols plug into `StackFactory` without bloating `SimulationEngine`; `ping`/`tracert`/`ipconfig /renew`/`nslookup` stream over virtual time and respect Simulation Mode stepping + `Ctrl+C`.
- **Complete Cisco & mobile ergonomics:** `enable secret` / console auth, `interface range`, Catalyst 3560 `no switchport` routed ports + SVI up/down rules, overlapping-subnet rejection, recursive static routes, simulated `telnet` on `vty 0 4`, multi-line CLI paste, Show Port Labels toggle, Tap-a-cable sheet, Canvas notes, Undo delete, `PopScope` Back guard, autosave/restore, 1,000-event ring buffer, multi-vendor proof test, and local release keystore signing.

---

## Engineering Decisions (Binding for Every Task)

- **D1 Vertical slices.** Six slices, each ending with a green `tool/check.ps1`, a built APK, and a manual smoke check on Android.
- **D2 Config / runtime split.** `DeviceNode.config` is running-config; `startupConfig` is a nullable snapshot. `wr` copies `config → startup`; `reload` restores `(startup ?? factoryConfig).copy()` and calls `runtime.clear()`.
- **D3 Protocol modules & `LinkFrame`.** `DeviceStack.receive(port, LinkFrame)` dispatches `EthernetFrame` to `HubModule` / `SwitchModule` / `NicModule` and `HdlcFrame` (Serial) straight to `Ipv4Module` (no ARP).
- **D4 Deterministic time & MACs.** Integer ms virtual time (`1 ms` per hop when `constantDelay == true`, else seeded `Random(seed)` 1–4 ms). Port MACs derive deterministically from `(deviceId, portName)` unless overridden by `InterfaceConfig.macOverride`.
- **D5 Async commands (`CliJob`).** `ping`, `traceroute`/`tracert`, `ipconfig /renew`, and `nslookup` run engine jobs streaming lines; only `Ctrl+C` interrupts a running job; Simulation Mode advances jobs strictly on step.
- **D6 STP scope.** Shared 802.1D instance across all VLANs (shown as `VLAN0001`, default priority `32769`). Per-VLAN PVST+ deferred post-v1.0.
- **D7 OSPF scope.** Single area 0, point-to-point adjacencies (`FULL/  -`, no DR/BDR), Router-LSA flooding, Dijkstra SPF, `passive-interface`, Router-ID precedence (`router-id` → highest active `Loopback` → highest active physical IP).
- **D8 Loop & memory guards.** `maxEventsPerStep = 5_000` throws `SimulationOverloadException`; `historyLog` uses a `1_000`-event ring buffer (`bufferFull = true` when evicting); `TerminalSession` caps scrollback at `2_000` lines.
- **D9 Autosave & navigation safety.** Autosave `autosave.apt.json` on `AppLifecycleState.paused` and every 60 s when dirty; offer restore on launch; guard Android Back button via `PopScope` when dirty.
- **D10 Static golden oracle.** CLI output formats verified against static normalized `.txt` goldens in `packages/vendor_cisco/test/goldens/` captured once from local PT 9.0.1 (tests never require PT installed).

## Global Constraints

- Toolchain: Flutter `3.44.9`, Dart `3.12.2` (`D:\flutter\bin`); Android SDK `C:\Users\MSI\AppData\Local\Android\Sdk` (Slice 1 Task 1 validates `flutter doctor -v` and writes `android/local.properties` + quotes all paths safely despite the space in `packet tracer`).
- Android: `minSdk = 26`, `targetSdk = 35`, `compileSdk = 35`, label `"Android Packet Tracer Beta"`, applicationId `com.aptbeta.packettracer`, no `INTERNET` permission in main manifest.
- `packages/sim_core`, `packages/cli_framework`, `packages/vendor_cisco` never import `package:flutter`. DAG: `vendor_cisco → cli_framework → sim_core`.
- Exact timer constants (ms): CAM aging `300000`; ARP retry `2000`; ARP cache TTL `14400000`; STP hello `2000`, forward delay `15000`, max age `20000`; RIP update `30000`, timeout `180000`, flush `240000`; OSPF hello `10000`, dead `40000`; DHCP timeout `5000`; DNS timeout `3000`; echo timeout IOS `2000`, PC `4000`.
- Default TTL: PC/Server `128`; Cisco routers/switches `255`.
- Save format: `.apt.json` with `"format": "android-packet-tracer"` and `"schemaVersion": 1`.
- Any task adding a `DeviceConfig` field also updates `toJson`/`fromJson` and `packages/sim_core/test/model/device_config_json_test.dart`.
- Run Dart tests from the package directory (`cd packages/<pkg>; dart test ...`), Flutter tests from `apps/android_packet_tracer`, or run `.\tool\check.ps1` from repo root.
- Clean-room: zero Cisco binaries, copyrighted images, `.pkt` code, or verbatim Cisco legal banners.

## Review Focus (Project-Wide)

1. **Loops & runaway timers never freeze or OOM the phone.** Hub/switch loops hit `SimulationOverloadException` (`5_000` events/step), and long-running STP/OSPF timers stay bounded by the `1_000`-event ring buffer. *(Slice 1 Task 3 `hub_loop_trips_overload_guard`; Slice 2 Task 1 `history_log_caps_at_1000_events_and_sets_buffer_full`; Slice 3 Task 3 `converged_stp_stops_broadcast_storm`)*
2. **Serial WAN links work without ARP.** `PortMedia.serial` transmits `HdlcFrame` directly to the remote peer and requires `clockRate` on the DCE side. *(Slice 1 Task 5 `serial_wan_link_routes_ipv4_without_arp`)*
3. **Cold ARP first-ping fidelity.** Router first ping yields `.!!!!` (drops packet 1 while ARP resolves); PC buffers or times out hop 1 across a cold router. *(Slice 1 Task 5 `cold_arp_router_drops_first_echo_host_buffers`)*
4. **Android lifecycle & accidental taps don't lose student labs.** Autosave on background pause, `PopScope` Back confirmation, Delete-Undo SnackBar, and corrupt `.apt.json` rejection leaving the current topology intact. *(Slice 1 Task 10 `delete_device_can_be_undone_restoring_links`; Slice 2 Task 6 `autosave_written_on_pause_and_offered_on_launch` & `corrupt_import_preserves_current_topology`)*
5. **True multi-vendor isolation.** A second mock `VendorPlugin` works alongside `CiscoVendorPlugin` on the same topology and pings through `sim_core` with zero Cisco-specific engine hooks. *(Slice 1 Task 7 `second_vendor_router_pings_cisco_router_through_sim_core`)*

---

## Canonical Data Model Contract (`packages/sim_core/lib/src/model/`)

Exact names and types shared across all 6 slices. Fields marked `(S3)`, `(S4)`, `(S5)` are introduced in that slice.

```dart
enum DeviceRole { router, l2Switch, l3Switch, pc, server, hub }
enum PortMedia { copper, serial, console }
enum CableType { autoChoose, copperStraight, copperCross, console, serialDce, serialDte }
enum LinkLight { up, down, blocking, console }
enum SwitchportMode { access, trunk, dynamicAuto, dynamicDesirable }          // (S3) default dynamicAuto
enum OperationalSwitchMode { access, trunk }                                   // (S3)
enum StpPortState { disabled, blocking, listening, learning, forwarding }      // (S3)
enum ProtocolType { ethernet, dtp, cdp, arp, icmp, stp, rip, ospf, dhcp, dns, tcp, telnet, http, udp }
enum OsiAction { encapsulate, deEncapsulate, transfer, accept, queue, drop, transmit }
enum SimMode { realtime, simulation }
enum PduDeliveryStatus { inProgress, successful, failed }

class PortSpec { final String name; final String shortName; final PortMedia media; final int bandwidthBps; final MacAddress mac; }
class PortRef  { final String deviceId; final String port; static PortRef parse(String s); } // 'r0:GigabitEthernet0/0'

class InterfaceConfig {
  String name; String? description; bool adminUp;
  Ipv4Address? ip; SubnetMask? mask; MacAddress? macOverride;
  int? clockRate;                                                    // serial DCE
  bool isRoutedPort = false;                                         // (S3) L3 switch `no switchport`
  bool ipFromDhcp = false;                                           // (S4)
  Ipv4Address? helperAddress;                                        // (S4) DHCP relay
  SwitchportMode mode = SwitchportMode.dynamicAuto;                  // (S3)
  bool nonegotiate = false;                                          // (S3)
  int accessVlan = 1; int nativeVlan = 1; Set<int>? trunkAllowed;    // (S3) null = 1..1005
  bool portFast = false;                                             // (S3)
  int? dot1qVlan; bool dot1qNative = false;                          // (S3) sub-interfaces
}

class HostIpConfig { bool dhcp = false; Ipv4Address? gateway; Ipv4Address? dns; } // IP/mask live on interfaces['FastEthernet0']!
class StaticRoute { Ipv4Address network; SubnetMask mask; Ipv4Address? nextHop; String? exitInterface; int ad = 1; }
class LineConfig { String? password; bool login = false; }
class CanvasNote { final String id; double x, y; String text; String colorHex; }

class DeviceConfig {
  String hostname; String? enableSecret; String? enablePassword; String? bannerMotd;
  bool domainLookup = true; bool passwordEncryption = false;
  Map<String, InterfaceConfig> interfaces;       // physical, 'GigabitEthernet0/0.10', 'Vlan10', 'Loopback0'
  List<StaticRoute> staticRoutes; Ipv4Address? defaultGateway; bool ipRouting;
  HostIpConfig? host;                            // pc / server only
  Map<String, LineConfig> lines;                 // 'con 0', 'vty 0 4'
  Map<int, String> vlans;                        // (S3) switches start with {1: 'default'}
  int stpPriority = 32768;                       // (S3)
  List<(Ipv4Address, Ipv4Address)> dhcpExcluded; List<DhcpPoolConfig> dhcpPools; // (S4)
  ServerServicesConfig? services;                // (S4)
  RipConfig? rip; OspfConfig? ospf;              // (S5)
  DeviceConfig copy();
  Map<String, Object?> toJson();
  factory DeviceConfig.fromJson(Map<String, Object?> json);
}

class OperationalPortState {
  bool carrierUp = false; bool lineProtocolUp = false;
  int rxPackets = 0; int txPackets = 0;
  OperationalSwitchMode switchMode = OperationalSwitchMode.access;   // (S3)
}

class DeviceRuntime {                            // volatile; never saved
  Map<String, OperationalPortState> ports;
  Map<(int, MacAddress), CamEntry> cam;
  Map<Ipv4Address, ArpEntry> arp;
  List<PendingArp> pendingArp;
  StpRuntime stp;                                // (S3)
  List<CdpNeighbor> cdpNeighbors;                // (S3)
  List<RouteEntry> dynamicRoutes;                // (S5)
  Map<MacAddress, DhcpBinding> dhcpBindings; HostLease? hostLease; // (S4)
  RipRuntime rip; OspfRuntime ospf;              // (S5)
  void clear();
}

class DeviceNode {
  final String id, vendorId, modelId; final DeviceRole role;
  String displayName; double x, y; bool poweredOn = true;
  final List<PortSpec> ports; final DeviceConfig factoryConfig;
  DeviceConfig config; DeviceConfig? startupConfig; final DeviceRuntime runtime;
  PortSpec port(String name);
  MacAddress macFor(String ifaceName);           // physical override or deterministic base MAC for SVIs
  void saveStartup(); void eraseStartup(); void reload();
}

class Link { final String id; final CableType cable; final PortRef a, b; final PortRef? dce; }
```

---

## Slices (33 Tasks Total)

| Slice | Plan | Demoable Outcome | Tasks | Estimate* |
| :-: | :--- | :--- | :-: | :-: |
| 1 | [First Ping MVP](2026-12-02-slice-1-first-ping-mvp.md) | Place 1941/2911/2960/PCs, wire Ethernet/Serial/Console, configure in touch IOS CLI (with paste & passwords), `ping`/`tracert` across two routers with static routes. | 12 | 7–8 days |
| 2 | [Simulation Mode & Saving](2026-12-02-slice-2-simulation-mode.md) | Step hop-by-hop through ARP & ICMP with animated envelopes, Event List + filters, 3-tab OSI PDU Inspector + `Challenge Me`, `.apt.json` Save/Load/Share, autosave & `PopScope`. | 6 | 4–5 days |
| 3 | [VLANs, Trunks, STP & GUI Config](2026-12-02-slice-3-vlans-stp.md) | VLANs, DTP, trunks, `interface range`, router-on-a-stick, Catalyst 3560 SVIs & `no switchport`, shared 802.1D STP (amber→green), CDP, GUI Config tab & Inspect tables. | 5 | 4 days |
| 4 | [DHCP, DNS, Web & Telnet](2026-12-02-slice-4-services.md) | Router & Server DHCP + `ip helper-address` relay + APIPA, DNS (`nslookup` + hostname `ping`), HTTP + PC Web Browser, simulated `telnet` on `vty 0 4`. | 4 | 3 days |
| 5 | [Dynamic Routing (RIPv2 & OSPF)](2026-12-02-slice-5-dynamic-routing.md) | RIPv2 and single-area P2P OSPF with Dijkstra SPF cost preference, Router-ID election, `show ip route`, `show ip ospf neighbor`, failover convergence. | 3 | 3 days |
| 6 | [Starter Labs, Hardening & Release APK](2026-12-02-slice-6-labs-release.md) | 5 generated & verified `.apt.json` starter labs with instructions, 360×800 & landscape hardening, keystore signing, release APK, 5-minute demo script. | 3 | 3 days |

\*Estimates assume one student working with an AI coding agent (~24–26 working days total).

### Where to Stop If the Deadline Is Close
- **Minimum standout demo:** Slices 1 + 2 (18 tasks) — authentic mobile IOS CLI, real pings/traceroute, visual packet tracing, OSI PDU inspector, save/share.
- **Standard networking course:** Slices 1 + 2 + 3 (23 tasks) — adds VLANs, Router-on-a-Stick, STP, GUI Config, and live tables.
- Slices 4 and 5 are independent; pick whichever your syllabus covers first.

### Definition of Done (Every Slice)
1. `.\tool\check.ps1` exits `0` (format/analyze + all Dart and Flutter tests).
2. `cd apps/android_packet_tracer; flutter build apk --debug` succeeds (and `--release` in Slice 6).
3. Slice manual smoke checklist passes on a real Android phone (or emulator).
4. Version bumped (`0.1.0`, `0.2.0`, …, `1.0.0-beta`) and tagged `slice-N`.
