# Subsystem 02: `cli_framework` & `vendor_cisco` Multi-Vendor CLI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the vendor-neutral CLI engine (`packages/cli_framework`) with the `VendorPlugin` extensibility contract, plus the full Cisco IOS CLI dialect, Cisco device catalog, running-config renderer, and PC Command Prompt (`packages/vendor_cisco`) verified against 5 end-to-end automated networking labs.

**Architecture:** `packages/cli_framework` provides a generic prefix-matching `CommandTree`, `TerminalSession` (mode stack, history, `?` help, `Tab` completion, `^` error caret, live syslogs), and the `VendorPlugin` interface. `packages/vendor_cisco` implements `CiscoVendorPlugin`, mapping authentic Cisco IOS commands directly onto `sim_core` APIs so future vendors (MikroTik, Juniper, Arista) plug into the exact same simulation engine.

**Tech Stack:** Dart `3.12.2` (Pub Workspace), depends on `packages/sim_core`, `package:test`.

**Spec:** [2026-12-01-android-packet-tracer-beta-design.md](../specs/2026-12-01-android-packet-tracer-beta-design.md)

## Global Constraints

- Pure Dart packages with zero `package:flutter` imports; 100% headless `dart test` execution.
- Cisco IOS parser MUST support unambiguous shortest-prefix matching (`en`, `conf t`, `int g0/0`, `ip add`, `no shut`, `sh ip int br`, `wr`), exact Cisco error messages (`% Invalid input detected at '^' marker.`, `% Ambiguous command: "..."`, `% Incomplete command.`), contextual `?` help, `Tab` completion, `no` form negation, `do` exec-from-config, and `running-config` vs `startup-config` (NVRAM).
- Clean-room: zero copied IOS firmware text beyond standard public Cisco CLI syntax & educational banners.

## Review Focus

1. **Ambiguous Prefix Collision:** Typing `sh i` when both `show interfaces` and `show ip` exist must return `% Ambiguous command: "sh i"` rather than silently picking the first alphabetically. *(Pinned by Task 1 test `reports_ambiguous_prefix_and_aligned_invalid_caret`)*
2. **Exact `^` Caret Alignment on Bad Token:** Typing `ip address 192.168.1.1 999.0.0.0` must align the `^` marker directly underneath `999.0.0.0`, accounting for prompt length and spaces. *(Pinned by Task 1 test `reports_ambiguous_prefix_and_aligned_invalid_caret`)*
3. **Interface Name Normalization & Shorthands:** `int g0/0`, `int gi0/0`, `int gig0/0`, `int GigabitEthernet0/0`, `int fa0/1`, `int s0/0/0`, and `int g0/0.10` must all resolve unambiguously to canonical port names (and reject non-existent ports like `g0/9` cleanly). *(Pinned by Task 3 test `normalizes_interface_shorthands_and_rejects_nonexistent_port`)*
4. **Power Cycle Persistence (`running-config` vs `startup-config`):** Configuring an IP without running `copy running-config startup-config` (`wr`) followed by `reload` or `powerCycleAll()` must lose the IP; saving first must restore it completely after reboot! *(Pinned by Task 4 test `reload_restores_saved_startup_config_and_drops_unsaved_changes`)*
5. **`do` Command Execution from Nested Config Modes:** Running `do show ip interface brief` or `do wr` from `(config-if)#` or `(config-router)#` must execute in Privileged EXEC without altering the user's current config mode or active interface context. *(Pinned by Task 3 test `do_command_executes_without_leaving_interface_mode`)*

---

## File Structure

