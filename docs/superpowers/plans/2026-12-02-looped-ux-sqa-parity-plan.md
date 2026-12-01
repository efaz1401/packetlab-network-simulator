# Android Packet Tracer Beta — Looped UI/UX, Edge-Case, PT 9.0.1 Parity & SQA Hardening Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Every Loop ends with a mandatory **Closed-Loop Verification Gate** — do NOT advance to the next Loop until all automated checks AND live visual emulator inspections pass with zero P0/P1 defects.

**Goal:** Transform `Android Packet Tracer Beta` (`v1.0.0-beta`, commit `60271be`) from a working beta into a visually polished, battery-efficient, course-complete, SQA-certified offline Android network simulator (`v1.1.0-beta`) by systematically fixing all 26 live-observed UI/UX and protocol defects, closing all deferred code-review issues, adding high-frequency university networking lab features (ACLs, NAT/PAT, Port Security, SSH, DHCP Relay, CLI Pipes, Scenario Dock, Complex PDU), and establishing a repeatable closed-loop automated + visual SQA harness.

**Architecture:** Four sequential closed-loop iterations over the existing clean-room Dart/Flutter monorepo (`packages/sim_core`, `packages/cli_framework`, `packages/vendor_cisco`, `apps/android_packet_tracer`):
1. **Loop 1 (UI/UX, Visual Ergonomics & Idle Performance):** Fix every visual collision, clipping, safe-area, auto-fit, dark-mode, typography, launcher-icon, and 20 Hz rebuild defect observed live on `Medium_Phone_API_36.1` (`1080×2400`, API 36).
2. **Loop 2 (Deferred Review Fixes & Protocol/Persistence Edge Cases):** Resolve all deferred `v1.0.0-beta` code-review defects, multi-hop cold-ARP retries, OSPF RID cleanup, DHCP `maxUsers`, console-locked Quick Config, `.apt.json` scenario restore & binary-import guards, and mid-simulation mutation edge cases.
3. **Loop 3 (High-Impact Packet Tracer 9.0.1 Course Feature Parity):** Add Standard/Extended ACLs, Static NAT & PAT Overload, Switch Port Security + `err-disabled`, SSH server + PC Telnet/SSH Client, DHCP Relay (`ip helper-address`), CLI output pipes (`| include|exclude|section|begin`), missing diagnostic `show` commands, persistent Scenario PDU Dock + Complex PDU creator, and Starter Labs 06–07.
4. **Loop 4 (Automated SQA Suite, On-Device Integration Tests, Fuzz/Monkey Stress & Split-ABI Release Audit):** Build zero-occlusion geometry tests, font-scaling/dark-mode/a11y matrix tests, CLI/JSON fuzzers, real AVD `integration_test` E2E suite, `adb monkey` 1,000-event crash/ANR test, airplane-mode offline verification, R8/split-ABI APK shrinking, and final REA release-exposure + signature sign-off.

**Tech Stack:** Flutter 3.x / Dart 3.12+ workspace, pure-Dart discrete-event simulation engine (`sim_core`), multi-vendor CLI parser (`cli_framework`), Cisco IOS clean-room plugin (`vendor_cisco`), `integration_test` (Flutter SDK), `adb` / `uiautomator` / `monkey` on `Medium_Phone_API_36.1`, `aapt2` / `apksigner`, `rea` MCP static release audit, and `efaz1401-computer-use` MCP visual verification.

**Spec & Evidence Baseline (Observed Facts vs. Scope Decisions):**
- **Live Emulator Visual Audit (`Medium_Phone_API_36.1`, `1080×2400` @ 420 dpi, Portrait + Landscape + Dark Mode, `app-release.apk` @ `60271be`):** Captured and visually inspected 20 screenshots covering Home, Component Drawer, Overflow Menu, Starter Labs, Lab 05 canvas (expanded/collapsed/panned), Device Action Pill, IOS CLI (idle + soft keyboard), Quick Config, Live Tables, PC Desktop (Home, IP Config, Web Browser), Server Desktop, Landscape Simulation Mode + Animated Envelopes, Event List, PDU Inspector (`OSI Model` + `Outbound PDU`), Autosave Restore Dialog, Launcher Icon, and Dark Mode.
- **Cisco Packet Tracer 9.0.1 Visual & Offline Spec Audit:** Captured live PT 9.0.1 desktop workspace via `qoder-computer-use_mcp.get_window_state` (`1428×768` WGC capture + 68-node UIA tree) and audited `help/default/{timeConstants,portConstants,model_layer1..7,CLI_routerIOS15,CLI_switchIOS}.htm` + `languages/default.ts`.
- **REA Static APK Audit (`app-release.apk`, SHA-256 `b651d1230833776d218c6e7e1c5e2f9e2c7877a118105021c09aa8fc454c604c`, `54,027,839` bytes):**
  - `rea.inspect_apk_signature` (Evidence `ev_121f141d...`): APK Signature Scheme V2 valid (`1` signer, `self_consistent: true`, `v1_only: false`).
  - `rea.audit_release_exposure` (Evidence `ev_64727e44...`): `exposed: 0`, `no_exposure_observed_in_assessed_checks: true` (Note: `android.manifest` was `not_assessed` in REA due to JADX not configured; verified directly via `aapt2 dump permissions` confirming zero `INTERNET` permission).
- **Explicit Out-of-Scope (Deferred Beyond `v1.1.0-beta`):** `.pkt` binary parsing (clean-room legal boundary), wireless/IoT/physical rack view, EIGRP/BGP/IPv6/HSRP/VTP/EtherChannel/PPP-CHAP (documented in backlog for `v1.2`), and external network access.

**Global Constraints:**
1. **Clean-Room & Offline Purity:** Zero copied Cisco binaries, icons, `.pkt` loaders, or verbatim Cisco banners. Zero `android.permission.INTERNET` in `apps/android_packet_tracer/android/app/src/main/AndroidManifest.xml`.
2. **Strict TDD:** Every bug fix and feature begins with a failing unit/widget/integration test that proves the defect before modifying production code.
3. **Closed-Loop Discipline:** Every Loop ends with `dart run tool/check.dart` AND an on-emulator visual/SQA loop gate. If ANY visual defect, overlap, clipping, analyzer warning, or test failure appears, fix and re-run the loop gate before proceeding.
4. **Windows Shell Hygiene:** Quote paths containing spaces (`"c:\Users\MSI\Downloads\packet tracer"`); use `;` instead of `&&` in Windows PowerShell 5.1; keep temporary screenshots strictly inside the conversation scratch directory (never commit temporary artifacts to git).

**Review Focus:**
- Verify ZERO widget occlusion across `360×800`, `412×915`, and `800×360` at `TextScaler.linear(1.0..2.0)` in Light and Dark themes (`FAB` vs `SimulationBar`, `FAB` vs `_DeviceActionPill`, `SnackBar` vs `SimulationBar`, bottom-sheet headers vs status bar).
- Verify `WorkspaceController` idle rebuild budget (zero 20 Hz full-Scaffold rebuilds when idle; `adb shell uiautomator dump` must reach idle state cleanly).
- Verify ACL, NAT/PAT, Port Security, and SSH obey real Cisco IOS evaluation order (ingress ACL → NAT inside→outside / outside→inside → routing → egress ACL; implicit `deny any`; STP IEEE 802.3 + 802.2 LLC framing).
- Verify every new `.apt.json` field (`acls`, `natRules`, `portSecurity`, `sshUsers`, `scenarios`) round-trips cleanly AND loads older `v1.0.0-beta` `.apt.json` files with backward-compatible defaults.

---

## Defect & Gap Ledger (Evidence-Backed Baseline)

### A. Live-Observed UI/UX & Performance Defects (26 Items)

