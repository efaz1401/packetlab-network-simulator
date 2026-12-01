# Android Packet Tracer Beta — Master Implementation Plan Index

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to execute the 4 subsystem plans below in strict numerical order.

**Goal:** Deliver **Android Packet Tracer Beta v1.0** — an offline-first Flutter Android network simulator with real L1–L7 packet simulation, authentic Cisco IOS CLI, mobile-first touch canvas, visual Simulation Mode with OSI PDU Inspector, and a clean multi-vendor plugin boundary.

**Architecture:** A 4-package Dart Pub Workspace separating pure-Dart simulation & CLI packages (`packages/sim_core`, `packages/cli_framework`, `packages/vendor_cisco`) from the Flutter Material 3 touch UI (`apps/android_packet_tracer`). Every subsystem produces working, verified software on its own.

**Tech Stack:** Flutter `3.44.9` (stable), Dart `3.12.2`, Android SDK (`minSdk = 26`, `targetSdk = 35`), `package:test`, `flutter_test`, `package:collection`, `file_picker`, `share_plus`, `path_provider`.

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md)

---

## Execution Order (4 Independent Subsystem Plans, 20 TDD Tasks Total)

| Order | Subsystem Plan | Deliverable After Completion | Tasks | Verification Gate |
| :---: | :--- | :--- | :---: | :--- |
| **1** | **[Plan 01 — `sim_core`](2026-12-01-01-sim-core.md)** | Headless discrete-event simulation engine: Ethernet/CAM/VLAN/STP, ARP, IPv4 LPM, ICMP, Router-on-a-Stick, RIPv2, OSPF, DHCP, DNS, HTTP, `.apt.json` v1 persistence. | 6 | `dart test packages/sim_core` |
| **2** | **[Plan 02 — `cli_framework` & `vendor_cisco`](2026-12-01-02-cli-and-vendor-cisco.md)** | Multi-vendor `CommandTree` & `VendorPlugin` contract, 7 Cisco/end-device templates, Cisco IOS CLI (9 modes + prefix matching + `?`/`Tab`/`^`/`no`/`do` + `running-config`/`startup-config`), PC `HostCliSession`. | 5 | `dart test packages/cli_framework packages/vendor_cisco` (includes 5 end-to-end course labs) |
| **3** | **[Plan 03 — Flutter Workspace UI](2026-12-01-03-flutter-workspace-ui.md)** | Shippable Realtime MVP Android/Windows app: pan/zoom `TopologyCanvas`, live link lights, searchable Component Drawer, port-aware wiring, touch Cisco IOS Terminal with pinned accessory keyboard bar, GUI Config sheet, PC Desktop & Server Services. | 5 | `flutter test apps/android_packet_tracer` |
| **4** | **[Plan 04 — Simulation Mode, PDU Inspector & APK Release](2026-12-01-04-simulation-pdu-and-release.md)** | Complete **v1.0 Beta**: animated flying packet envelopes, Simple PDU quick-ping, Simulation Playback Bar, filterable Event List, 3-tab OSI PDU Inspector (`Challenge Me` quiz), `.apt.json` Save/Load/Share, 5 bundled Starter Labs, signed release APK. | 4 | `dart test` + `flutter test` + `flutter analyze` + `flutter build apk --release` |

---

## Checkpoints for Tight Deadlines

- **After Plan 02:** You have a 100% tested headless Cisco Packet Tracer CLI + simulation engine passing 5 complete CCNA-style labs.
- **After Plan 03:** You already have a fully working **Realtime Mode Android APK** (canvas + cabling + Cisco IOS CLI + PC `ping`/`tracert`/Browser).
- **After Plan 04:** You have the full **Android Packet Tracer Beta v1.0 APK** with Simulation Mode visual packet tracing and OSI PDU Inspector.