- `packages/cli_framework/pubspec.yaml` — Pure Dart package depending on `sim_core`.
- `packages/cli_framework/lib/cli_framework.dart` — Barrel export.
- `packages/cli_framework/lib/src/command_tree.dart` — `CliTokenSpec`, `CommandNode`, `CommandTree`, `CommandMatchResult`, `TabCompleteResult`, `CliHelpItem`.
- `packages/cli_framework/lib/src/terminal_session.dart` — `CliModeContext`, `CliExecutionResult`, `TerminalSession`.
- `packages/cli_framework/lib/src/vendor_plugin.dart` — `DeviceTemplate`, `CliDialect`, `VendorPlugin`, `VendorRegistry`.
- `packages/vendor_cisco/pubspec.yaml` — Pure Dart package depending on `sim_core` and `cli_framework`.
- `packages/vendor_cisco/lib/vendor_cisco.dart` — Barrel export.
- `packages/vendor_cisco/lib/src/cisco_catalog.dart` — `CiscoVendorPlugin`, 7 device templates (`cisco_1941`, `cisco_2911`, `cisco_2960`, `cisco_3560`, `generic_pc`, `generic_server`, `generic_hub`).
- `packages/vendor_cisco/lib/src/cisco_interface_parser.dart` — Canonical interface/sub-interface shorthand resolver (`g0/0` → `GigabitEthernet0/0`).
- `packages/vendor_cisco/lib/src/cisco_ios_dialect.dart` — `CiscoIosDialect` wiring all 9 Cisco IOS modes.
- `packages/vendor_cisco/lib/src/commands/exec_commands.dart` — User & Privileged EXEC (`enable`, `disable`, `ping`, `traceroute`, all `show` commands, `copy`, `wr`, `erase`, `reload`, `clear`).
- `packages/vendor_cisco/lib/src/commands/config_commands.dart` — Global, Interface, Sub-Interface, VLAN, Router RIP/OSPF, DHCP Pool, and Line commands.
- `packages/vendor_cisco/lib/src/cisco_running_config.dart` — `CiscoRunningConfigRenderer` (`show running-config` & `startup-config` serialization + replay on boot).
- `packages/vendor_cisco/lib/src/host_cli_session.dart` — `HostCliSession` for PC/Server Command Prompt (`ipconfig`, `ping`, `tracert`, `arp -a`, `nslookup`, `help`).

---

### Task 1: Vendor-Neutral `CommandTree` Parser & `TerminalSession`

**Files:**
- Modify: `pubspec.yaml` (add `packages/cli_framework` and `packages/vendor_cisco` to workspace)
- Create: `packages/cli_framework/pubspec.yaml`
- Create: `packages/cli_framework/lib/cli_framework.dart`
- Create: `packages/cli_framework/lib/src/command_tree.dart`
- Create: `packages/cli_framework/lib/src/terminal_session.dart`
- Create: `packages/cli_framework/lib/src/vendor_plugin.dart`
- Test: `packages/cli_framework/test/command_tree_test.dart`

**Interfaces:**
- Consumes: `DeviceNode`, `Topology`, `SimulationEngine` from `sim_core`.
- Produces:
  - `CommandTree.match(List<String> tokens) -> CommandMatchResult`
  - `CommandTree.complete(String input) -> TabCompleteResult`
  - `CommandTree.helpFor(String input) -> List<CliHelpItem>`
  - `TerminalSession(DeviceNode device, CliDialect dialect, Topology topology, SimulationEngine engine)` with `prompt`, `currentMode`, `outputLines`, `executeLine(String)`, `tabComplete(String)`, `contextHelp(String)`, `ctrlZ()`, `historyUp()`, `historyDown()`, `appendSyslog(String)`
  - `VendorPlugin`, `CliDialect`, `DeviceTemplate`, `VendorRegistry`

- [ ] **Step 1: Add `packages/cli_framework` package manifest and update workspace `pubspec.yaml`**
  Run `dart pub get`.

- [ ] **Step 2: Write failing tests in `packages/cli_framework/test/command_tree_test.dart`**

