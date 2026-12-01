# 01 — Reverse-Engineering Findings: Cisco Packet Tracer 9.0.1

This report documents what was observed from the local installation of **Cisco Packet Tracer 9.0.1** (`C:\Program Files\Cisco Packet Tracer 9.0.1`) using static artifact inspection (`rea` MCP server) and live UI/runtime observation (`qoder-computer-use_mcp`).

All statements explicitly separate **Observed Evidence**, **Architectural Inferences**, and **Unknowns / Exclusions**.

---

## 1. Target Installation & Binary Stack (Observed — REA)

### 1.1 Installation Layout
- **Install directory:** `C:\Program Files\Cisco Packet Tracer 9.0.1`
- **User state directory:** `C:\Users\MSI\Cisco Packet Tracer 9.0.1` (`PT.conf`, `saves/`, `templates/`, `logs/`, `extensions/`)
- **Key directories in install root:**
  - `bin/` — Main executable `PacketTracer.exe` (60.0 MB), Qt 6 shared libraries (`Qt6WebEngineCore.dll` 205.7 MB, `Qt6Gui.dll` 9.0 MB, `Qt6Widgets.dll` 6.5 MB, `Qt6Quick.dll` 6.3 MB, `Qt6Core.dll` 6.2 MB, `Qt6Qml.dll` 5.2 MB, `Qt6Network.dll` 1.8 MB, `Qt6Multimedia.dll`, `Qt6Sql.dll`, `Qt6Svg.dll`), OpenSSL 3 (`libcrypto-3-x64.dll`, `libssl-3-x64.dll`), Chromium ICU/V8 snapshots.
  - `plugins/` — `ptbaplayer.dll` (9.2 MB) and `ptsaplayer.dll` (9.1 MB) for NetAcad assessment playback.
  - `extensions/` — Scripted Packet Tracer extensions (`.pts`, `.pkp`, `.pta`, `.ptst`) including `PcSoftware`, `ActivitySequencer`, `MQTT`, `LadderLogicRuntime`, `PTIndustrialAutomationApp`.
  - `templates/` — Device templates (`.ptd`), including preconfigured routers/switches (`1841_WIC_2T.ptd`, `2811_IOS15.ptd`, `2960_IOS15.ptd`) and dozens of IoT/smart-home/industrial Things.
  - `languages/` — `default.ts` / `template.ts` (3.4 MB Qt XML localization strings covering all UI dialogs and messages).
  - `art/` — UI visual assets split by subsystem (`ComponentBox` 185 files, `Toolbar` 84 SVGs, `Simulation` 12 icons + `PDUGraphics`, `PDUInfo`, `Workspace`, `PhysicalView`, `RackView`, `Workstation`).
  - `help/default/` — Bundled documentation including `IpcAPI/` (Doxygen documentation of the internal object model), `model_layer1..7.htm` (protocol flowcharts), `CLI_routerIOS*.htm` / `CLI_switchIOS.htm`, `timeConstants.htm`, and `portConstants.htm`.
  - `saves/01 Networking/` — Sample labs spanning DHCP, DNS, EIGRP, FTP, HSRP, HTTPS, IOS 15, IPv4/IPv6, LLDP, Mail, Meraki, NAT, NetFlow, NTP, OSPF, PPPoE, QoS, REP, RIP, SNMP, SPAN, Terminal Server, TFTP, VoIP, VPN, Wireless/WLC/5G.

### 1.2 Static PE Binary Analysis (REA Evidence Ledger)

