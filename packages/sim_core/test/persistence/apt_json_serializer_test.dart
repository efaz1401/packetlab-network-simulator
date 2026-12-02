import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  test(
    'round-trips devices, startupConfig, deterministic MACs, links, notes, and scenarios without runtime tables',
    () {
      final lab = (LabBuilder()
            ..router('r0', ifaces: {'GigabitEthernet0/0': '192.168.1.1/24'})
            ..pc('pc0', ip: '192.168.1.10/24', gateway: '192.168.1.1')
            ..link('pc0:FastEthernet0', 'r0:GigabitEthernet0/0'))
          .build();
      lab.dev('r0').saveStartup();
      lab.topology.notes.add(
        CanvasNote(
          id: 'n1',
          x: 50,
          y: 50,
          text: '192.168.1.0/24',
          colorHex: '#FFF59D',
        ),
      );
      final origMac = lab.dev('r0').macFor('GigabitEthernet0/0');

      final raw = AptJsonSerializer.encode(
        AptDocument(
          title: 'Lab 1',
          instructions: 'Ping pc0 to r0.',
          topology: lab.topology,
          scenarios: const [
            SavedScenario(
              name: 'Scenario 0',
              pdus: [
                SavedPduSpec(
                  srcId: 'pc0',
                  dstId: 'r0',
                  type: ProtocolType.icmp,
                  colorHex: '#4CAF50',
                ),
              ],
            ),
          ],
        ),
      );
      expect(raw, contains('"format": "android-packet-tracer"'));
      expect(raw, contains('"schemaVersion": 1'));
      expect(raw, isNot(contains('"cam"')));
      expect(raw, isNot(contains('"arp"')));

      final decoded = AptJsonSerializer.decode(
        raw,
        deviceFactory: LabBuilder.reconstructDevice,
      );
      expect(decoded.title, 'Lab 1');
      expect(decoded.instructions, 'Ping pc0 to r0.');
      expect(
        decoded.topology.devices['r0']!.macFor('GigabitEthernet0/0'),
        origMac,
      );
      expect(decoded.topology.devices['r0']!.startupConfig?.hostname, 'r0');
      expect(decoded.topology.notes.single.text, '192.168.1.0/24');
      expect(decoded.topology.links.length, 1);
      expect(decoded.scenarios.single.pdus.single.srcId, 'pc0');
    },
  );

  test(
    'rejects invalid JSON, foreign format, unsupported schemaVersion, and dangling links',
    () {
      expect(
        () => AptJsonSerializer.decode(
          '{bad',
          deviceFactory: LabBuilder.reconstructDevice,
        ),
        throwsA(isA<AptFormatException>()),
      );
      expect(
        () => AptJsonSerializer.decode(
          '{"format":"pkt","schemaVersion":1}',
          deviceFactory: LabBuilder.reconstructDevice,
        ),
        throwsA(isA<AptFormatException>()),
      );
      expect(
        () => AptJsonSerializer.decode(
          '{"format":"android-packet-tracer","schemaVersion":99,"devices":[],"links":[]}',
          deviceFactory: LabBuilder.reconstructDevice,
        ),
        throwsA(isA<AptFormatException>()),
      );
      expect(
        () => AptJsonSerializer.decode(
          '{"format":"android-packet-tracer","schemaVersion":1,"devices":[],"links":[{"id":"l1","cable":"copperStraight","a":"missing:Fa0","b":"missing2:Fa0"}]}',
          deviceFactory: LabBuilder.reconstructDevice,
        ),
        throwsA(isA<AptFormatException>()),
      );
    },
  );
}