```dart
import 'package:cli_framework/cli_framework.dart';
import 'package:test/test.dart';

void main() {
  test('matches unambiguous shortest prefix and supports tab completion and ? help', () {
    final tree = CommandTree([
      CommandNode.keyword('show', help: 'Show running system information', children: [
        CommandNode.keyword('ip', help: 'IP information', children: [
          CommandNode.keyword('interface', help: 'IP interface status', children: [
            CommandNode.keyword('brief', help: 'Brief summary', handler: (_, __) => 'OK_BRIEF'),
          ]),
        ]),
        CommandNode.keyword('interfaces', help: 'Interface status', handler: (_, __) => 'OK_INT'),
      ]),
    ]);
    expect(tree.match(['sh', 'ip', 'int', 'br']).status, MatchStatus.exact);
    expect(tree.complete('sh ip int br').completedText, 'show ip interface brief ');
    expect(tree.helpFor('sh ').map((h) => h.token), containsAll(['ip', 'interfaces']));
  });

  test('reports_ambiguous_prefix_and_aligned_invalid_caret', () {
    final tree = CommandTree([
      CommandNode.keyword('show', help: 'Show', children: [
        CommandNode.keyword('ip', help: 'IP'),
        CommandNode.keyword('interfaces', help: 'Interfaces'),
      ]),
    ]);
    final ambig = tree.match(['sh', 'i']);
    expect(ambig.status, MatchStatus.ambiguous);
    expect(ambig.errorMessage('sh i'), '% Ambiguous command: "sh i"');

    final inv = tree.match(['sh', 'zebra']);
    expect(inv.status, MatchStatus.invalid);
    expect(inv.badTokenIndex, 1);
    expect(inv.formatInvalidCaret('sh zebra', promptLength: 7), contains('^'));
    expect(inv.formatInvalidCaret('sh zebra', promptLength: 7), contains("% Invalid input detected at '^' marker."));
  });
}
```

- [ ] **Step 3: Run test to verify it fails**
  Run: `dart test packages/cli_framework/test/command_tree_test.dart`
  Expected: FAIL.

- [ ] **Step 4: Implement `CommandTree`, `TerminalSession`, and `VendorPlugin` contracts**
  - Prefix matcher resolves keywords case-insensitively; returns `MatchStatus.ambiguous` when `> 1` keyword children match a prefix; falls through to typed argument nodes (`ipv4`, `mask`, `intRange`, `word`, `restOfLine`) when no keyword matches.
  - `TerminalSession` manages mode stack, `historyUp()`/`historyDown()`, `ctrlZ()` returning to privileged EXEC, and subscribes to `SimulationEngine.syslogStream` for its own `device.id`.

- [ ] **Step 5: Run tests to verify they pass**
  Run: `dart test packages/cli_framework/test/command_tree_test.dart`
  Expected: PASS.

- [ ] **Step 6: Commit**
  ```bash
  git add pubspec.yaml packages/cli_framework
  git commit -m "feat(cli_framework): implement vendor-neutral CommandTree, TerminalSession, and VendorPlugin"
  ```

---

### Task 2: `CiscoVendorPlugin` & Cisco Device Catalog

**Files:**
- Create: `packages/vendor_cisco/pubspec.yaml`
- Create: `packages/vendor_cisco/lib/vendor_cisco.dart`
- Create: `packages/vendor_cisco/lib/src/cisco_catalog.dart`
- Test: `packages/vendor_cisco/test/cisco_catalog_test.dart`

**Interfaces:**
- Consumes: `VendorPlugin`, `DeviceTemplate`, `VendorRegistry` from `cli_framework`; `DeviceNode`, `Port`, `MacAddress` from `sim_core`.
- Produces:
  - `CiscoVendorPlugin` (`vendorId == 'cisco'`)
  - Templates: `cisco_1941` (`GigabitEthernet0/0..0/1`, `Serial0/0/0..0/0/1`, `Console0`; ports default `adminUp: false`), `cisco_2911` (`GigabitEthernet0/0..0/2`, `Serial0/0/0..0/0/1`, `Console0`), `cisco_2960` (`FastEthernet0/1..0/24`, `GigabitEthernet0/1..0/2`, `Console0`; ports default `adminUp: true`, VLAN 1), `cisco_3560` (`FastEthernet0/1..0/24`, `GigabitEthernet0/1..0/2`, `Console0`, L3 switch), `generic_pc` (`FastEthernet0`, `RS232`), `generic_server` (`FastEthernet0`, DHCP/DNS/HTTP services config), `generic_hub` (`FastEthernet0..5`).