| ID | Sev | Location | Evidence / Observed Behavior | Target Loop |
|---|---|---|---|---|
| **UX-01** | **P0** | `main.dart:648-658`, `simulation_bar.dart` | `SimulationBar` sits inside `body: Column` instead of `Scaffold.bottomNavigationBar`, so `+ Devices` FAB sits directly ON TOP of `Simple PDU`, hides `+30s` & clock in Realtime Mode, and completely hides `Events`, speed slider, and playback buttons in Simulation Mode (even after scrolling all the way right!). | Loop 1 |
| **UX-02** | **P0** | `workspace_controller.dart:36-39, 79-96`, `topology_canvas.dart:577-582, 695` | `Timer.periodic(50ms)` calls `notifyListeners()` 20×/sec forever even on an empty canvas, rebuilding the entire `Scaffold` and running 2,400 `canvas.drawCircle` calls × 20 Hz = **48,000 draw calls/sec** while idle. Drains battery and causes `adb shell uiautomator dump` to fail with `ERROR: could not get idle state.` | Loop 1 |
| **UX-03** | **P0** | `main.dart:150-158, 162, 194` | `showModalBottomSheet` for `ComponentDrawerSheet`, `PortPickerSheet`, and `CableInspectSheet` omits `useSafeArea: true` and `showDragHandle: true`, causing `"Add Device or Cable"` header to collide directly under the Android 15/16 status bar (`3:15` clock). | Loop 1 |
| **UX-04** | **P0** | `topology_canvas.dart:161`, `assets/labs/01..05.apt.json` | No auto-fit (`fitToTopology()`) on lab load and no Zoom In/Out/Fit controls. All 5 Starter Labs span `x=40..520` and clip right-side devices (`Web-DNS`, `PC1`, `PC-Eng`) and sticky notes off-screen on a 412dp portrait phone. | Loop 1 |
| **UX-05** | **P1** | `topology_canvas.dart:278-304, 471-557` | `_DeviceActionPill` overflows horizontally on portrait phones (clipping `"Connect"` and half of the red Delete trash icon with no scroll cue) and collides with the `+ Devices` FAB. | Loop 1 |
| **UX-06** | **P1** | `main.dart:470-475` | Default `SnackBar` completely covers `SimulationBar` for 4 seconds right after loading a Starter Lab whose Step 1 says `"Press +30s twice"`. | Loop 1 |
| **UX-07** | **P1** | `topology_canvas.dart:603-615`, `tool/generate_labs.dart` | `_drawPortLabel` always offsets `(0, -14)` upward; on parallel STP cables (`SW0-Root ↔ SW1`), lower link's `Fa0/2` collides with upper cable's amber dot, while Lab 05's top sticky note overlaps `SW0-Root` and covers `Fa0/1`. | Loop 1 |
| **UX-08** | **P1** | `ios_terminal_sheet.dart:235-248, 267-290` | CLI `TextField` does not auto-focus when sheet opens (typing immediately does nothing); 80-column IOS tables (`show spanning-tree`, `show ip route`) wrap mid-line breaking column alignment; no font-size (`A-`/`A+`), wrap toggle, or Copy Output control. | Loop 1 |
| **UX-09** | **P1** | `simulation_bar.dart:27-36` | In Landscape mode, `SimulationBar` shrinks to wrap-content width leaving awkward white side gaps instead of spanning full width, and Landscape chrome (`AppBar` + `Lab Instructions` + `Action Pill` + `SimulationBar`) eats ~55% of screen height. | Loop 1 |
| **UX-10** | **P1** | `main.dart:490-539` | AppBar title truncates to `"Android Packet T..."` / `"05 — Redundant ..."` because 4 unlabeled icon actions crowd phone width; `New Lab` and `Starter Labs` wipe dirty unsaved labs without confirmation. | Loop 1 |
| **UX-11** | **P1** | `main.dart` (empty canvas) | First-run blank canvas shows only faint dots with zero onboarding CTA (no prompt to open Starter Labs or add a device). | Loop 1 |
| **UX-12** | **P1** | `event_list_drawer.dart`, `pdu_inspector_sheet.dart`, `cable_inspect_sheet.dart`, `port_picker_sheet.dart`, `topology_canvas.dart` | Raw internal IDs (`sw0`, `r1`, `copperStraight`) shown to users instead of friendly hostnames (`SW0-Root`, `R1`) and cable names (`Copper Straight-Through`). `EventListDrawer` also lacks an `X` close button and packet info/port column. | Loop 1 |
| **UX-13** | **P1** | `device_tables_sheet.dart:27-35, 73` | Scrollable `TabBar` has 52dp dead left gap (`TabAlignment.startOffset` default); L2 Switch opens on empty `ARP` tab and shows irrelevant `Routing` tab while clipping `STP` off-screen. | Loop 1 |
| **UX-14** | **P1** | `device_config_sheet.dart:299-332, 337-385, 465-499` | Switch Quick Config lacks Access VLAN selector, Trunk Allowed VLANs, existing VLAN list display, and Catalyst 3560 `no switchport` toggle; dark Equivalent IOS Commands footer lacks bottom safe-area padding. | Loop 1 |
| **UX-15** | **P1** | `pdu_inspector_sheet.dart:92-160`, `link_frame.dart:72-83` | `OSI Model` tab shows disabled grey Layers 7–5 first in Landscape (active layer scrolled off bottom). **Technical accuracy bug:** `EthernetFrame` renders STP BPDUs as `Ethernet II / Type 0x4242` instead of IEEE 802.3 + 802.2 LLC (`DSAP=0x42, SSAP=0x42, Ctrl=0x03`) and CDP/DTP as LLC/SNAP (`OUI=0x00000C`). | Loop 1 |
| **UX-16** | **P1** | `android/app/src/main/res/mipmap-*` | App ships with the default Flutter logo launcher icon instead of a custom clean-room Android Adaptive Launcher Icon. | Loop 1 |
| **UX-17** | **P2** | `component_drawer_sheet.dart`, `device_icons_painter.dart`, `topology_canvas.dart` | Identical icons for `1941`/`2911` and all cable types (no model badges or PT-style cable glyphs); `Cables` filter chip hidden off-screen; dark-mode sticky notes are harsh neon `#FFF59D` and PC monitor icon has low contrast against `#121212` canvas; inconsistent rounded vs square modal sheet corners; no Light/Dark theme switch or Workspace List dialog; autosave dialog omits lab name & device count. | Loop 1 |

### B. Deferred Review & Protocol / Edge-Case Defects (13 Items — Loop 2)

| ID | Sev | Location | Root Cause |
|---|---|---|---|
| **EC-01** | **P1** | `dns_module.dart:137-138`, `tcp_http_module.dart:270-271, 334-335` | Only 1 retry (`600ms`/`700ms`); 2+ router cold-ARP paths exhaust retries warming intermediate ARP tables before L4/L7 packet reaches destination. |
| **EC-02** | **P1** | `ospf_module.dart:376-440` | Changing `router-id` or adding a higher Loopback after OSPF starts leaves stale old self-LSA in `dev.runtime.ospf.lsdb`. |
| **EC-03** | **P1** | `lab_storage_service.dart:95-99, 139-145` | `loadFromJsonString` discards `doc.scenarios`; `pickAndImportLab` lacks file-size cap and `try/catch` around `utf8.decode` (crashes on binary `.pkt` / image selection); `exportToFile` writes only to private app storage without SAF export option. |
| **EC-04** | **P1** | `device_config_sheet.dart:80-115, 255` | `_dispatchConfig` feeds commands into `line con 0` `Password:` prompt if console login is enabled; Catalyst 3560 L2 switchports show IPv4 inputs without `no switchport`. |
| **EC-05** | **P1** | `pc_desktop_sheet.dart:295, 442-447, 548` | `_IpConfigView._requestDhcp` & `_WebBrowserView._go` do not catch `SimulationOverloadException`; `_WebBrowserView` stays stuck at `'Waiting...'` in Simulation Mode because it doesn't subscribe to `job.onDone`; `_HostPromptView._submit` doesn't call `markDirty()`. |
| **EC-06** | **P1** | `simulation_engine.dart`, `stp_module.dart`, `cdp_module.dart`, `dtp_module.dart` | Switches record and animate orange `STP` envelopes flying onto `pc`/`server` ports in Simulation Mode even though hosts don't run STP (`s14b_sim_step.png`). |
| **EC-07** | **P1** | `simulation_engine.dart`, `workspace_controller.dart` | Deleting a device or disconnecting a cable mid-ping / mid-DHCP / mid-HTTP / mid-Simulation leaves dangling active envelopes or stale jobs; no `Constant Delay` toggle (`CBaseSimulationPanel`). |
| **EC-08** | **P2** | `network_types.dart:24-29` | `Ipv4Address.parse` accepts leading-zero octets (`'01'` parses as `1`) and `+` signs (`'+1'`). |
| **EC-09** | **P2** | `dhcp_module.dart:480` | `_allocateIp` ignores `pool.maxUsers` limit against active pool leases. |
| **EC-10** | **P2** | `config_commands.dart` (`banner motd`) | Only strips single-character delimiters (`#msg#`) while `CiscoRunningConfigRenderer` outputs `^Cmsg^C`, breaking paste-back round-trips. |
| **EC-11** | **P2** | `arp_module.dart` / `ipv4_module.dart` | No duplicate IPv4 address detection warning on LAN (Gratuitous ARP conflict check). |
| **EC-12** | **P2** | `packages/vendor_cisco/test/ios/rip_routing_test.dart` | Split-horizon test checks `r1.runtime.rip.learned` indirectly instead of inspecting R2's actual outbound `RipPacket`. |
| **EC-13** | **P2** | `pc_desktop_sheet.dart:125-138` | `Server` desktop hides `Terminal` tile (cannot open RS-232 console session even if wired with Console cable) and `IP Config` lacks subnet-mask auto-fill trigger when editing via paste/blur. |

### C. High-Impact Missing Course Features vs. Packet Tracer 9.0.1 (Loop 3)

1. **Standard & Extended IPv4 ACLs** (`access-list`, `ip access-list standard|extended`, `ip access-group in|out`, `show access-lists` with live match counters + OSI L3/L4 PDU drops).
2. **Static NAT & PAT Overload** (`ip nat inside|outside`, `ip nat inside source static`, `ip nat inside source list <acl> interface <if> overload`, `show ip nat translations|statistics`, `clear ip nat translation *` + OSI NAT step).
3. **Switch Port Security + `err-disabled`** (`switchport port-security [maximum|mac-address [sticky]|violation protect|restrict|shutdown]`, `show port-security [interface]`, recovery via `shutdown` + `no shutdown`).
4. **SSH Server + PC Desktop `Telnet / SSH Client` + Console RS-232 Dialog** (`ip domain-name`, `username ... secret|password`, `crypto key generate rsa`, `ip ssh version 2`, `transport input ssh|telnet|all`, `login local`, `ssh -l <user> <ip>`).
5. **DHCP Relay, OSPF Tuning & Essential `show` + Pipe Filters** (`ip helper-address`, `ip ospf cost`, `ip ospf priority`, `show interfaces switchport`, `show interfaces status`, `show cdp neighbors detail`, `show ip ospf database`, `show ip ospf interface`, `show ip dhcp pool`, `show ip protocols`, `copy startup-config running-config`, `ip host`, and `| include|exclude|section|begin` pipe filtering on all `show` commands).
6. **Persistent Scenario PDU Dock + Complex PDU Creator + Starter Labs 06 & 07** (PT-style bottom/collapsible Scenario strip showing `Fire | Status | Src -> Dst | Type | Delete` even in Realtime Mode; Complex PDU sheet for ICMP/TCP/UDP/DNS/HTTP; Lab 06 NAT/PAT & ACLs + Lab 07 Port Security & SSH).