| Artifact | SHA-256 | Operation | REA Evidence ID | Key Observed Facts |
| :--- | :--- | :--- | :--- | :--- |
| `bin\PacketTracer.exe` (60,005,312 B, PE64 x86_64) | `843579cc806a41d57a4ca524d6805b97ee1f91e0ddd02ac09be8461db04b94a1` | `inspect_pe_imports` | `ev_51b99e50730d370e502a57350de3d5588cd8d1d15a906f51a5d014c3d5605a1f` | 42 imported DLLs, 0 delay-load DLLs. Dominant imports: `Qt6Widgets.dll` (2,201 symbols), `Qt6Core.dll` (1,352), `Qt6Gui.dll` (619), `Qt6Network.dll` (231), `Qt6WebEngineCore.dll` (95), `Qt6Xml.dll` (71), `Qt6Qml.dll` (58), `Qt6NetworkAuth.dll` (47), `Qt6Sql.dll` (40), `Qt6WebEngineWidgets.dll` (33), `Qt6WebSockets.dll` (29), `libcrypto-3-x64.dll` (24), `WS2_32.dll` (21), `MSVCP140.dll` (116). |
| `bin\PacketTracer.exe` | `843579cc...b94a1` | `inspect_native_exports` | `ev_df37cfed823455f0a19e4d0a05b7d0944f19744f66b695ecdf995b0f17de89d3` (view `ev_c8552d0f...`) | Only **1** PE export. Confirms monolithic statically-linked C++ architecture (simulation engine, IOS parser, protocol stacks, and UI live inside `PacketTracer.exe` rather than modular protocol DLLs). |
| `bin\PacketTracer.exe` | `843579cc...b94a1` | `inspect_pe_resources` | `ev_284118eda6e09ae25bd612d39f02637fb49d259008f2745083d15698fc5c0dba` | 12 Win32 resources (1 icon group `IDI_ICON1`, version info, manifest). All UI icons/layouts are loaded from external `art/` or embedded Qt `.qrc` resources. |
| `bin\PacketTracer.exe` | `843579cc...b94a1` | `inspect_binary_hardening` | `ev_63592f4a1746680472a772135690d9dbd9eed2b249b095d676bc4eaaaf0619ad` | 64-bit PE (`x86_64`), ASLR (`dynamic_base`), `high_entropy_va`, `nx_compat`, `cfg_instrumented` enabled; Authenticode security directory and debug directory present. |
| `plugins\ptsaplayer.dll` (9,129,920 B, PE64) | `9cb68bd167ac2c56ce6590cd7e53c40fef17150793f83ef7f74a299fab25bbff` | `inspect_pe_imports` & `inspect_native_exports` | `ev_f4ed825cdfb690c9d50c7fe21912d8e7270396655126c57ece731bf90f3dbb9e`, `ev_153e2af125e3d111c3dd31188604f7fc276cd3211859c37d688d04e6e27b6e89` | Imports `Qt6Xml`, `Qt6Widgets`, `Qt6Network`, `Qt6Core`; 2 exports (Qt plugin entry points). Dedicated to NetAcad Skills Assessment playback. |

**Architectural Inference:**
Packet Tracer is a **monolithic C++/Qt 6 desktop application** with an embedded Chromium engine (`Qt6WebEngineCore`) used for login OAuth (`Qt6NetworkAuth`), activity instructions, and rich desktop web views, plus an internal IPC bridge (`IpcManager`, TCP ports `39000–39999`) for scripting extensions and assessment grading. **On Android, we do NOT need Qt, Chromium, or IPC sockets** — the core simulation engine is purely in-memory state machines + an event queue, which is lightweight and runs effortlessly on mobile CPUs.

---

## 2. Internal Object Model (Observed — `help/default/IpcAPI`)

Parsing `help/default/IpcAPI/annotated.html` revealed **375 unique engine & UI classes**, providing a crystal-clear map of how Cisco decomposes a network simulator:

### 2.1 Core Topology & Workspace Layer
- `Network`: Root container managing `Device` instances (`getDevice`, `getDeviceCount`) and `Link` instances (`getLinkAt`, `getLinkCount`).
- `LogicalWorkspace` / `Workspace`: Manages 2D canvas items (devices, notes, rectangles, ellipses, lines, polygons, clusters, coordinates).
- `PhysicalWorkspace` / `GeoView` / `RackView` / `PhysicalObject`: Physical city/building/wiring-closet/rack hierarchy.
- `AppWindow` / `DeviceDialog` / `DialogManager` / `NetworkComponentBox` / `PDUListWindow` / `SimulationPanel`.

### 2.2 Device, Module, Port & Cable Hierarchy
- `Device` (base class): Display name, power state (`setPower`/`getPower`), coordinates, modules/slots, ports, processes.
- `CiscoDevice` → `Router`, `MacSwitch` (L2 Switch), `RSSwitch` (L3 Multilayer Switch), `ASA`, `WirelessRouter`.
- End devices: `Pc`, `Server`, `Cloud`, `MCU`, `SBC`, `CThing`, `HMI`, `CEphone`.
- Modular hardware: `ModuleFactory`, `ModuleDescriptor`, `Module`, `HardwareFactory`.
- Ports & Interfaces: `Port` (`PortType`, `bandwidth`, `duplex`, `power`, `isStraightPins`, `isAutoCross`), `RouterPort`, `SwitchPort`, `RoutedSwitchPort`, `HostPort`, `ConsolePort`, `FRSubInterface`, `BVI`, `Vlan` (SVI).
- Links: `Link` / `Cable` (`getPort1`, `getPort2`, `getOtherPort`, `CONNECT_TYPES`).