- [ ] **Step 1: Create `packages/vendor_cisco/pubspec.yaml` and write failing test `packages/vendor_cisco/test/cisco_catalog_test.dart`**

```dart
import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';
import 'package:test/test.dart';

void main() {
  test('CiscoVendorPlugin registers 7 templates with authentic default port states', () {
    final registry = VendorRegistry()..register(CiscoVendorPlugin());
    final cisco = registry.byId('cisco');
    expect(cisco.deviceTemplates.length, 7);

    final r1 = cisco.instantiate('cisco_1941', id: 'r1', displayName: 'Router0', x: 10, y: 20);
    expect(r1.ports.keys, containsAll(['GigabitEthernet0/0', 'GigabitEthernet0/1', 'Serial0/0/0', 'Serial0/0/1', 'Console0']));
    expect(r1.ports['GigabitEthernet0/0']!.adminUp, isFalse);

    final sw = cisco.instantiate('cisco_2960', id: 'sw1', displayName: 'Switch0', x: 30, y: 40);
    expect(sw.ports['FastEthernet0/1']!.adminUp, isTrue);
    expect(sw.ports['FastEthernet0/1']!.accessVlan, 1);
    expect(sw.vlans[1], 'default');
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `dart test packages/vendor_cisco/test/cisco_catalog_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `CiscoVendorPlugin` and device templates in `cisco_catalog.dart`**
  Assign deterministic unique MAC addresses per port (`MacAddress.generateDeterministic`) and authentic Cisco hardware port naming.

- [ ] **Step 4: Run tests to verify they pass**
  Run: `dart test packages/vendor_cisco/test/cisco_catalog_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): add CiscoVendorPlugin and 7 default Cisco/end-device templates"
  ```

---

### Task 3: Cisco IOS Core EXEC, Global, Interface & Sub-Interface Commands

**Files:**
- Create: `packages/vendor_cisco/lib/src/cisco_interface_parser.dart`
- Create: `packages/vendor_cisco/lib/src/cisco_ios_dialect.dart`
- Create: `packages/vendor_cisco/lib/src/commands/exec_commands.dart`
- Create: `packages/vendor_cisco/lib/src/commands/config_commands.dart`
- Modify: `packages/vendor_cisco/lib/src/cisco_catalog.dart` (wire `createCliDialect`)
- Test: `packages/vendor_cisco/test/cisco_ios_core_test.dart`

**Interfaces:**
- Consumes: `CommandTree`, `TerminalSession`, `CiscoVendorPlugin`, `SimulationEngine`, `Topology`.
- Produces:
  - `CiscoInterfaceParser.resolve(DeviceNode device, String rawName) -> ResolvedInterface?` (handles `g0/0`, `gi0/0`, `gig0/0`, `fa0/1`, `s0/0/0`, `vlan10`, `g0/0.10`)
  - `CiscoIosDialect` supporting modes: `userExec` (`>`), `privExec` (`#`), `globalConfig` (`(config)#`), `interfaceConfig` (`(config-if)#`), `subInterfaceConfig` (`(config-subif)#`), `lineConfig` (`(config-line)#`)
  - Commands: `enable`, `disable`, `configure terminal`, `exit`, `end`, `hostname`, `enable secret`, `banner motd`, `interface <if>`, `ip address <ip> <mask>`, `no ip address`, `shutdown`, `no shutdown`, `description`, `clock rate`, `encapsulation dot1Q <vlan> [native]`, `ip route <net> <mask> <nextHop|if> [ad]`, `no ip route ...`, `ip default-gateway`, `ip routing`, `ping`, `traceroute`, `show ip interface brief`, `show interfaces`, `show ip route`, `show arp`, `show version`, `do <exec-cmd>`.

- [ ] **Step 1: Write failing tests in `packages/vendor_cisco/test/cisco_ios_core_test.dart`**