---

## LOOP 1: P0 Visual UI/UX Fixes, Mobile Ergonomics, Auto-Fit & Idle Performance

### Task 1.1: Eliminate 20 Hz Idle Rebuilds & 48k `drawCircle`/sec Canvas Churn (UX-02)

**Files:**
- Modify: `packages/sim_core/lib/src/engine/simulation_engine.dart`
- Modify: `apps/android_packet_tracer/lib/state/workspace_controller.dart`
- Modify: `apps/android_packet_tracer/lib/canvas/topology_canvas.dart`
- Modify: `apps/android_packet_tracer/lib/simulation/simulation_bar.dart`
- Test: `apps/android_packet_tracer/test/state/workspace_controller_test.dart`
- Test: `apps/android_packet_tracer/test/hardening/layout_and_perf_test.dart`

- [ ] **Step 1 (Red):** Add failing test `empty_workspace_does_not_rebuild_scaffold_on_realtime_ticks` in `apps/android_packet_tracer/test/state/workspace_controller_test.dart` asserting that ticking an empty `WorkspaceController` 20 times emits `0` `ChangeNotifier` notifications, and that ticking an active topology with no state mutations emits `0` topology notifications while `clockMsNotifier.value` advances cleanly.
- [ ] **Step 2:** Run `flutter test test/state/workspace_controller_test.dart` in `apps/android_packet_tracer` and confirm failure.
- [ ] **Step 3 (Green):**
  - In `SimulationEngine`, add `int _stateRevision = 0; int get stateRevision => _stateRevision;` and increment `_stateRevision++` whenever an event executes (`_drainDueEvents`), `sendSimplePdu`, `stepForward`, `stepBackward`, `resetSimulation`, `powerCycleAll`, or a link/runtime table changes.
  - In `WorkspaceController`:
    - Add `final ValueNotifier<int> clockMsNotifier = ValueNotifier<int>(0);` (dispose it in `dispose()`).
    - In `_onRealtimeTick()`: return immediately if `topology.devices.isEmpty`! Otherwise capture `prevRev = engine.stateRevision`, run `engine.tick(50)`, update `clockMsNotifier.value = engine.clockMs` only when `(engine.clockMs ~/ 200) != (prevClock ~/ 200)`, and call `notifyListeners()` **only** if `engine.stateRevision != prevRev` or `overloadWarning` changed!
    - Expose `int get paintRevision => _paintRevision;` incremented on every `notifyListeners()` call.
  - In `SimulationBar`, wrap ONLY the `${clockSec}s` clock label in `ValueListenableBuilder<int>(valueListenable: controller.clockMsNotifier, ...)` so ticking the clock never rebuilds the entire `Scaffold` or `TopologyCanvas`.
  - In `TopologyCanvas._TopologyLinksPainter`:
    - Precompute static `Float32List` grid points once (`static final Float32List _gridPoints = _buildGridPoints();`) and draw them in **one single GPU call** via `canvas.drawRawPoints(PointMode.points, _gridPoints, gridPaint)`!
    - Pass `required int revision` into `_TopologyLinksPainter` and implement `shouldRepaint` as `old.revision != revision || old.showPortLabels != showPortLabels || old.colorScheme != colorScheme`.
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify `100%` pass.
- [ ] **Step 5:** Commit: `perf(ui): eliminate idle 20Hz scaffold rebuilds and batch canvas dot grid`

### Task 1.2: Fix FAB / `SimulationBar` / Action Pill / SnackBar Collisions & Responsive Landscape Bar (UX-01, UX-05, UX-06, UX-09)

**Files:**
- Modify: `apps/android_packet_tracer/lib/main.dart`
- Modify: `apps/android_packet_tracer/lib/simulation/simulation_bar.dart`
- Modify: `apps/android_packet_tracer/lib/canvas/topology_canvas.dart`
- Test: `apps/android_packet_tracer/test/simulation/simulation_controls_test.dart`
- Create: `apps/android_packet_tracer/test/sqa/layout_geometry_sqa_test.dart`

- [ ] **Step 1 (Red):** Create `apps/android_packet_tracer/test/sqa/layout_geometry_sqa_test.dart` with geometry-intersection tests at `Size(360, 800)`, `Size(412, 915)`, and `Size(800, 360)`:
  - `fab_never_overlaps_simulation_bar_in_realtime_or_simulation_mode`: computes `tester.getRect(find.byType(FloatingActionButton))` and `tester.getRect(find.byType(SimulationBar))` and asserts `!fabRect.overlaps(barRect)` AND asserts `SimulationBar` spans full screen width (`barRect.width == screenWidth`).
  - `simulation_mode_events_and_step_buttons_are_visible_and_hittable_without_scrolling`: switches to `SimMode.simulation` on `360×800` portrait and asserts `Step Back`, `Play`, `Step Forward`, `Reset Simulation`, and `Events` are all inside viewport bounds (`rect.right <= 360`) and not occluded by FAB.
  - `selected_device_action_pill_never_overlaps_fab_and_delete_button_is_visible`: selects a Catalyst 2960 switch on `360×800` portrait and asserts `CLI`, `Config`, `Tables`, `Connect`, and `Delete Device` are all visible on-screen with zero FAB overlap.
- [ ] **Step 2:** Run `flutter test test/sqa/layout_geometry_sqa_test.dart` and confirm all 3 fail on current layout.
- [ ] **Step 3 (Green):**
  - Move `SimulationBar` out of `Scaffold.body`'s `Column` into `Scaffold.bottomNavigationBar:` in `main.dart` (so Flutter's `Scaffold` natively docks the FAB and floating SnackBars **above** `SimulationBar`!).
  - Change `_showMessage` and `_handleDeleteDevice` SnackBars in `main.dart` to `behavior: SnackBarBehavior.floating`.
  - Hide `floatingActionButton` in `main.dart` whenever `_controller.selectedDeviceId != null` (since the selected-device action bar owns the bottom focal zone; tapping canvas background or an `X` dismiss button on the pill restores `+ Devices`).
  - Redesign `SimulationBar` (`width: double.infinity`) to be cleanly full-width and responsive:
    - **Portrait Simulation Mode (2 compact rows inside bottom bar):**
      - Row 1: `SegmentedButton(Realtime | Simulation)` + `Simple PDU` chip + `Events` button with count badge (all fitting cleanly on `360dp`!).
      - Row 2: `Step Back`, `Play/Pause`, `Step Forward`, `Reset`, compact speed cycle button (`0.5×` / `1.0×` / `2.0×` / `3.0×` instead of wide slider stealing 90dp!), and `Constant Delay` icon toggle.
    - **Portrait Realtime Mode (1 full-width row):** `SegmentedButton(Realtime | Simulation)` + `Simple PDU` compact icon-chip + `+30s` button + live clock (`ValueListenableBuilder`).
    - **Landscape Mode (both modes):** Compact single full-width bar (`padding vertical: 4`) + compact AppBar (`toolbarHeight: 44` in landscape) so canvas gets maximum vertical area.
  - Redesign `_DeviceActionPill` (`topology_canvas.dart`) so on narrow phones (`< 480dp`) it renders compact icon+label buttons (`CLI`, `Config`, `Tables`, `Wire`, plus red `Delete` icon and dismiss `X`) using `FittedBox` / compact padding (`horizontal: 6`) so **all 5 actions fit simultaneously on 360dp with zero clipping**.
- [ ] **Step 4:** Run `flutter test test/sqa/layout_geometry_sqa_test.dart` and `dart run tool/check.dart`; verify all pass.
- [ ] **Step 5:** Commit: `fix(ui): move SimulationBar to bottomNavigationBar and eliminate FAB/action-pill overlaps`

### Task 1.3: Fix Modal Sheet Safe-Areas, Unified M3 Chrome, Empty-State Onboarding & AppBar Ergonomics (UX-03, UX-10, UX-11, UX-16, UX-17)

**Files:**
- Modify: `apps/android_packet_tracer/lib/main.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/component_drawer_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/port_picker_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/cable_inspect_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/terminal/ios_terminal_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/desktop/pc_desktop_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/labs/starter_labs_sheet.dart`
- Create: `apps/android_packet_tracer/lib/sheets/workspace_list_sheet.dart`
- Create: `tool/generate_launcher_icons.dart` (generates clean-room adaptive PNG/vector launcher icons into `android/app/src/main/res/mipmap-*` & `drawable/`)
- Test: `apps/android_packet_tracer/test/sqa/layout_geometry_sqa_test.dart`

- [ ] **Step 1 (Red):** Add failing widget tests in `layout_geometry_sqa_test.dart`:
  - `component_drawer_respects_top_status_bar_safe_area`: simulates Android 15/16 `MediaQueryData(padding: EdgeInsets.only(top: 48, bottom: 24))`, opens `ComponentDrawerSheet`, and asserts `tester.getRect(find.text('Add Device or Cable')).top >= 48`.
  - `empty_workspace_shows_onboarding_cta_and_opens_starter_labs`: verifies empty canvas renders `"Load a Starter Lab"` and `"Add Device"` CTAs and hides them once a device is placed.
  - `new_lab_and_starter_labs_prompt_before_discarding_dirty_topology`: marks controller dirty, invokes `New Lab`, and asserts confirmation dialog appears before wiping topology.