### 2.3 Process-Per-Protocol Composition Pattern (Crucial Takeaway!)
Packet Tracer does **not** put all protocol logic inside `Router` or `Switch`. Instead, every `Device` owns modular **Process** objects (inheriting from `Process`):
- **Layer 2 Processes:** `ArpProcess`, `MacSwitch` (CAM table), `VlanManager`, `StpMainProcess` / `StpProcess`, `CdpProcess`, `CsmaCdProcess`, `PortSecurity`, `VtpProcess`, `HdlcProcess`, `PppProcess`, `PppoeProcessManager`, `FrameRelayProcess`.
- **Layer 3 & Routing Processes:** `RoutingProcess` / `RoutingProcessv6` (RIB & static routes), `IcmpProcess`, `PingProcess`, `TraceRouteProcess`, `RipProcess`, `OspfMainProcess` / `OspfProcess` / `OspfArea`, `EigrpMainProcess` / `EigrpProcess`, `NatProcess`, `AclProcess`, `NdProcess`.
- **Layer 4–7 Processes:** `TcpProcess` / `TcpConnection`, `UdpProcess`, `DhcpServerMainProcess` / `DhcpServerProcess` / `DhcpClientProcess`, `DnsServerProcess` / `DnsClient`, `HttpServer` / `HttpClient`, `FtpServer`, `TftpServer`, `SshServerProcess`, `TelnetServerProcess`, `SmtpServer`, `Pop3Server`, `NtpServerProcess`, `SnmpAgent`, `SyslogServer`, `AaaProcess`.
- **CLI Abstraction:** `TerminalLine` (`getMode`, `getPrompt`, `enterCommand`, `enterChar`, `CommandHistory`, `terminalUpdated` signal), `ConsoleLine`, `VirtualLine` (VTY for Telnet/SSH).

### 2.4 Discrete-Event Simulation Core
- `Simulation`: Central event engine managing `FrameInstance` list, current step index, `isSimulationMode`, `forwardStarted`/`forwardEnded`, `resetSimulation`, and `SimulationTimer` (`createTimer(intervalMs, repeating)`).
- `FrameInstance`: A concrete packet/frame event at a specific device and simulation timestamp, carrying inbound/outbound header snapshots and per-layer OSI explanation steps.
- `UserCreatedPDU`: Scenarios (`Scenario 0`, etc.) storing Simple/Complex PDUs (one-shot or periodic) with status (`In Progress`, `Successful`, `Failed`) and color coding.

---

## 3. Live Runtime UI & Workflow Observations (`qoder-computer-use_mcp`)

We launched `PacketTracer.exe` (PID 6052) and drove a live topology (`1941 Router0` ↔ `2960-24TT Switch0` ↔ `PC-PT PC0`) to observe exact user workflows and Qt UI widget structure:

### 3.1 Main Window & Qt Widget Hierarchy (Observed via UIA)
- Top Menu Bar (`PtApp.CAppWindowBase.m_pMenubar`): `File`, `Edit`, `Options`, `View`, `Tools`, `Extensions`, `Window`, `Help`.
- Main Tool Bar (`m_pToolBar`) + Common Tools Bar: Select, Inspect, Delete, Resize, Place Note, Drawing Shapes, Add Simple PDU (`p`), Add Complex PDU.
- Workspace Mode Bar (`m_PLFrame`): `Logical` / `Physical` toggles, mouse `(x, y)` coordinates, Cluster Breadcrumb (`Root`), Create Cluster, Set Background, Environment clock.
- Bottom-Left Component Box (`CDeviceTypesBox` + `CDeviceSpecificBox`):
  - **7 Top Categories:** `Network Devices`, `End Devices`, `Components`, `Connections`, `Miscellaneous`, `Multiuser Connection`, `Legacy` — plus an inline `Search for device` filter box (`CDeviceTypesBox_SearchInput`).
  - **Network Device Subcategories:** `Routers` (`PT8200`, `4331`, `4321`, `IR8340`, `1941`, `2901`, `2911`, `819IOX`, `819HG`...), `Switches` (`2960`, `PT-Switch`, `PT-Empty`, `3560-24PS`, `3650-24PS`, `IE-2000`, `IE-3400`, `IE-9320`, `PT-Bridge`), `Hubs`, `Wireless Devices`, `Security`, `WAN Emulation`.
  - **Connections Palette:** Auto-Choose (orange lightning bolt), Console (cyan curved), Copper Straight-Through (solid black), Copper Cross-Over (dashed black), Fiber Single-Mode (`S`), Fiber Multi-Mode (`M`), Phone, Coaxial, Serial DCE (red Z with clock), Serial DTE (red Z), Octal, IoT Custom, USB.
- Bottom-Center/Right Control Bar (`m_RSFrame` + `UserCreatedPDU`):
  - Simulation clock (`Time: HH:MM:SS`), **Power Cycle Devices** (`Alt+S`), **Fast Forward Time** (`Alt+D`, jumps +30s for instant STP/OSPF convergence), **Realtime / Simulation** toggle, and **User Created PDU** scenario table (`Fire`, `Last Status`, `Source`, `Destination`, `Type`, `Color`, `Time(sec)`, `Periodic`, `Num`, `Edit`, `Delete`).