```dart
import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';
import 'package:test/test.dart';

void main() {
  test('configures router interface with abbreviated commands and emits LINK-5-CHANGED syslog', () {
    final plugin = CiscoVendorPlugin();
    final topo = Topology();
    final r1 = plugin.instantiate('cisco_1941', id: 'r1', displayName: 'Router0', x: 0, y: 0);
    final sw1 = plugin.instantiate('cisco_2960', id: 'sw1', displayName: 'Switch0', x: 100, y: 0);
    topo..addDevice(r1)..addDevice(sw1);
    topo.connect('r1', 'GigabitEthernet0/0', 'sw1', 'FastEthernet0/1', CableType.copperStraightThrough);
    final engine = SimulationEngine(topo);
    final term = TerminalSession(r1, plugin.createCliDialect(r1, topo, engine), topo, engine);

    expect(term.prompt, 'Router>');
    term.executeLine('en');
    expect(term.prompt, 'Router#');
    term.executeLine('conf t');
    term.executeLine('hostname R1');
    expect(term.prompt, 'R1(config)#');
    term.executeLine('int g0/0');
    expect(term.prompt, 'R1(config-if)#');
    term.executeLine('ip add 192.168.1.1 255.255.255.0');
    final res = term.executeLine('no shut');
    expect(res.output, contains('%LINK-5-CHANGED: Interface GigabitEthernet0/0, changed state to up'));
    term.executeLine('end');
    final brief = term.executeLine('sh ip int br');
    expect(brief.output, contains('GigabitEthernet0/0'));
    expect(brief.output, contains('192.168.1.1'));
  });

  test('normalizes_interface_shorthands_and_rejects_nonexistent_port', () {
    final r1 = CiscoVendorPlugin().instantiate('cisco_1941', id: 'r1', displayName: 'R1', x: 0, y: 0);
    expect(CiscoInterfaceParser.resolve(r1, 'g0/0')?.canonicalName, 'GigabitEthernet0/0');
    expect(CiscoInterfaceParser.resolve(r1, 'gi0/1')?.canonicalName, 'GigabitEthernet0/1');
    expect(CiscoInterfaceParser.resolve(r1, 's0/0/0')?.canonicalName, 'Serial0/0/0');
    expect(CiscoInterfaceParser.resolve(r1, 'g0/0.10')?.isSubInterface, isTrue);
    expect(CiscoInterfaceParser.resolve(r1, 'g0/9'), isNull);
  });

  test('do_command_executes_without_leaving_interface_mode', () {
    // Enter R1(config-if)# on g0/0, run `do show ip interface brief`, verify output contains GigabitEthernet0/0 and prompt remains `R1(config-if)#`.
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `dart test packages/vendor_cisco/test/cisco_ios_core_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `CiscoInterfaceParser`, `CiscoIosDialect`, `exec_commands.dart`, and `config_commands.dart`**
  Ensure `no shutdown` emits authentic `%LINK-5-CHANGED` & `%LINEPROTO-5-UPDOWN` syslogs, `end` emits `%SYS-5-CONFIG_I`, and `do <cmd>` delegates cleanly to the Privileged EXEC `CommandTree` without popping the mode stack.

- [ ] **Step 4: Run tests to verify they pass**
  Run: `dart test packages/vendor_cisco/test/cisco_ios_core_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): implement Cisco IOS core EXEC, global, and interface commands"
  ```

---

### Task 4: Switching (VLAN/Trunk/STP), Dynamic Routing (RIP/OSPF), DHCP & Running-Config Renderer

**Files:**
- Create: `packages/vendor_cisco/lib/src/cisco_running_config.dart`
- Modify: `packages/vendor_cisco/lib/src/cisco_ios_dialect.dart` (add `vlanConfig`, `routerRip`, `routerOspf`, `dhcpPool` modes)
- Modify: `packages/vendor_cisco/lib/src/commands/exec_commands.dart` (add `show running-config`, `show startup-config`, `show vlan brief`, `show mac address-table`, `show interfaces trunk`, `show spanning-tree`, `show ip ospf neighbor`, `show ip dhcp binding`, `copy running-config startup-config`, `wr`, `erase startup-config`, `reload`)
- Modify: `packages/vendor_cisco/lib/src/commands/config_commands.dart` (add `vlan <id>`, `name`, `switchport mode access|trunk`, `switchport access vlan`, `switchport trunk allowed|native vlan`, `spanning-tree portfast`, `spanning-tree vlan <id> priority`, `router rip`, `version 2`, `network`, `no auto-summary`, `router ospf <pid>`, `network <ip> <wc> area <id>`, `ip dhcp excluded-address`, `ip dhcp pool`, `default-router`, `dns-server`)
- Test: `packages/vendor_cisco/test/cisco_ios_switching_routing_test.dart`

**Interfaces:**
- Consumes: `CiscoIosDialect`, `SwitchEngine`, `RipProcess`, `OspfProcess`, `DhcpProcess`, `SimulationEngine`.
- Produces:
  - `CiscoRunningConfigRenderer.render(DeviceNode device) -> List<String>`
  - `CiscoVendorPlugin.renderRunningConfig(DeviceNode)` & `applyConfigLines(DeviceNode, List<String>, Topology, SimulationEngine)`

- [ ] **Step 1: Write failing tests in `packages/vendor_cisco/test/cisco_ios_switching_routing_test.dart`**

```dart
import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';
import 'package:test/test.dart';

