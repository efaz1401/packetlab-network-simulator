import 'dart:io';
import 'dart:math' as math;

import 'package:android_packet_tracer/labs/starter_labs_sheet.dart';
import 'package:android_packet_tracer/state/workspace_controller.dart';
import 'package:android_packet_tracer/storage/lab_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_core/sim_core.dart';

Rect _estimateConservativeNoteRect(CanvasNote note) {
  const maxWidth = 180.0;
  const innerTextWidth = 158.0;
  const charWidth = 7.4;
  const lineHeight = 17.0;
  var totalLines = 0;
  var maxRawWidth = 0.0;
  for (final raw in note.text.split('\n')) {
    final w = raw.length * charWidth;
    maxRawWidth = math.max(maxRawWidth, w);
    totalLines += math.max(1, (w / innerTextWidth).ceil());
  }
  final estW = (maxRawWidth + 24.0).clamp(48.0, maxWidth);
  final estH = totalLines * lineHeight + 14.0;
  return Rect.fromLTWH(note.x, note.y, estW, estH);
}

void main() {
  test('all_seven_starter_labs_load_with_non_overlapping_notes_and_pass_end_to_end_checks', () {
    final checks = <(String, String, String)>[
      ('assets/labs/01_basic_lan.apt.json', 'pc0', '192.168.1.11'),
      ('assets/labs/02_static_routing.apt.json', 'pc0', '10.0.2.10'),
      ('assets/labs/03_router_on_a_stick.apt.json', 'pc1', '10.0.20.10'),
      ('assets/labs/04_ospf_and_dhcp.apt.json', 'pc0', '192.168.20.10'),
      ('assets/labs/05_stp_and_web_dns.apt.json', 'pc0', '192.168.5.5'),
      ('assets/labs/06_nat_pat_and_acl.apt.json', 'pc0', '203.0.113.10'),
      ('assets/labs/07_port_security_and_ssh.apt.json', 'pc0', '10.70.1.2'),
    ];
    final storage = LabStorageService(Directory.systemTemp);
    for (final (path, srcId, dstIp) in checks) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: 'Missing $path');
      final ctrl = WorkspaceController(startTicker: false);
      final err = storage.loadFromJsonString(ctrl, file.readAsStringSync());
      expect(err, isNull, reason: path);
      expect(ctrl.labInstructions, isNotNull, reason: '$path missing instructions');

      // Zero note/device or note/note overlaps.
      final notes = ctrl.topology.notes;
      final noteRects = [for (final n in notes) _estimateConservativeNoteRect(n)];
      for (var i = 0; i < notes.length; i++) {
        final note = notes[i];
        final noteRect = noteRects[i];
        for (final dev in ctrl.topology.devices.values) {
          final deviceRect = Rect.fromCenter(
            center: Offset(dev.x, dev.y),
            width: 88,
            height: 76,
          ).inflate(8);
          expect(
            noteRect.overlaps(deviceRect),
            isFalse,
            reason:
                '$path: note ${note.id} ($noteRect) overlaps device ${dev.id} ($deviceRect)',
          );
        }
        for (var j = i + 1; j < notes.length; j++) {
          expect(
            noteRect.overlaps(noteRects[j]),
            isFalse,
            reason:
                '$path: note ${note.id} ($noteRect) overlaps note ${notes[j].id} (${noteRects[j]})',
          );
        }
      }

      ctrl.engine.fastForward(45000);
      if (path.contains('04_ospf_and_dhcp')) {
        final dhcp = ctrl.engine.startDhcpRenew('pc0', 'FastEthernet0');
        ctrl.engine.runUntil(() => dhcp.isDone);
      }
      final ping = ctrl.engine.startPing(srcId, Ipv4Address.parse(dstIp), count: 4);
      ctrl.engine.runUntil(() => ping.isDone);
      expect(
        ping.result.received,
        greaterThanOrEqualTo(3),
        reason: '$path ping $srcId -> $dstIp failed',
      );
      if (path.contains('05_stp_and_web_dns')) {
        final http = ctrl.engine.startHttpGet('pc0', 'http://web.lab.local/index.html');
        ctrl.engine.runUntil(() => http.isDone);
        expect(http.response?.statusCode, 200);
      }
      if (path.contains('06_nat_pat_and_acl')) {
        // HTTP from PC0 passes Extended ACL and gets PAT-translated.
        final http = ctrl.engine.startHttpGet('pc0', 'http://ext.lab.local/index.html');
        ctrl.engine.runUntil(() => http.isDone);
        expect(http.response?.statusCode, 200);
        expect(ctrl.topology.devices['r0']!.runtime.natTranslations, isNotEmpty);

        // Telnet to Public-Web is blocked by Extended ACL FIREWALL.
        final blockedTelnet = ctrl.engine.startTelnetProbe(
          'pc0',
          Ipv4Address.parse('203.0.113.10'),
        );
        ctrl.engine.runUntil(() => blockedTelnet.isDone, maxMs: 6000);
        expect(blockedTelnet.connected, isFalse);
      }
      if (path.contains('07_port_security_and_ssh')) {
        // Port Security learned PC-Admin MAC and SSHv2 works while Telnet is refused.
        final sw0 = ctrl.topology.devices['sw0']!;
        expect(
          sw0.config.interfaces['FastEthernet0/1']!.portSecurity?.enabled,
          isTrue,
        );
        final telnetRefused = ctrl.engine.startTelnetProbe(
          'pc0',
          Ipv4Address.parse('10.70.1.2'),
        );
        ctrl.engine.runUntil(() => telnetRefused.isDone, maxMs: 5000);
        expect(telnetRefused.connected, isFalse);

        final hostCli = ctrl.hostCliFor('pc0');
        hostCli.executeLine('ssh -l admin 10.70.1.2');
        ctrl.engine.runUntil(() => !hostCli.isJobRunning, maxMs: 5000);
        expect(hostCli.prompt, 'Password: ');
        hostCli.executeLine('cisco123');
        expect(hostCli.prompt, 'SW-SEC>');
      }
      ctrl.dispose();
    }
  });

  testWidgets('StarterLabsSheet lists all 7 bundled labs', (tester) async {
    String? pickedAsset;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StarterLabsSheet(
            onSelectAsset: (assetPath) => pickedAsset = assetPath,
          ),
        ),
      ),
    );
    expect(find.text('01 — Basic Switched LAN'), findsOneWidget);
    expect(find.text('05 — Redundant STP Loop + DNS & Web Server'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('07 — Switch Port Security & SSH Management'),
      120,
    );
    expect(find.text('06 — NAT/PAT & Extended ACL Firewall'), findsOneWidget);
    expect(find.text('07 — Switch Port Security & SSH Management'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('01 — Basic Switched LAN'),
      -120,
    );
    await tester.tap(find.text('01 — Basic Switched LAN'));
    await tester.pumpAndSettle();
    expect(pickedAsset, 'assets/labs/01_basic_lan.apt.json');
  });
}