### 3.2 Live Cisco IOS CLI & Link Convergence Observations
- Clicking `Router0` (`1941`) opens a multi-tab dialog (`Physical`, `Config`, `CLI`, `Attributes`, plus a `Top` pin checkbox).
- `Physical` tab shows a zoomable chassis view, draggable HWIC/NIM module list (`HWIC-1GE-SFP`, `HWIC-2T`, `HWIC-4ESW`, `HWIC-8A`, `WIC-Cover`, `GLC-LH-SMD`), and power switch.
- `CLI` tab boots into simulated IOS `15.1(4)M4` (`Would you like to enter the initial configuration dialog? [yes/no]:`).
- Verified live behavior:
  - Router ports default to `administratively down` (**Red Down Triangle** link light).
  - Unambiguous abbreviated commands work seamlessly: `enable` → `conf t` → `int g0/0` → `ip add 192.168.1.1 255.255.255.0` → `no shut` → `end` → `show ip int brief`.
  - Bringing up `GigabitEthernet0/0` immediately emits authentic console syslogs (`%LINK-5-CHANGED`, `%LINEPROTO-5-UPDOWN`, `%SYS-5-CONFIG_I`).
  - Switch `2960-24TT` port immediately enters **STP Listening/Learning** (displayed as an **Amber Circle** link light on the canvas) and transitions to **Green Up Triangle** after the 30-second STP forward-delay cycle.

### 3.3 Live End Device (`PC0`) Observations
- `PC0` opens with tabs: `Physical`, `Config`, `Desktop`, `Programming`, `Attributes`.
- `Desktop` tab presents a scrollable icon grid of **23 applets** (observed via UIA): `IP Configuration`, `Dial-up`, `Terminal`, `Command Prompt`, `Web Browser`, `PC Wireless`, `VPN`, `Traffic Generator`, `MIB Browser`, `Cisco IP Communicator`, `Email`, `PPPoE Dialer`, `Text Editor`, `Firewall`, `IPv6 Firewall`, `Netflow Collector`, `IoX IDE`, `TFTP Service`, `Telnet / SSH Client`, `Bluetooth`, `IoT Monitor`, `IoT IDE`, `Supervisory Workstation`, `User Apps Manager`.
- `IP Configuration` includes DHCP/Static radio toggle, IPv4 Address, Subnet Mask (auto-fills classful mask on `Tab`), Default Gateway, DNS Server, IPv6 section (with auto-generated EUI-64 Link-Local `FE80::...`), and 802.1X.

### 3.4 Live Simulation Mode & PDU Inspector Observations
- Switching to `Simulation Mode` docks the **Simulation Panel** on the right with:
  - **Event List** (`Vis.`, `Time(sec)`, `Last Device`, `At Device`, `Type`, `Info`).
  - **Play Controls:** `Back`, `Auto Capture / Play`, `Capture / Forward`, Play Speed Slider, `Reset Simulation`, `Constant Delay` checkbox.
  - **58 Event List Filters** (`ACL Filter`, `ARP`, `BGP`, ..., `ICMP`, `OSPF`, `RIP`, `STP`, `TCP`, `UDP`, `VTP`).
- Sending a Simple PDU (`PC0 → Router0`) immediately queued an **ICMP** PDU at `0.000s` and automatically generated an **ARP** broadcast frame (`0.001s`) when `PC0` had no ARP entry for `192.168.1.1`.
- Opening **PDU Information at Device: Switch0** confirmed the exact 3-tab structure:
  - `OSI Model`: Split **In Layers** (read L1→L7 bottom-up) and **Out Layers** (read L7→L1 top-down), active layer explanation box (`"1. FastEthernet0/2 receives the frame."`), `<< Previous Layer`, `Next Layer >>`, and `Challenge Me` quiz button.
  - `Inbound PDU Details` and `Outbound PDU Details`: Structured protocol header field tables.

---

## 4. Limitations, Unknowns & Clean-Room Exclusions

To remain transparent and legally/ethically sound:
1. **No native C++ decompilation was performed:** Ghidra/IDA/Kuna providers were not configured in REA, and native decompilation of Cisco's proprietary `PacketTracer.exe` is unnecessary because the bundled `IpcAPI`, protocol modeling flowcharts, CLI command reference, and live runtime observations already specify the complete external behavior cleanly.
2. **Excluded proprietary mechanisms:** Cisco's `.pkt`/`.pka` binary serialization/encryption, NetAcad OAuth authentication (`SFA Authentication` port `8001`), and proprietary Cisco IOS images are intentionally **not** reverse-engineered or replicated.
3. **Uninspected subsystems:** Industrial OT protocols (`Modbus`, `Profinet`, `IEC`, `PTP`, `REP`), Meraki Cloud, IoT MCU/SBC JavaScript/Python runtimes, and Multiuser P2P sockets (`38000–38999`) were inventoried at the class level only and are explicitly out of scope for the Android course project.
