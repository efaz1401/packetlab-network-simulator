# Android Packet Tracer Beta — Reverse-Engineering & Engineering Blueprint

> **Goal:** Build a genuinely working, portable, offline-first Cisco network simulator for Android (**Android Packet Tracer Beta**) as a Computer Networking course final project — starting with Cisco devices and architected cleanly so additional vendors (MikroTik, Juniper, Arista, Huawei) can be added later.

---

## Executive Feasibility Verdict

**Verdict: Strongly feasible — if scoped to the core networking engine and mobile-first UX, rather than cloning every corner of desktop Packet Tracer.**

Static analysis (`rea`) and live UI/runtime inspection (`qoder-computer-use`) of **Cisco Packet Tracer 9.0.1** installed on this PC revealed why a 1:1 clone is impossible for a course project, and why a focused, genuinely working Android simulator **is** achievable:

| Dimension | Cisco Packet Tracer 9.0.1 (Observed) | Android Packet Tracer Beta (Recommended v1.0) |
| :--- | :--- | :--- |
| **Codebase & Stack** | 60 MB monolithic x64 C++ PE binary + Qt 6 (`Qt6Widgets`, `Qt6WebEngine`, `Qt6Qml`) | Pure Kotlin + Jetpack Compose (Android native) |
| **Internal Domain Model** | **375** documented IPC/engine classes across L1–L7, IoT, OT/Industrial, VoIP, ASA, Meraki | **~25–35** clean, vendor-neutral Kotlin classes (Topology, Devices, Ports, Links, Discrete-Event Engine, Protocol Stack) |
| **Protocols & Event Filters** | **58** Simulation event filters (including Modbus, Profinet, REP, PTP, VoIP SCCP, IPsec, BGP, 5G) | **10–12 core CCNA/course protocols**: Ethernet, ARP, 802.1Q VLAN, STP, IPv4, ICMP, Static Routing, RIPv2, OSPF, DHCP, DNS, HTTP |
| **CLI Scope** | **29** Router IOS 15 modes + **9** Switch IOS modes (~800+ syntax items) | **7** core IOS modes (User, Privileged, Global, Interface, Sub-interface, VLAN, Router RIP/OSPF, Line) with authentic prefix matching, `?`, `Tab`, and `running-config` |
| **Devices** | 50+ models (ISRs, Industrial IE, ASA, WLC, Meraki, IoT MCUs/SBCs, VoIP, Cell Towers) | **6 essential devices**: Cisco 1941/2911 Router, Catalyst 2960 Switch, Catalyst 3560 L3 Switch (stretch), PC, Server (DHCP/DNS/HTTP), Cloud/Hub |
| **PC Desktop Utilities** | **23** desktop applets (Dial-up, MIB Browser, IOx IDE, IP Communicator, Bluetooth, etc.) | **4 core utilities**: IP Configuration, Command Prompt (`ping`, `tracert`, `ipconfig`, `arp`, `nslookup`), Console Terminal, Web Browser |
| **File Format** | Proprietary encrypted `.pkt` / `.pka` / `.pkz` | Open, portable, human-readable **`.apt.json`** topology & config format |

**Why this makes an outstanding final project pitch:**
Cisco officially discontinued **Cisco Packet Tracer Mobile** years ago, leaving networking students with no modern, maintained, offline-capable Cisco CLI + visual packet-tracing lab simulator on Android.

---

## Documentation Index

1. **[01 — Reverse-Engineering Findings (Cisco Packet Tracer 9.0.1)](docs/01-reverse-engineering-findings.md)**
   Evidence-backed binary analysis (REA Evidence IDs, PE imports/hardening/exports), internal 375-class object model, live runtime UI/CLI/Simulation observations, and clean-room boundaries.
2. **[02 — Clean-Room Simulation Engine & Cisco IOS CLI Specification](docs/02-simulation-engine-and-cli-spec.md)**
   Exact discrete-event architecture, protocol timers, cable & link-light rules, OSI L1–L7 forwarding logic, PDU Inspector 7-action model, and Cisco IOS CLI grammar & mode state machine.
3. **[03 — Android Architecture, Multi-Vendor Design & Build Roadmap](docs/03-android-architecture-and-roadmap.md)**
   Technology stack options, multi-vendor plugin boundary (`VendorPlugin` / `CliDialect`), mobile-first UX redesign for phones & tablets, phased milestone plan, and verification lab checklist.

---

## Legal & Clean-Room Boundary

This project is an **independent, clean-room educational reimplementation**:
- **No proprietary Cisco code, IOS firmware images, copyrighted icons, or `.pkt` encryption routines** are extracted or reused.
- All protocol engines, CLI parsers, device templates, and UI icons in **Android Packet Tracer Beta** will be written from scratch based on public RFCs, Cisco public CLI documentation, and high-level behavioral specifications.
- Avoid using Cisco's registered trademarks as official branding if ever distributed publicly (e.g., for Play Store distribution, consider a distinct name or clear unofficial educational disclaimer).