void main() {
  test('switch VLAN, trunk, and show vlan brief / show running-config work cleanly', () {
    // On Catalyst 2960: `en`, `conf t`, `vlan 10`, `name SALES`, `exit`, `int fa0/1`, `switchport mode access`, `switchport access vlan 10`, `int fa0/24`, `switchport mode trunk`, `end`.
    // Assert `show vlan brief` displays `10 SALES active Fa0/1` and `show running-config` contains `switchport access vlan 10` and `switchport mode trunk`.
  });

  test('reload_restores_saved_startup_config_and_drops_unsaved_changes', () {
    // Configure hostname R_SAVED and g0/0 10.0.0.1/24 + no shut, run `wr`.
    // Change hostname to R_UNSAVED (do NOT save). Run `reload`.
    // Assert hostname returns to `R_SAVED` and g0/0 retains `10.0.0.1`.
  });

  test('OSPF and DHCP IOS CLI commands configure sim_core processes directly', () {
    // Configure `router ospf 1` + `network 10.0.0.0 0.0.0.255 area 0` and `ip dhcp pool LAN` + `network 192.168.1.0 255.255.255.0` + `default-router 192.168.1.1`.
    // Assert device.ospfConfig and device.dhcpPools reflect exact entries and `show running-config` emits them.
  });
}
```

- [ ] **Step 2: Run test to verify it fails**
  Run: `dart test packages/vendor_cisco/test/cisco_ios_switching_routing_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement switching/routing/DHCP IOS commands and `CiscoRunningConfigRenderer`**
  Ensure `copy running-config startup-config` (`wr`) snapshots `CiscoRunningConfigRenderer.render(device)` into `device.startupConfig`, and `reload` / `powerCycleAll` resets volatile state and replays `startupConfig` via `applyConfigLines`.

- [ ] **Step 4: Run tests to verify they pass**
  Run: `dart test packages/vendor_cisco/test/cisco_ios_switching_routing_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): add VLAN, STP, RIP/OSPF, DHCP CLI commands and running-config renderer"
  ```

---

### Task 5: End-Device `HostCliSession` & Full-Course 5-Lab Headless Verification Suite

**Files:**
- Create: `packages/vendor_cisco/lib/src/host_cli_session.dart`
- Modify: `packages/vendor_cisco/lib/vendor_cisco.dart`
- Test: `packages/vendor_cisco/test/course_labs_integration_test.dart`

**Interfaces:**
- Consumes: `SimulationEngine`, `Topology`, `CiscoVendorPlugin`, `TerminalSession`.
- Produces:
  - `HostCliSession(DeviceNode host, Topology topology, SimulationEngine engine)` with `prompt` (`C:\>`), `executeLine(String)` supporting `help`/`?`, `ipconfig`, `ipconfig /all`, `ipconfig /renew`, `ipconfig /release`, `ping <ip|host>`, `tracert <ip|host>`, `arp -a`, `nslookup <host>`.