- [ ] **Step 2:** Run `flutter test test/sqa/layout_geometry_sqa_test.dart` and confirm failures.
- [ ] **Step 3 (Green):**
  - Centralize a helper `_showAppBottomSheet<T>(...)` in `main.dart` enforcing `useSafeArea: true`, `isScrollControlled: true`, `clipBehavior: Clip.antiAlias`, and consistent M3 top radius (`RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)))`) across ALL 9 modal sheets!
  - Shorten default AppBar title to `'Packet Tracer Beta'` (full name in About dialog & Android launcher label); give menu items leading icons; add **Theme Mode** (`System / Light / Dark` via `ValueNotifier<ThemeMode>` on `AndroidPacketTracerApp`) and **Workspace List** (tabular list of all devices + IP/model + links + status, matching PT 9.0.1's `Show Workspace List`!).
  - Add confirmation dialog before `New Lab` or loading a Starter Lab when `_controller.isDirty == true`.
  - Enrich the `Restore Previous Lab?` dialog with parsed lab title & device count from autosave JSON.
  - Add an **Empty Workspace Onboarding Card** centered over the empty canvas (`"Build or Explore a Network"`, primary button `Browse Starter Labs`, tonal button `Add First Device`).
  - In `ComponentDrawerSheet`: render distinct model badges (`1941`, `2911`, `2960`, `3560`) on device icons and distinct PT-inspired clean-room cable glyphs (`⚡` amber Auto, solid charcoal Straight-Through, dashed Crossover, sky-blue Console, crimson zigzag Serial DCE); make `Cables` filter chip immediately visible (`All | Devices | Cables` or compact chips so all 6 fit/show scroll fade).
  - Run `tool/generate_launcher_icons.dart` to replace all default Flutter launcher icons (`mipmap-mdpi..xxxhdpi` + adaptive `mipmap-anydpi-v26/ic_launcher.xml` with clean-room cyan/navy network topology vector emblem).
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify all pass.
- [ ] **Step 5:** Commit: `feat(ui): fix sheet safe-areas, onboarding CTA, theme toggle, workspace list, and custom launcher icon`

### Task 1.4: Canvas Auto-Fit, Zoom Controls, Parallel Port Labels, Friendly Hostnames & Starter Lab Layout Fixes (UX-04, UX-07, UX-12, UX-17)

**Files:**
- Modify: `apps/android_packet_tracer/lib/canvas/topology_canvas.dart`
- Modify: `apps/android_packet_tracer/lib/canvas/device_icons_painter.dart`
- Modify: `apps/android_packet_tracer/lib/simulation/event_list_drawer.dart`
- Modify: `apps/android_packet_tracer/lib/simulation/pdu_inspector_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/cable_inspect_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/port_picker_sheet.dart`
- Modify: `tool/generate_labs.dart` + regenerate `apps/android_packet_tracer/assets/labs/01..05.apt.json`
- Test: `apps/android_packet_tracer/test/labs/starter_labs_test.dart`
- Test: `apps/android_packet_tracer/test/canvas/topology_and_wiring_test.dart`

- [ ] **Step 1 (Red):**
  - Add failing test `starter_lab_notes_never_overlap_devices_or_each_other` in `starter_labs_test.dart` validating bounding-box separation (`Rect.inflate(8)`) across all 5 starter labs.
  - Add failing test `topology_canvas_auto_fits_loaded_lab_into_portrait_viewport` in `topology_and_wiring_test.dart` loading Lab 05 on `360×800` and verifying ALL 4 devices (`PC0`, `SW0-Root`, `SW1`, `Web-DNS`) have on-screen transformed coordinates inside `[0..360] × [0..canvasHeight]`.
  - Add failing test verifying `EventListDrawer`, `PduInspectorSheet`, and `CableInspectSheet` display friendly hostnames (`SW0-Root`) and cable names (`Copper Straight-Through`) rather than raw `sw0` / `copperStraight`.
- [ ] **Step 2:** Run failing tests and confirm red.
- [ ] **Step 3 (Green):**
  - Add a monotonic `int viewportFitGeneration` counter on `WorkspaceController` (incremented inside `replaceTopology` and `requestFitToScreen()`).
  - In `TopologyCanvas`, compute the exact bounding box of all devices + notes on `viewportFitGeneration` change (and on first layout with non-empty topology) and set `_transform.value` to center & fit the topology cleanly with `32dp` margin (clamped within `[0.45, 1.25]`).
  - Add a compact translucent **Canvas Zoom Mini-Bar** (top-right corner: `Fit`, `+`, `-`) — zero interference with devices or bottom bar!
  - Fix `_TopologyLinksPainter` parallel-cable port label placement: pass each link's parallel-shift sign (`-1`, `0`, `+1`) and offset port labels along the **outward perpendicular normal** (`±16dp`) so parallel links' `Fa0/1` and `Fa0/2` labels never collide!
  - Add dark-mode adaptive styling: high-contrast subtle light rim/screen glow on `DeviceRoleIcon` for `PC` in dark mode; dark-mode toned sticky notes (`#3A3316` fill, `#C9A227` border, `#FFF5CC` text) when `Theme.of(context).brightness == Brightness.dark`.
  - Add helper `String friendlyDeviceName(Topology topo, String id)` and `String friendlyCableName(CableType c)` in `workspace_controller.dart` and wire them into `EventListDrawer` (also add `X` close button + short summary/port subtitle!), `PduInspectorSheet`, `CableInspectSheet`, `PortPickerSheet`, and `TopologyCanvas` wiring prompt!
  - Update `tool/generate_labs.dart` note coordinates (especially Lab 05 `note_1` shifted cleanly above `SW0-Root`/`SW1` at `y=15` with `SW0-Root`/`SW1` at `y=155`, and Lab 02/03/04 notes spaced cleanly outside device boxes) and regenerate `assets/labs/01..05.apt.json`.
- [ ] **Step 4:** Run `dart run tool/check.dart` and confirm all pass.
- [ ] **Step 5:** Commit: `feat(canvas): auto-fit labs, zoom controls, outer-normal port labels, dark-mode contrast, and friendly names`

### Task 1.5: Polish IOS CLI, Quick Config, Live Tables & PDU Inspector + IEEE 802.3/LLC STP Header Accuracy (UX-08, UX-13, UX-14, UX-15)

**Files:**
- Modify: `packages/sim_core/lib/src/pdu/link_frame.dart`
- Modify: `apps/android_packet_tracer/lib/terminal/ios_terminal_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/device_config_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/device_tables_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/simulation/pdu_inspector_sheet.dart`
- Test: `packages/sim_core/test/engine/simulation_mode_pdu_test.dart`
- Test: `apps/android_packet_tracer/test/terminal/terminal_and_desktop_test.dart`
- Test: `apps/android_packet_tracer/test/sheets/config_and_tables_sheet_test.dart`
- Test: `apps/android_packet_tracer/test/simulation/pdu_inspector_sheet_test.dart`

- [ ] **Step 1 (Red):**
  - In `simulation_mode_pdu_test.dart`, add failing test `stp_and_cdp_frames_render_ieee_802_3_llc_headers_not_ethernet_ii` asserting STP `toSectionedHeaderFields()` contains `'IEEE 802.3'` + `'802.2 LLC'` (`DSAP: 0x42`, `SSAP: 0x42`, `Control: 0x03`) and CDP/DTP contain `'802.2 LLC / SNAP'` (`OUI: 0x00000C`), NOT `'Ethernet II'`.
  - In `terminal_and_desktop_test.dart`, add failing tests for CLI input auto-focus on open, font-size `A-`/`A+` controls, horizontal scroll / wrap toggle, and `Copy` action.
  - In `config_and_tables_sheet_test.dart`, add failing tests verifying Catalyst 2960 `DeviceTablesSheet` omits `Routing`, defaults to `MAC Table`, and uses `TabAlignment.start`; and Catalyst 2960 `DeviceConfigSheet` shows Access VLAN selector + existing VLANs list.
- [ ] **Step 2:** Run failing tests and confirm red.
- [ ] **Step 3 (Green):**
  - Update `EthernetFrame.toSectionedHeaderFields()` in `link_frame.dart`:
    - When `payload.protocolType == ProtocolType.stp`: emit `'IEEE 802.3'` (`Destination MAC`, `Source MAC`, `Length`, `FCS`) + `'IEEE 802.2 LLC'` (`DSAP: 0x42 (STP)`, `SSAP: 0x42 (STP)`, `Control: 0x03`).
    - When `payload.protocolType == ProtocolType.cdp || payload.protocolType == ProtocolType.dtp`: emit `'IEEE 802.3'` + `'IEEE 802.2 LLC / SNAP'` (`DSAP: 0xAA`, `SSAP: 0xAA`, `Control: 0x03`, `OUI: 0x00000C (Cisco)`, `PID: 0x2000 / 0x2004`).
    - All other Ethernet frames remain `'Ethernet II'`.
  - In `IosTerminalSheet`:
    - Request focus in `initState` post-frame callback (`if (!widget.embedded) _focus.requestFocus()` — guarded behind a `bool autoFocus = true` parameter so widget tests stay clean if needed).
    - Add header controls: `A-` / `A+` font-size (`9.5..16.0`, default `11.5` so 80-col IOS tables fit crisply!), `Wrap / Scroll` toggle (default horizontal-scrollable monospace block so `show spanning-tree` / `show ip int br` NEVER break columns!), and `Copy` (copies scrollback to clipboard with SnackBar feedback).
  - In `DeviceConfigSheet`:
    - For switches: display current Access VLAN dropdown (`1` + all defined VLANs) when mode is Access; display Trunk Native VLAN / Allowed VLANs when mode is Trunk; render existing VLAN database chips below the `Add` row (with delete button for VLAN > 1); for Catalyst 3560 (`DeviceRole.l3Switch`) add `Routed Port (no switchport)` switch that toggles L2 vs L3 cleanly and hides IP fields while port is L2 switchport!
    - Wrap the bottom dark `Equivalent IOS Commands` container cleanly with `SafeArea(top: false)`.
  - In `DeviceTablesSheet`:
    - Set `tabAlignment: TabAlignment.start` on `TabBar`.
    - Role-tailored tab order: L2 Switch → `MAC Table`, `STP`, `VLANs`, `CDP`, `ARP` (no `Routing`/`OSPF`); Router → `Routing`, `ARP`, `OSPF`, `CDP` (plus `DHCP` / `NAT` in Loop 3); L3 Switch → `Routing`, `MAC Table`, `VLANs`, `STP`, `ARP`, `OSPF`, `CDP`; PC/Server → `ARP`, `Routing`.
  - In `PduInspectorSheet`:
    - Auto-scroll/highlight active OSI layers (`_selectedIdx` starts on first active step; in Landscape use a side-by-side 2-pane split: left scrollable In/Out layers, right Layer Details / Challenge Me card so active details are ALWAYS immediately visible without scrolling past empty Layers 7–5!).
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify all pass.
- [ ] **Step 5:** Commit: `feat(ux): polish CLI wrap/zoom/autofocus, switch Quick Config, role-aware Tables, and 802.3 LLC PDU headers`

### 🔁 LOOP 1 CLOSED-LOOP VERIFICATION GATE (MANDATORY)
- [ ] Run `dart run tool/check.dart` — require **0 analyzer issues, 100% tests PASS**.
- [ ] Build APK (`flutter build apk --release`) and install on `Medium_Phone_API_36.1` (`adb install -r`).
- [ ] Verify `adb shell uiautomator dump /sdcard/ui_gate1.xml` succeeds with **0 idle-state timeout errors**!
- [ ] Capture and visually inspect via `read_file` ALL 12 screens:
  1. Empty Home (Onboarding CTA + full-width `SimulationBar` + zero FAB overlap)
  2. Component Drawer (respects status bar, distinct icons/cable glyphs)
  3. Starter Lab 05 Portrait (auto-fitted, all 4 devices visible, zero note/port-label overlap)
  4. Device Selected Action Pill (all buttons visible, zero Delete clipping, FAB hidden)
  5. IOS CLI with keyboard + `show spanning-tree` (aligned columns, auto-focused)
  6. Quick Config on Catalyst 2960 (Access VLAN + VLAN list + bottom safe-area)
  7. Live Tables on Catalyst 2960 (opens on `MAC Table`, zero left gap)
  8. Simulation Mode Portrait (2-tier bar, `Step Forward` & `Events` 100% accessible!)
  9. Event List (friendly hostnames `SW0-Root`, close `X` button)
  10. PDU Inspector `OSI Model` + `Outbound PDU` (`IEEE 802.3` + `802.2 LLC DSAP 0x42`)
  11. Landscape Mode (full-width bar, spacious canvas, split-pane PDU Inspector)
  12. Dark Mode Portrait (toned sticky notes, crisp PC rim, zero contrast issues) + Android Home Screen custom launcher icon!
- [ ] **Loop Condition:** If ANY screenshot shows clipping, overlap, low contrast, or broken formatting → fix immediately and re-capture that screen until **12/12 PASS**.

---

## LOOP 2: Deferred Code-Review Fixes & Protocol / Persistence Edge-Case Hardening

### Task 2.1: Multi-Hop Cold-ARP Retries, OSPF RID Re-Election Cleanup, DHCP `maxUsers`, Strict IPv4 Parsing & Gratuitous ARP Conflict Check (EC-01, EC-02, EC-08, EC-09, EC-11)

**Files:**
- Modify: `packages/sim_core/lib/src/net/network_types.dart`
- Modify: `packages/sim_core/lib/src/modules/dns_module.dart`
- Modify: `packages/sim_core/lib/src/modules/tcp_http_module.dart`
- Modify: `packages/sim_core/lib/src/modules/ospf_module.dart`
- Modify: `packages/sim_core/lib/src/modules/dhcp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/arp_module.dart`
- Test: `packages/sim_core/test/review_regressions_test.dart`
- Test: `packages/sim_core/test/net/network_types_test.dart`

- [ ] **Step 1 (Red):** Add failing tests in `review_regressions_test.dart` & `network_types_test.dart`:
  - `two_router_cold_arp_dns_and_http_succeed_on_first_request`: PC → R1 → R2 → DNS/HTTP Server with completely empty ARP caches on all 4 devices; asserts single `startHttpGet('http://web.lab/index.html')` resolves DNS AND returns HTTP 200 without needing a warmup ping!
  - `ospf_router_id_change_purges_old_self_lsa_from_lsdb`: start OSPF on R1, converge, change `router-id` (or add higher Loopback), trigger refresh, assert old self-LSA is purged from `r1.runtime.ospf.lsdb`.
  - `dhcp_pool_enforces_max_users_cap`: configure pool with `maxUsers: 2`, request leases from 3 PCs, assert PC3 gets no lease (falls back to APIPA).
  - `ipv4_parse_rejects_leading_zeros_and_signs`: assert `Ipv4Address.tryParse('192.168.01.1') == null`, `'00.0.0.1' == null`, `'+1.2.3.4' == null`, while `'0.0.0.0'` and `'10.0.0.1'` remain valid.
  - `duplicate_ip_on_same_lan_flags_conflict`: assign `192.168.1.10` to both PC0 and PC1 on the same switch, trigger ARP/ping, assert conflict warning recorded on runtime/CLI log.
- [ ] **Step 2:** Run `dart test` in `packages/sim_core` and confirm all 5 new tests fail.
- [ ] **Step 3 (Green):**
  - `network_types.dart:24-30`: reject `p.isEmpty || (p.length > 1 && p.startsWith('0')) || !RegExp(r'^\d{1,3}$').hasMatch(p)` unconditionally.
  - `dns_module.dart:137-139` & `tcp_http_module.dart:270-272, 334-336`: schedule 4 staggered cold-ARP-resilient attempts (`0ms, 500ms, 1200ms, 2100ms`, timeout `4500ms` / `5000ms` for HTTP+DNS chain) so up to 3 cold-ARP router hops warm seamlessly.
  - `ospf_module.dart:376-440`: capture `prevRid = dev.runtime.ospf.electedRouterId`; if `prevRid != null && prevRid != selfRid`, remove `prevRid` from `dev.runtime.ospf.lsdb` and flush stale neighbors/re-flood cleanly.
  - `dhcp_module.dart:464-488`: count active bindings belonging to `pool` (`activeInPool`) excluding `clientMac`; if `activeInPool >= pool.maxUsers`, return `null` immediately!
  - `arp_module.dart`: when receiving an ARP request/reply whose sender IP equals one of our own local UP interfaces with a different MAC, record `dev.runtime.ipConflictWarning` (surfaced in CLI & Quick Config/IP Config banner!).
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify all pass.
- [ ] **Step 5:** Commit: `fix(sim_core): multi-hop cold ARP retries, OSPF RID cleanup, DHCP maxUsers, strict IPv4, and duplicate-IP check`

### Task 2.2: Simulation Engine Hygiene — Suppress Host STP/CDP/DTP Spam, Mid-Sim Mutation Guards & Constant Delay Toggle (EC-06, EC-07)

**Files:**
- Modify: `packages/sim_core/lib/src/engine/simulation_engine.dart`
- Modify: `packages/sim_core/lib/src/modules/stp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/cdp_module.dart`
- Modify: `packages/sim_core/lib/src/modules/dtp_module.dart`
- Modify: `apps/android_packet_tracer/lib/state/workspace_controller.dart`
- Test: `packages/sim_core/test/review_regressions_test.dart`
- Test: `apps/android_packet_tracer/test/state/workspace_controller_test.dart`

- [ ] **Step 1 (Red):** Add failing tests:
  - `switch_does_not_emit_stp_dtp_cdp_events_toward_pc_or_server_in_simulation_mode`: step Simulation Mode on Lab 05, assert zero `FrameEvent`s target `pc0` or `srv0` for STP/DTP/CDP (only switch↔switch / switch↔router ports!).
  - `deleting_device_or_disconnecting_cable_mid_simulation_clears_dangling_envelopes_without_crash`: launch Simple PDU in Simulation Mode, step once, delete destination device / disconnect cable, step forward 10× — assert zero exceptions and `activeEnvelopes` cleanly purged.
  - `constant_delay_mode_produces_deterministic_uniform_hop_timestamps`: enable `engine.constantDelay = true`, run Simple PDU across 2 switches, assert deterministic fixed per-hop delay.
- [ ] **Step 2:** Run failing tests and confirm red.
- [ ] **Step 3 (Green):**
  - Add `bool constantDelay = false;` on `SimulationEngine` (wired to the SimulationBar toggle from Loop 1).
  - In `StpModule`, `DtpModule`, and `CdpModule`: skip emitting outbound L2 control frames on ports whose peer is `DeviceRole.pc` or `DeviceRole.server` when `portFast` is enabled or peer is an end-host (matching PT's visual behavior so students aren't flooded with STP envelopes hitting PCs when inspecting ICMP/ARP/HTTP!).
  - In `WorkspaceController.deleteDeviceWithUndo` and `disconnectLink`: prune any `_activeEnvelopes` referencing the removed device/link, cancel pending `pendingPduSourceId` if it matches the deleted device, and notify engine so in-flight jobs fail gracefully without stale references.
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify all pass.
- [ ] **Step 5:** Commit: `fix(sim_core): suppress host STP/DTP/CDP spam, harden mid-sim mutations, and add constant delay`

### Task 2.3: CLI `banner motd ^C`, Console-Locked Quick Config, Scenario Restore, Binary Import Guard, PC Desktop Hardening & RIP Split-Horizon Test (EC-03, EC-04, EC-05, EC-10, EC-12, EC-13)

**Files:**
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart`
- Modify: `apps/android_packet_tracer/lib/storage/lab_storage_service.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/device_config_sheet.dart`
- Modify: `apps/android_packet_tracer/lib/desktop/pc_desktop_sheet.dart`
- Modify: `packages/vendor_cisco/test/ios/rip_routing_test.dart`
- Test: `apps/android_packet_tracer/test/storage/lab_storage_and_autosave_test.dart`
- Test: `apps/android_packet_tracer/test/desktop/server_and_browser_test.dart`
- Test: `apps/android_packet_tracer/test/sheets/config_and_tables_sheet_test.dart`

- [ ] **Step 1 (Red):** Add failing tests:
  - `banner_motd_round_trips_caret_c_delimiter_from_running_config` (pasting `banner motd ^CHello Lab^C` strips `^C` cleanly).
  - `lab_storage_restores_saved_scenarios_and_rejects_binary_or_oversized_files` (verifies `engine.simplePdus` restored on load; invalid UTF-8 binary bytes return friendly `'Unsupported or corrupted file (only .apt.json labs are supported).'` error without throwing).
  - `quick_config_succeeds_even_when_console_line_password_is_enabled` (sets `line con 0` `password cisco` + `login`, resets session, applies hostname via `DeviceConfigSheet`, verifies hostname updates!).
  - `web_browser_updates_reactively_in_simulation_mode_and_catches_overload` (initiates HTTP GET in Simulation Mode, steps engine, asserts Web Browser renders HTTP 200 automatically once response arrives!).
  - `rip_split_horizon_omits_learned_prefix_in_actual_outbound_rip_packet` (inspects R2's actual transmitted `RipPacket.entries` directly).
- [ ] **Step 2:** Run failing tests and confirm red.
- [ ] **Step 3 (Green):**
  - Update `config_commands.dart` `banner motd` handler to recognize `^C...^C` multi-character delimiter in addition to single-character delimiters (`#...#`, `$...$`).
  - Update `LabStorageService.loadFromJsonString` to reconstruct `SimplePduRecord` entries from `doc.scenarios` onto `controller.engine.simplePdus`; harden `pickAndImportLab` with `maxBytes = 10 * 1024 * 1024` check and `try/catch` around `utf8.decode`; add optional `saveAsFile` via `FilePicker.saveFile` with fallback to `appDir`.
  - Update `DeviceConfigSheet._dispatchConfig` / `_dispatchExec`: if `session.isAwaitingConsolePassword` (or `dialect.awaitingConsoleLogin`), authenticate transparently using `device.config.consolePassword` (just like PT's out-of-band Config tab!) before entering `enable` / `configure terminal`.
  - Update `PcDesktopSheet`:
    - Wrap `_IpConfigView._requestDhcp` and `_WebBrowserView._go` `engine.runUntil` in `try/catch (SimulationOverloadException)` surfacing a friendly overload message.
    - Subscribe `_WebBrowserView` to `job.onDone` / `controller` listener so stepping in Simulation Mode populates the rendered page live!
    - Call `widget.controller.markDirty()` inside `_HostPromptView._submit`.
    - Also show `Terminal` tile on `Server` if an `RS232` console cable is connected (or always show in a 5-tile grid!).
  - Upgrade `rip_routing_test.dart` to capture and assert directly on R2's outbound `RipPacket`.
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify `100%` pass.
- [ ] **Step 5:** Commit: `fix(edge-cases): banner ^C, scenario restore, safe binary import, console-locked config, and reactive browser`

### 🔁 LOOP 2 CLOSED-LOOP VERIFICATION GATE (MANDATORY)
- [ ] Run `dart run tool/check.dart` — require **0 analyzer issues, 100% tests PASS**.
- [ ] Rebuild & install APK on `Medium_Phone_API_36.1`; verify live on Lab 05 in Simulation Mode that **zero orange `STP` envelopes hit `PC0` or `Web-DNS`** and that `PC0 -> Web Browser -> http://web.lab.local/index.html` loads cleanly in BOTH Realtime and Simulation Mode!
- [ ] **Loop Condition:** If any protocol edge case or visual regression appears → fix and re-verify before starting Loop 3.

---

## LOOP 3: High-Impact Packet Tracer 9.0.1 Course Feature Parity

### Task 3.1: Standard & Extended IPv4 ACLs (Engine + CLI + PDU Inspector)

**Files:**
- Modify: `packages/sim_core/lib/src/model/device_config.dart` (add `AclRule`, `AccessListConfig`, `InterfaceConfig.aclIn` / `aclOut`, JSON serialization with empty defaults for v1.0 backwards compat)
- Modify: `packages/sim_core/lib/src/model/device_runtime.dart` (add live `Map<String, List<int>> aclHitCounts`)
- Create: `packages/sim_core/lib/src/modules/acl_evaluator.dart`
- Modify: `packages/sim_core/lib/src/modules/ipv4_module.dart` (enforce ingress & egress ACLs + emit OSI Layer 3/4 ACL permit/drop `OsiLayerStep`!)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` (`access-list`, `ip access-list standard|extended`, `permit`/`deny` submode, `ip access-group <id|name> in|out`)
- Modify: `packages/vendor_cisco/lib/src/ios/exec_commands.dart` (`show access-lists [id|name]`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_running_config.dart`
- Create: `packages/vendor_cisco/test/ios/acl_and_nat_test.dart`

- [ ] **Step 1 (Red):** Write failing tests in `acl_and_nat_test.dart`:
  - Standard numbered ACL (`access-list 10 deny 192.168.1.10 0.0.0.0`, `access-list 10 permit any`, `ip access-group 10 out`) blocks PC0 while permitting PC1, increments match counters in `show access-lists`, and records Layer 3 `OsiAction.drop` in `FrameEvent`.
  - Extended named ACL (`ip access-list extended BLOCK_HTTP`, `deny tcp any host 10.0.2.5 eq 80`, `permit ip any any`, `ip access-group BLOCK_HTTP in`) blocks HTTP while permitting ICMP ping!
  - Implicit `deny any` drops unmatched traffic when an ACL is bound to an interface; `no ip access-group` restores traffic.
- [ ] **Step 2:** Run `dart test test/ios/acl_and_nat_test.dart` in `packages/vendor_cisco` and confirm failure.
- [ ] **Step 3 (Green):** Implement `AclEvaluator`, config/runtime models, `Ipv4Module` ingress & egress hooks, IOS `std-nacl` / `ext-nacl` submodes (`Router(config-std-nacl)#` / `Router(config-ext-nacl)#`), `show access-lists`, and `CiscoRunningConfigRenderer` output.
- [ ] **Step 4:** Run `dart run tool/check.dart` and confirm all pass.
- [ ] **Step 5:** Commit: `feat(acl): add standard and extended IPv4 ACLs with IOS CLI, hit counters, and OSI inspection`

### Task 3.2: Static NAT & PAT Overload (Engine + CLI + Live Tables + PDU Inspector)

**Files:**
- Modify: `packages/sim_core/lib/src/model/device_config.dart` (`InterfaceConfig.natRole` enum `none|inside|outside`, `StaticNatRule`, `PatOverloadRule`)
- Modify: `packages/sim_core/lib/src/model/device_runtime.dart` (`NatTranslationEntry` table: protocol, insideLocal, insideGlobal, outsideLocal, outsideGlobal, expiresAtMs)
- Create: `packages/sim_core/lib/src/modules/nat_module.dart`
- Modify: `packages/sim_core/lib/src/modules/ipv4_module.dart` (apply inside→outside SNAT/PAT and outside→inside DNAT/de-PAT in real Cisco packet order + emit OSI Layer 3/4 NAT translation details!)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` (`ip nat inside`, `ip nat outside`, `ip nat inside source static <local> <global>`, `ip nat inside source list <acl> interface <if> overload`)
- Modify: `packages/vendor_cisco/lib/src/ios/exec_commands.dart` (`show ip nat translations`, `show ip nat statistics`, `clear ip nat translation *`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_running_config.dart`
- Modify: `apps/android_packet_tracer/lib/sheets/device_tables_sheet.dart` (add `NAT` tab on Routers!)
- Test: `packages/vendor_cisco/test/ios/acl_and_nat_test.dart`

- [ ] **Step 1 (Red):** Add failing tests in `acl_and_nat_test.dart`:
  - PAT Overload: private LAN PC (`192.168.1.10`) pings & loads HTTP page from public server (`203.0.113.10`) through NAT router (`203.0.113.1` outside) where public server has NO route to `192.168.1.0/24`! Asserts end-to-end ICMP & HTTP succeed, `show ip nat translations` lists inside-local/inside-global port translation, and `clear ip nat translation *` clears dynamic entries.
  - Static NAT: outside host reaches internal server via inside-global IP (`ip nat inside source static 192.168.1.50 203.0.113.50`).
- [ ] **Step 2:** Run failing tests and confirm red.
- [ ] **Step 3 (Green):** Implement `NatModule` (supporting ICMP ID, UDP port, and TCP port PAT translation + Static NAT bidirectional rewrite), wire into `Ipv4Module`, add IOS CLI commands + running-config renderer + Router `NAT` tab in `DeviceTablesSheet`.
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify all pass.
- [ ] **Step 5:** Commit: `feat(nat): add static NAT and PAT overload with IOS CLI, live NAT table, and OSI inspection`

### Task 3.3: Switch Port Security, DHCP Relay (`ip helper-address`), OSPF Interface Tuning, Essential `show` Commands & Output Pipes (`| include|exclude|section|begin`)

**Files:**
- Modify: `packages/sim_core/lib/src/model/device_config.dart` (add `PortSecurityConfig`, `InterfaceConfig.helperAddress`, `ospfCost`, `ospfPriority`, `errDisabled`)
- Modify: `packages/sim_core/lib/src/modules/switch_module.dart` (enforce Port Security max MACs, sticky MAC learning, `protect`/`restrict`/`shutdown` violation actions, `err-disabled` port state!)
- Modify: `packages/sim_core/lib/src/modules/dhcp_module.dart` (implement `ip helper-address` unicast BOOTP/DHCP relay across routers!)
- Modify: `packages/sim_core/lib/src/modules/ospf_module.dart` (honor configured `ip ospf cost` and `ip ospf priority`)
- Modify: `packages/vendor_cisco/lib/src/ios/cisco_ios_dialect.dart` (add universal `| include`, `| exclude`, `| section`, `| begin` pipe filter post-processor for all `show` commands!)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` & `exec_commands.dart` (`switchport port-security ...`, `show port-security`, `ip helper-address`, `ip ospf cost|priority`, `ip host`, `copy startup-config running-config`, `show interfaces switchport`, `show interfaces status`, `show cdp neighbors detail`, `show ip ospf database`, `show ip ospf interface`, `show ip dhcp pool`, `show ip protocols`)
- Create: `packages/vendor_cisco/test/ios/port_security_relay_and_pipes_test.dart`

- [ ] **Step 1 (Red):** Write failing tests in `port_security_relay_and_pipes_test.dart`:
  - `port_security_sticky_and_shutdown_violation_err_disables_port`: learns first MAC via sticky, rejects second unauthorized MAC with `violation shutdown` (`err-disabled` link light red + violation count = 1), recovers cleanly via `shutdown` + `no shutdown`!
  - `dhcp_relay_ip_helper_address_leases_ip_across_routed_subnet`: PC on VLAN 10 receives DHCP IP from Server on VLAN 20 via router `ip helper-address`.
  - `ios_output_pipes_filter_show_running_config_and_show_ip_route`: verifies `show running-config | section interface`, `| include hostname`, `| exclude !`, `| begin line`.
  - `extended_show_commands_and_ospf_cost_override`: verifies `show interfaces switchport`, `show interfaces status`, `show cdp neighbors detail`, `show ip ospf database`, `show ip ospf interface`, `show ip protocols`, and `ip ospf cost 50` changing shortest path!
- [ ] **Step 2:** Run failing tests and confirm red.
- [ ] **Step 3 (Green):** Implement Port Security, DHCP Relay, OSPF cost/priority, pipe filtering, and all new `show`/config commands cleanly.
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify all pass.
- [ ] **Step 5:** Commit: `feat(ios): add port security, DHCP relay, OSPF cost, CLI output pipes, and diagnostic show commands`

### Task 3.4: SSH Server + PC Desktop `Telnet / SSH Client` + Console RS-232 Settings + Persistent Scenario PDU Dock + Complex PDU + Starter Labs 06 & 07

**Files:**
- Modify: `packages/sim_core/lib/src/model/device_config.dart` (`domainName`, `rsaKeyModulus`, `sshVersion`, `localUsers`, `vtyTransportInput`, `vtyLoginLocal`)
- Modify: `packages/sim_core/lib/src/modules/tcp_http_module.dart` (TCP port 22 SSH handshake probe alongside port 23 Telnet!)
- Modify: `packages/vendor_cisco/lib/src/ios/config_commands.dart` & `exec_commands.dart` (`ip domain-name`, `username ... secret|password`, `crypto key generate rsa`, `ip ssh version 2`, `transport input ssh|telnet|all|none`, `login local`, `ssh -l <user> <ip>`)
- Modify: `packages/vendor_cisco/lib/src/host/host_cli_session.dart` (`ssh -l <user> <ip>` from PC Command Prompt!)
- Modify: `apps/android_packet_tracer/lib/desktop/pc_desktop_sheet.dart` (add `Telnet / SSH Client` tile + RS-232 `9600-8-N-1` parameter confirmation dialog in `Terminal`!)
- Create: `apps/android_packet_tracer/lib/simulation/scenario_dock.dart` (PT-style collapsible Scenario strip with `Fire`, `Status`, `Src -> Dst`, `Type`, `Delete`, `+ Complex PDU`!)
- Create: `apps/android_packet_tracer/lib/simulation/complex_pdu_sheet.dart` (ICMP / TCP / UDP / DNS / HTTP custom port & one-shot/periodic PDU builder!)
- Modify: `apps/android_packet_tracer/lib/main.dart`, `apps/android_packet_tracer/lib/labs/starter_labs_sheet.dart`, `tool/generate_labs.dart` (add **Lab 06 — NAT/PAT & Extended ACL Firewall** & **Lab 07 — Port Security & SSH Management**!)
- Test: `packages/vendor_cisco/test/ios/ssh_and_complex_pdu_test.dart`
- Test: `apps/android_packet_tracer/test/labs/starter_labs_test.dart`

- [ ] **Step 1 (Red):** Write failing tests for:
  - IOS SSH setup (`ip domain-name lab.local`, `username admin secret cisco123`, `crypto key generate rsa`, `transport input ssh`, `login local`) blocks Telnet port 23 and accepts `ssh -l admin <ip>` on TCP port 22 with authentication!
  - `ScenarioDock` renders Simple/Complex PDU status pill (`Successful`/`Failed`/`In Progress`) and `Fire` re-triggers the PDU cleanly.
  - `StarterLabsSheet` loads all 7 labs (`01` through `07`) with valid `.apt.json`, non-overlapping layouts, and working end-to-end connectivity/security assertions!
- [ ] **Step 2:** Run failing tests and confirm red.
- [ ] **Step 3 (Green):** Implement SSH config & client, PC Desktop `Telnet / SSH Client` + RS-232 Terminal dialog, `ScenarioDock` + `ComplexPduSheet`, and Labs 06–07!
- [ ] **Step 4:** Run `dart run tool/check.dart` and verify all pass.
- [ ] **Step 5:** Commit: `feat(parity): add SSH client/server, Scenario PDU dock, Complex PDU creator, and Labs 06-07`

### 🔁 LOOP 3 CLOSED-LOOP VERIFICATION GATE (MANDATORY)
- [ ] Run `dart run tool/check.dart` — require **0 analyzer issues, 100% tests PASS**.
- [ ] Build & install APK on `Medium_Phone_API_36.1`; visually inspect via `read_file`:
  1. Starter Labs list (all 7 labs cleanly scrollable & labeled)
  2. Lab 06 canvas (auto-fitted, NAT/PAT + ACL lab), run `show ip nat translations` & `show access-lists` in CLI
  3. Lab 07 canvas (Port Security + SSH), open PC Desktop → `Telnet / SSH Client` → authenticate into switch over SSH!
  4. Scenario PDU Dock (Realtime + Simulation) + `Complex PDU` sheet in Portrait & Landscape!
- [ ] **Loop Condition:** If any UI overlap, CLI glitch, or protocol bug is observed → fix and re-verify before starting Loop 4.

---

## LOOP 4: Comprehensive Automated SQA Suite, On-Device Integration Tests, Stress/Fuzzing & Split-ABI Release Audit

### Task 4.1: Accessibility, Font-Scaling (`1.0×`–`2.0×`), Dark Mode & Performance Benchmark SQA Suite

**Files:**
- Modify: `apps/android_packet_tracer/test/sqa/layout_geometry_sqa_test.dart`
- Create: `apps/android_packet_tracer/test/sqa/a11y_and_scaling_sqa_test.dart`
- Create: `apps/android_packet_tracer/test/sqa/performance_budget_sqa_test.dart`

- [ ] **Step 1:** Implement `a11y_and_scaling_sqa_test.dart`:
  - Render ALL major screens (`WorkspaceScreen`, `ComponentDrawerSheet`, `IosTerminalSheet`, `DeviceConfigSheet`, `DeviceTablesSheet`, `PcDesktopSheet`, `ServerServicesSheet`, `EventListDrawer`, `PduInspectorSheet`, `StarterLabsSheet`, `ComplexPduSheet`, `WorkspaceListSheet`) across:
    - `TextScaler.linear(1.0)`, `1.3`, `1.5`, `2.0`
    - `Brightness.light` & `Brightness.dark`
    - `Size(360, 800)` & `Size(800, 360)`
    - Assert **0 `FlutterError` / RenderFlex overflow exceptions**!
  - Verify `Semantics` compliance (`meetsGuideline(androidTapTargetGuideline)` / `labeledTapTargetGuideline`) on primary controls (`WorkspaceScreen`, `SimulationBar`, `ComponentDrawerSheet`).
- [ ] **Step 2:** Implement `performance_budget_sqa_test.dart`:
  - **Idle Rebuild Budget:** Assert empty `WorkspaceScreen` triggers `<= 1` build over 1,000ms of simulated ticks.
  - **50-Device Stress Benchmark:** Instantiate 50-device multi-router/switch/PC topology (OSPF + STP + ARP + ICMP), run 100 ticks (`5,000ms` sim time), assert `< 500ms` wall-clock time.
  - **1,000-Event Ring Buffer Ceiling:** Generate 1,500 simulation events, assert `engine.historyLog.length == 1000`, `engine.bufferFull == true`, and memory stays bounded.
- [ ] **Step 3:** Fix any accessibility/scaling/semantics issue surfaced by the new SQA tests, then run `dart run tool/check.dart`.
- [ ] **Step 4:** Commit: `test(sqa): add font-scaling, dark-mode, a11y semantics, and 50-node perf SQA suites`

### Task 4.2: Deterministic CLI Parser & `.apt.json` Persistence Fuzz / Negative-Input SQA

**Files:**
- Create: `packages/vendor_cisco/test/sqa/cli_fuzzer_sqa_test.dart`
- Create: `packages/sim_core/test/sqa/persistence_fuzzer_sqa_test.dart`

- [ ] **Step 1:** Implement `cli_fuzzer_sqa_test.dart` (seeded `Random(2026)`):
  - Feed 500+ adversarial inputs across User EXEC, Privileged EXEC, Global Config, Interface Config, Line Config, VLAN Config, Router RIP/OSPF, Standard/Extended ACL submodes: empty lines, whitespace floods, 4,096-char garbage lines, partial/ambiguous abbreviations, invalid IPs/wildcards/VLANs/ports, random `Tab` + `?` + `Ctrl+C` + `Ctrl+Z` interleavings, and malformed `| include [` invalid regex pipes!
  - Assert **0 uncaught exceptions** and that session always recovers cleanly to Privileged EXEC after `Ctrl+Z`!
- [ ] **Step 2:** Implement `persistence_fuzzer_sqa_test.dart`:
  - Test 40+ malformed `.apt.json` cases (truncated JSON, wrong `schemaVersion`, NaN/Infinity/negative coords, missing required fields, unknown vendor/model IDs, self-loop links, occupied duplicate ports, invalid IPv4/MAC strings, unknown ACL/NAT fields, backward-compatible `v1.0.0-beta` fixtures).
  - Assert every invalid file throws `AptFormatException` cleanly without mutating the existing topology, and every valid `v1.0.0-beta` lab loads cleanly!
- [ ] **Step 3:** Fix any crash discovered by the fuzzers (e.g., invalid RegExp in `| include` pipe falling back safely to literal substring match!), then run `dart run tool/check.dart`.
- [ ] **Step 4:** Commit: `test(sqa): add deterministic CLI and persistence fuzzing suites`

### Task 4.3: Real Android Emulator E2E `integration_test`, `adb monkey` Stability & Offline Airplane-Mode Verification

**Files:**
- Modify: `apps/android_packet_tracer/pubspec.yaml` (add `integration_test: { sdk: flutter }` to `dev_dependencies`; remove unused `cupertino_icons`)
- Create: `apps/android_packet_tracer/integration_test/app_e2e_test.dart`

- [ ] **Step 1:** Add `integration_test` dev dependency, run `flutter pub get`.
- [ ] **Step 2:** Write `apps/android_packet_tracer/integration_test/app_e2e_test.dart` covering the complete real-device student journey:
  1. Launch cold → verify Empty Onboarding CTA visible.
  2. Open Starter Labs → load **Lab 05** → verify auto-fit & all 4 devices present.
  3. Tap `+30s` twice → open `SW1` CLI → run `show spanning-tree` → assert `Altn BLK` present.
  4. Open `PC0` Desktop → `Web Browser` → enter `http://web.lab.local/index.html` → tap `Go` → assert `HTTP 200` rendered!
  5. Switch to **Simulation Mode** → trigger **Simple PDU** (`PC0` → `Web-DNS`) → tap `Step Forward` → open `Events` → tap an event → verify `OSI Model` + `Outbound PDU` + `Challenge Me` quiz interaction!
  6. Load **Lab 06 (NAT/PAT & ACL)** → verify `show ip nat translations` & ACL hit counters!
  7. Save `.apt.json` → `New Lab` → confirm dirty guard → reload saved lab cleanly!
- [ ] **Step 3:** Run on live `Medium_Phone_API_36.1`:
  - `flutter test integration_test/app_e2e_test.dart -d emulator-5554`
  - **Airplane-Mode Offline Test:** `adb shell cmd connectivity airplane-mode enable` → re-run `app_e2e_test.dart` → `adb shell cmd connectivity airplane-mode disable` (assert 100% pass completely offline!).
  - **Monkey Stability Soak Test:** `adb shell monkey -p com.aptbeta.packettracer -s 42 --throttle 40 --pct-syskeys 0 -v 1000` followed by `adb logcat -d *:E` check asserting **0 FATAL EXCEPTION / 0 ANR**!
- [ ] **Step 4:** Commit: `test(e2e): add Android integration_test suite and remove unused cupertino_icons`

### Task 4.4: Split-ABI / R8 Release Optimization, Final REA Static Security Audit & SQA Sign-Off Report

**Files:**
- Modify: `apps/android_packet_tracer/android/app/build.gradle.kts` (enable `isMinifyEnabled = true`, `isShrinkResources = true` with safe `proguard-rules.pro` for `file_picker`/`share_plus`)
- Create: `apps/android_packet_tracer/android/app/proguard-rules.pro`
- Modify: `apps/android_packet_tracer/pubspec.yaml` (bump `version: 1.1.0-beta+2`)
- Create: `docs/05-sqa-verification-report.md`

- [ ] **Step 1:** Enable R8 code & resource shrinking in `build.gradle.kts`, add `proguard-rules.pro`, build BOTH:
  - `flutter build apk --release --split-per-abi` (verify `app-arm64-v8a-release.apk` is compact `<= 25 MB`!)
  - `flutter build apk --release` (universal APK for broad sideloading).
- [ ] **Step 2:** Verify release APK integrity & security:
  - `aapt2 dump permissions` → confirm **zero `INTERNET` permission** and exact `versionName='1.1.0-beta'`.
  - `apksigner verify --verbose` → confirm valid V2/V3 signature.
  - `rea.inspect_apk_signature` + `rea.audit_release_exposure` → confirm `exposed: 0`, `self_consistent: true`, record new Evidence IDs in `docs/05-sqa-verification-report.md`.
- [ ] **Step 3:** Install shrunk `app-release.apk` (and `arm64-v8a`/`x86_64` split matching emulator ABI!) on `Medium_Phone_API_36.1` to confirm R8 didn't strip any plugin reflection classes (test Open/Save/Share `.apt.json` + full E2E pass!).
- [ ] **Step 4:** Write `docs/05-sqa-verification-report.md` summarizing test counts, coverage matrix, REA Evidence IDs, APK sizes, Monkey/Airplane-Mode results, and final sign-off checklist.
- [ ] **Step 5:** Commit: `chore(release): enable R8 shrinking, bump v1.1.0-beta, and publish SQA verification report`

### 🔁 LOOP 4 FINAL SQA RELEASE SIGN-OFF GATE (MANDATORY)
- [ ] `dart run tool/check.dart`: **0 analyzer issues, 100% unit + widget + SQA geometry + a11y + fuzz tests PASS**.
- [ ] `flutter test integration_test/app_e2e_test.dart -d emulator-5554`: **PASS** (both online and Airplane Mode!).
- [ ] `adb shell monkey ... 1000`: **0 crashes, 0 ANRs**.
- [ ] `adb shell uiautomator dump`: **succeeds cleanly** (idle state verified).
- [ ] `aapt2` + `apksigner` + `rea.inspect_apk_signature` + `rea.audit_release_exposure`: **0 exposures, 0 `INTERNET` permission, valid signature**.
- [ ] Final visual screenshot audit across Portrait, Landscape, Dark Mode, Font Scale `1.5×`, Labs 05/06/07, Scenario Dock, Complex PDU, and Telnet/SSH Client: **0 P0/P1 defects**.
- [ ] Ready for user to choose branch merge (`main`) & tag `v1.1.0-beta`!

---

## Backlog (Explicitly Deferred to `v1.2+`)
- Dynamic routing extensions: EIGRP (`router eigrp`), BGP, RIPv2 authentication, OSPFv3 / IPv6 SLAAC & static routing.
- Switching extensions: RSTP (`rapid-pvst`), EtherChannel (LACP/PAgP), VTP Server/Client/Transparent, DHCP Snooping & Dynamic ARP Inspection.
- Redundancy & WAN: HSRP (`standby`), PPP + CHAP authentication on Serial links.
- Multi-vendor expansion: Second vendor plugin (`packages/vendor_juniper` or `packages/vendor_mikrotik`) proving `VendorPlugin` clean-room extensibility.