- [ ] **Step 1: Write failing integration suite in `packages/vendor_cisco/test/course_labs_integration_test.dart`**

```dart
import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';
import 'package:test/test.dart';

void main() {
  test('Lab 1: Two-PC LAN via 2960 Switch — ipconfig, ping, arp -a', () {
    // PC0 (192.168.1.10/24) <-> SW0 (Fa0/1, Fa0/2) <-> PC1 (192.168.1.11/24); fastForward(35000).
    // Assert hostCli(pc0).executeLine('ping 192.168.1.11') contains 'Reply from 192.168.1.11' and 'Lost = 0' or 'Lost = 1', and 'arp -a' lists 192.168.1.11.
  });
  test('Lab 2: Multi-Router Static Routing — CLI setup + tracert across 2 routers', () {
    // PC0 (10.0.1.10/24) - R1 (10.0.1.1, 10.0.12.1/30) - R2 (10.0.12.2/30, 10.0.2.1) - PC1 (10.0.2.10/24); static routes entered via Cisco IOS CLI.
    // Assert hostCli(pc0).executeLine('tracert 10.0.2.10') lists 3 hops: 10.0.1.1, 10.0.12.2, 10.0.2.10.
  });
  test('Lab 3: Router-on-a-Stick Inter-VLAN Routing (VLAN 10 <-> VLAN 20 via 1941 + 2960)', () {
    // Configure SW0 (vlan 10, vlan 20, Fa0/1 access 10, Fa0/2 access 20, Gig0/1 trunk) and R1 (g0/0 no shut, g0/0.10 dot1Q 10 = 10.10.0.1, g0/0.20 dot1Q 20 = 10.20.0.1) via IOS CLI.
    // Assert PC0 (10.10.0.10) pings PC1 (10.20.0.10) with Reply from 10.20.0.10.
  });
  test('Lab 4: OSPF Area 0 + Router DHCP Pool — PC runs ipconfig /renew and pings remote LAN', () {
    // Configure R1 & R2 with `router ospf 1` area 0 and R1 with `ip dhcp pool LAN` (192.168.10.0/24, excluded .1-.10); fastForward(45000).
    // Assert hostCli(pc0).executeLine('ipconfig /renew') assigns 192.168.10.11 and ping to R2 LAN PC succeeds.
  });
  test('Lab 5: Dual-Switch Redundant STP Loop + Server-PT DNS/HTTP lookup', () {
    // SW1 (priority 4096) & SW2 with 2 redundant links + PC0 + Server0 (DNS web.lab.local -> 192.168.5.5, HTTP index.html).
    // FastForward(35000); assert SW2 blocks 1 redundant port (stpBlockingAmber), `nslookup web.lab.local` resolves 192.168.5.5, and engine.httpGet returns 200.
  });
}
```
*(Each test configures Cisco devices purely through `TerminalSession.executeLine(...)` and verifies from PC `HostCliSession.executeLine(...)` — proving the full headless Packet Tracer core works end-to-end!)*

- [ ] **Step 2: Run test to verify it fails**
  Run: `dart test packages/vendor_cisco/test/course_labs_integration_test.dart`
  Expected: FAIL (`HostCliSession` undefined).

- [ ] **Step 3: Implement `HostCliSession` in `packages/vendor_cisco/lib/src/host_cli_session.dart`**
  Format outputs authentically to Packet Tracer's PC Command Prompt (`Reply from ...: bytes=32 time<1ms TTL=128`, `Request timed out.`, Windows-style `ipconfig` & `arp -a` tables).

- [ ] **Step 4: Run ALL pure-Dart workspace tests**
  Run: `dart test packages/sim_core packages/cli_framework packages/vendor_cisco`
  Expected: ALL unit and 5 end-to-end course lab integration tests PASS.

- [ ] **Step 5: Commit**
  ```bash
  git add packages/vendor_cisco
  git commit -m "feat(vendor_cisco): add HostCliSession and 5-lab end-to-end headless verification suite"
  ```
