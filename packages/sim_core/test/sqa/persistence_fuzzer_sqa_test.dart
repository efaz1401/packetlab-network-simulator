import 'dart:convert';
import 'dart:math';

import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/lab_builder.dart';

void main() {
  const knownVendors = {'cisco'};
  const knownModels = {
    'cisco_1941',
    'cisco_2911',
    'cisco_2960',
    'cisco_3560',
    'generic_pc',
    'generic_server',
    'generic_hub',
  };

  DeviceNode strictDeviceFactory(Map<String, Object?> json) {
    final vendorId = (json['vendorId'] as String?) ?? 'cisco';
    final modelId = json['modelId'] as String?;
    if (!knownVendors.contains(vendorId)) {
      throw ArgumentError('Unknown vendorId "$vendorId"');
    }
    if (modelId == null || !knownModels.contains(modelId)) {
      throw ArgumentError('Unknown modelId "$modelId"');
    }
    return LabBuilder.reconstructDevice(json);
  }

  Map<String, Object?> baseValidDocMap() => <String, Object?>{
        'format': 'android-packet-tracer',
        'schemaVersion': 1,
        'title': 'Valid Base Lab',
        'instructions': 'Test instructions',
        'devices': <Object?>[
          <String, Object?>{
            'id': 'r0',
            'vendorId': 'cisco',
            'modelId': 'cisco_1941',
            'displayName': 'R0',
            'x': 120.0,
            'y': 140.0,
            'poweredOn': true,
            'config': <String, Object?>{
              'hostname': 'R0',
              'domainLookup': true,
              'passwordEncryption': false,
              'ipRouting': true,
              'interfaces': <String, Object?>{
                'GigabitEthernet0/0': <String, Object?>{
                  'name': 'GigabitEthernet0/0',
                  'adminUp': true,
                  'ip': '192.168.1.1',
                  'mask': '255.255.255.0',
                },
              },
              'staticRoutes': <Object?>[],
              'lines': <String, Object?>{
                'con 0': <String, Object?>{'login': false},
              },
              'vlans': <String, Object?>{'1': 'default'},
              'stpPriority': 32768,
              'dhcpExcluded': <Object?>[],
              'dhcpPools': <Object?>[],
            },
          },
          <String, Object?>{
            'id': 'pc0',
            'vendorId': 'cisco',
            'modelId': 'generic_pc',
            'displayName': 'PC0',
            'x': 300.0,
            'y': 140.0,
            'poweredOn': true,
            'config': <String, Object?>{
              'hostname': 'PC0',
              'interfaces': <String, Object?>{
                'FastEthernet0': <String, Object?>{
                  'name': 'FastEthernet0',
                  'adminUp': true,
                  'ip': '192.168.1.10',
                  'mask': '255.255.255.0',
                },
              },
            },
          },
          <String, Object?>{
            'id': 'sw0',
            'vendorId': 'cisco',
            'modelId': 'cisco_2960',
            'displayName': 'SW0',
            'x': 200.0,
            'y': 260.0,
            'poweredOn': true,
            'config': <String, Object?>{
              'hostname': 'SW0',
              'interfaces': <String, Object?>{
                'FastEthernet0/1': <String, Object?>{
                  'name': 'FastEthernet0/1',
                  'adminUp': true,
                },
              },
            },
          },
        ],
        'links': <Object?>[
          <String, Object?>{
            'id': 'lnk_1',
            'cable': 'copperCross',
            'a': 'r0:GigabitEthernet0/0',
            'b': 'pc0:FastEthernet0',
          },
        ],
        'notes': <Object?>[
          <String, Object?>{
            'id': 'note_1',
            'x': 40.0,
            'y': 40.0,
            'text': 'Test note',
            'colorHex': '#FFF59D',
          },
        ],
        'scenarios': <Object?>[
          <String, Object?>{
            'name': 'Scenario 0',
            'pdus': <Object?>[
              <String, Object?>{
                'srcId': 'pc0',
                'dstId': 'r0',
                'type': 'icmp',
                'colorHex': '#4CAF50',
              },
            ],
          },
        ],
      };

  String withDeviceConfigPatch(
    String deviceId,
    Map<String, Object?> configPatch,
  ) {
    final doc = baseValidDocMap();
    final devs = doc['devices']! as List<Object?>;
    for (final d in devs) {
      final map = d! as Map<String, Object?>;
      if (map['id'] == deviceId) {
        final cfg = map['config']! as Map<String, Object?>;
        cfg.addAll(configPatch);
      }
    }
    return jsonEncode(doc);
  }

  group('Persistence Fuzzer SQA (deterministic seed 2026)', () {
    test('rejects 50+ adversarial malformed .apt.json payloads cleanly with AptFormatException', () {
      final malformedCases = <({String name, String payload})>[
        // 1-8: Structural / JSON root malformations
        (name: 'empty string', payload: ''),
        (name: 'whitespace only', payload: '   \n\t  '),
        (
          name: 'truncated JSON',
          payload: '{"format":"android-packet-tracer","schemaVersion":1,"devices":['
        ),
        (name: 'binary garbage', payload: 'PK\x03\x04not-a-json-file'),
        (name: 'JSON array root', payload: '[]'),
        (name: 'JSON number root', payload: '42'),
        (name: 'JSON string root', payload: '"android-packet-tracer"'),
        (name: 'JSON bool/null root', payload: 'null'),
        // 9-18: Header, version, and top-level field malformations
        (
          name: 'wrong format',
          payload: jsonEncode({...baseValidDocMap(), 'format': 'pkt'})
        ),
        (
          name: 'missing schemaVersion',
          payload: jsonEncode(baseValidDocMap()..remove('schemaVersion'))
        ),
        (
          name: 'future schemaVersion 99',
          payload: jsonEncode({...baseValidDocMap(), 'schemaVersion': 99})
        ),
        (
          name: 'negative schemaVersion',
          payload: jsonEncode({...baseValidDocMap(), 'schemaVersion': -1})
        ),
        (
          name: 'string schemaVersion',
          payload: jsonEncode({...baseValidDocMap(), 'schemaVersion': '1'})
        ),
        (
          name: 'non-string title',
          payload: jsonEncode({...baseValidDocMap(), 'title': 12345})
        ),
        (
          name: 'non-string instructions',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'instructions': ['step 1'],
          })
        ),
        (
          name: 'missing devices key',
          payload: jsonEncode(baseValidDocMap()..remove('devices'))
        ),
        (
          name: 'devices is map instead of list',
          payload: jsonEncode({...baseValidDocMap(), 'devices': <String, Object?>{}})
        ),
        (
          name: 'missing links key',
          payload: jsonEncode(baseValidDocMap()..remove('links'))
        ),
        (
          name: 'links is string instead of list',
          payload: jsonEncode({...baseValidDocMap(), 'links': 'none'})
        ),
        // 19-34: Device fields, unknown vendor/model, and invalid coordinates
        (
          name: 'null element in devices list',
          payload: jsonEncode({...baseValidDocMap(), 'devices': <Object?>[null]})
        ),
        (
          name: 'device missing id',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'vendorId': 'cisco', 'modelId': 'generic_pc', 'x': 10, 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'device empty whitespace id',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': '   ', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'x': 10, 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'duplicate device id',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'x': 10, 'y': 10},
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'x': 20, 'y': 20},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'device missing modelId',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'x': 10, 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'unknown vendorId',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'juniper', 'modelId': 'generic_pc', 'x': 10, 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'unknown modelId',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'cisco_9999', 'x': 10, 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'non-numeric device coordinate',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'x': 'NaN', 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'unquoted NaN coordinate',
          payload:
              '{"format":"android-packet-tracer","schemaVersion":1,"devices":[{"id":"pc0","vendorId":"cisco","modelId":"generic_pc","x":NaN,"y":10}],"links":[]}'
        ),
        (
          name: 'Infinity coordinate (1e400)',
          payload:
              '{"format":"android-packet-tracer","schemaVersion":1,"devices":[{"id":"pc0","vendorId":"cisco","modelId":"generic_pc","x":1e400,"y":10}],"links":[]}'
        ),
        (
          name: 'negative device coordinate',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'x': -500, 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'huge device coordinate',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'x': 1e308, 'y': 10},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'non-finite note coordinate',
          payload:
              '{"format":"android-packet-tracer","schemaVersion":1,"devices":[],"links":[],"notes":[{"id":"n1","x":1e400,"y":20,"text":"hi"}]}'
        ),
        (
          name: 'non-bool poweredOn',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'poweredOn': 'yes'},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'non-map config on device',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'config': ['bad']},
            ],
            'links': <Object?>[],
          })
        ),
        (
          name: 'non-map startupConfig on device',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'devices': <Object?>[
              {'id': 'pc0', 'vendorId': 'cisco', 'modelId': 'generic_pc', 'startupConfig': 'bad'},
            ],
            'links': <Object?>[],
          })
        ),
        // 35-41: Topology & link errors
        (
          name: 'self-loop link',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'links': <Object?>[
              {
                'id': 'lnk_1',
                'cable': 'copperCross',
                'a': 'r0:GigabitEthernet0/0',
                'b': 'r0:GigabitEthernet0/1',
              },
            ],
          })
        ),
        (
          name: 'link to non-existent device',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'links': <Object?>[
              {
                'id': 'lnk_1',
                'cable': 'copperCross',
                'a': 'ghost:FastEthernet0',
                'b': 'r0:GigabitEthernet0/0',
              },
            ],
          })
        ),
        (
          name: 'link to non-existent port',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'links': <Object?>[
              {
                'id': 'lnk_1',
                'cable': 'copperCross',
                'a': 'pc0:FastEthernet99',
                'b': 'r0:GigabitEthernet0/0',
              },
            ],
          })
        ),
        (
          name: 'duplicate port occupancy',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'links': <Object?>[
              {
                'id': 'lnk_1',
                'cable': 'copperCross',
                'a': 'r0:GigabitEthernet0/0',
                'b': 'pc0:FastEthernet0',
              },
              {
                'id': 'lnk_2',
                'cable': 'copperStraight',
                'a': 'pc0:FastEthernet0',
                'b': 'sw0:FastEthernet0/1',
              },
            ],
          })
        ),
        (
          name: 'duplicate link id',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'links': <Object?>[
              {
                'id': 'lnk_1',
                'cable': 'copperCross',
                'a': 'r0:GigabitEthernet0/0',
                'b': 'pc0:FastEthernet0',
              },
              {
                'id': 'lnk_1',
                'cable': 'copperStraight',
                'a': 'r0:GigabitEthernet0/1',
                'b': 'sw0:FastEthernet0/1',
              },
            ],
          })
        ),
        (
          name: 'incompatible media cable',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'links': <Object?>[
              {
                'id': 'lnk_1',
                'cable': 'serialDce',
                'a': 'r0:GigabitEthernet0/0',
                'b': 'pc0:FastEthernet0',
              },
            ],
          })
        ),
        (
          name: 'malformed PortRef without colon',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'links': <Object?>[
              {
                'id': 'lnk_1',
                'cable': 'copperCross',
                'a': 'pc0',
                'b': 'r0:GigabitEthernet0/0',
              },
            ],
          })
        ),
        // 42-50: Invalid IPv4 / mask / MAC / SSH users / pools / routes / ACLs / NAT / portSecurity
        (
          name: 'invalid IPv4 on interface',
          payload: withDeviceConfigPatch('r0', {
            'interfaces': {
              'GigabitEthernet0/0': {
                'name': 'GigabitEthernet0/0',
                'adminUp': true,
                'ip': '999.1.2.3',
                'mask': '255.255.255.0',
              },
            },
          })
        ),
        (
          name: 'non-contiguous subnet mask on interface',
          payload: withDeviceConfigPatch('r0', {
            'interfaces': {
              'GigabitEthernet0/0': {
                'name': 'GigabitEthernet0/0',
                'adminUp': true,
                'ip': '10.0.0.1',
                'mask': '255.0.255.0',
              },
            },
          })
        ),
        (
          name: 'invalid MAC override on interface',
          payload: withDeviceConfigPatch('r0', {
            'interfaces': {
              'GigabitEthernet0/0': {
                'name': 'GigabitEthernet0/0',
                'adminUp': true,
                'macOverride': 'ZZZZ.0000.0001',
              },
            },
          })
        ),
        (
          name: 'invalid IPv4 in staticRoutes',
          payload: withDeviceConfigPatch('r0', {
            'staticRoutes': [
              {'network': '300.0.0.0', 'mask': '255.255.255.0', 'nextHop': '10.0.0.1'},
            ],
          })
        ),
        (
          name: 'invalid network/mask in dhcpPools',
          payload: withDeviceConfigPatch('r0', {
            'dhcpPools': [
              {'name': 'POOL1', 'network': 'bad.ip', 'mask': '255.255.255.0'},
            ],
          })
        ),
        (
          name: 'malformed dhcpExcluded short list (would RangeError)',
          payload: withDeviceConfigPatch('r0', {
            'dhcpExcluded': [
              ['10.0.0.1'],
            ],
          })
        ),
        (
          name: 'invalid IPv4 in accessLists',
          payload: withDeviceConfigPatch('r0', {
            'accessLists': {
              '10': {
                'name': '10',
                'type': 'standard',
                'entries': [
                  {'action': 'permit', 'srcIp': '999.9.9.9'},
                ],
              },
            },
          })
        ),
        (
          name: 'invalid IPv4 in staticNatRules',
          payload: withDeviceConfigPatch('r0', {
            'staticNatRules': [
              {'insideLocal': '192.168.1.50', 'insideGlobal': 'bad-ip'},
            ],
          })
        ),
        (
          name: 'invalid MAC string in portSecurity.allowedMacs',
          payload: withDeviceConfigPatch('sw0', {
            'interfaces': {
              'FastEthernet0/1': {
                'name': 'FastEthernet0/1',
                'adminUp': true,
                'portSecurity': {
                  'enabled': true,
                  'maxMacAddresses': 2,
                  'allowedMacs': ['not-a-valid-mac'],
                },
              },
            },
          })
        ),
        (
          name: 'invalid portSecurity maxMacAddresses <= 0',
          payload: withDeviceConfigPatch('sw0', {
            'interfaces': {
              'FastEthernet0/1': {
                'name': 'FastEthernet0/1',
                'adminUp': true,
                'portSecurity': {
                  'enabled': true,
                  'maxMacAddresses': 0,
                },
              },
            },
          })
        ),
        (
          name: 'invalid localUsers (sshUsers) non-string or empty',
          payload: withDeviceConfigPatch('r0', {
            'localUsers': {'admin': 12345},
          })
        ),
        (
          name: 'invalid localUsers empty username',
          payload: withDeviceConfigPatch('r0', {
            'localUsers': {'': 'secret'},
          })
        ),
        (
          name: 'invalid vtyTransportInput',
          payload: withDeviceConfigPatch('r0', {
            'vtyTransportInput': 'rdp',
          })
        ),
        // 55+: Null values in lists/maps & oversized invalid scenarios
        (
          name: 'null value in staticRoutes list',
          payload: withDeviceConfigPatch('r0', {
            'staticRoutes': [null],
          })
        ),
        (
          name: 'null value in interfaces map',
          payload: withDeviceConfigPatch('r0', {
            'interfaces': {'GigabitEthernet0/0': null},
          })
        ),
        (
          name: 'null value in vlans map',
          payload: withDeviceConfigPatch('sw0', {
            'vlans': {'1': null},
          })
        ),
        (
          name: 'null value in trunkAllowed list',
          payload: withDeviceConfigPatch('sw0', {
            'interfaces': {
              'FastEthernet0/1': {
                'name': 'FastEthernet0/1',
                'trunkAllowed': [10, null],
              },
            },
          })
        ),
        (
          name: 'null value in portSecurity allowedMacs',
          payload: withDeviceConfigPatch('sw0', {
            'interfaces': {
              'FastEthernet0/1': {
                'name': 'FastEthernet0/1',
                'portSecurity': {
                  'enabled': true,
                  'allowedMacs': [null],
                },
              },
            },
          })
        ),
        (
          name: 'null value in rip networks / passiveInterfaces',
          payload: withDeviceConfigPatch('r0', {
            'rip': {
              'networks': [null],
              'passiveInterfaces': [null],
            },
          })
        ),
        (
          name: 'null value in notes list',
          payload: jsonEncode({...baseValidDocMap(), 'notes': <Object?>[null]})
        ),
        (
          name: 'non-list notes field',
          payload: jsonEncode({...baseValidDocMap(), 'notes': 'bad'})
        ),
        (
          name: 'non-list scenarios field',
          payload: jsonEncode({...baseValidDocMap(), 'scenarios': <String, Object?>{}})
        ),
        (
          name: 'null value in scenarios list',
          payload: jsonEncode({...baseValidDocMap(), 'scenarios': <Object?>[null]})
        ),
        (
          name: 'scenario PDU with unknown protocol type',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'BadProto',
                'pdus': [
                  {'srcId': 'pc0', 'dstId': 'r0', 'type': 'http3'},
                ],
              },
            ],
          })
        ),
        (
          name: 'oversized scenario list (> 64 scenarios)',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              for (var i = 0; i < 120; i++)
                {'name': 'S$i', 'pdus': <Object?>[]},
            ],
          })
        ),
        (
          name: 'oversized scenario PDU list (> 500 PDUs)',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'Huge',
                'pdus': [
                  for (var i = 0; i < 600; i++)
                    {'srcId': 'pc0', 'dstId': 'r0', 'type': 'icmp'},
                ],
              },
            ],
          })
        ),
        (
          name: 'scenario PDU invalid destIp',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'BadIp',
                'pdus': [
                  {
                    'srcId': 'pc0',
                    'dstId': '999.0.0.1',
                    'type': 'tcp',
                    'destIp': '999.0.0.1',
                  },
                ],
              },
            ],
          })
        ),
        (
          name: 'scenario PDU non-int srcPort',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'BadSrcPort',
                'pdus': [
                  {
                    'srcId': 'pc0',
                    'dstId': 'r0',
                    'type': 'tcp',
                    'srcPort': '50000',
                  },
                ],
              },
            ],
          })
        ),
        (
          name: 'scenario PDU out-of-range dstPort',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'BadDstPort',
                'pdus': [
                  {
                    'srcId': 'pc0',
                    'dstId': 'r0',
                    'type': 'tcp',
                    'dstPort': 70000,
                  },
                ],
              },
            ],
          })
        ),
        (
          name: 'scenario PDU negative periodicIntervalMs',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'BadInterval',
                'pdus': [
                  {
                    'srcId': 'pc0',
                    'dstId': 'r0',
                    'type': 'udp',
                    'periodicIntervalMs': -50,
                  },
                ],
              },
            ],
          })
        ),
        (
          name: 'scenario PDU non-string customLabel',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'BadLabel',
                'pdus': [
                  {
                    'srcId': 'pc0',
                    'dstId': 'r0',
                    'type': 'http',
                    'customLabel': 123,
                  },
                ],
              },
            ],
          })
        ),
        (
          name: 'scenario PDU unknown status',
          payload: jsonEncode({
            ...baseValidDocMap(),
            'scenarios': [
              {
                'name': 'BadStatus',
                'pdus': [
                  {
                    'srcId': 'pc0',
                    'dstId': 'r0',
                    'type': 'icmp',
                    'status': 'bogus',
                  },
                ],
              },
            ],
          })
        ),
      ];

      expect(malformedCases.length, greaterThanOrEqualTo(50));

      for (final item in malformedCases) {
        expect(
          () => AptJsonSerializer.decode(
            item.payload,
            deviceFactory: strictDeviceFactory,
          ),
          throwsA(isA<AptFormatException>()),
          reason: 'Payload "${item.name}" did not throw AptFormatException',
        );
      }
    });

    test('deterministic seeded Random(2026) JSON mutation storm never leaks TypeError/RangeError/NoSuchMethodError', () {
      final rng = Random(2026);
      final encodedValid = jsonEncode(baseValidDocMap());

      for (var i = 0; i < 60; i++) {
        final doc = jsonDecode(encodedValid) as Map<String, Object?>;
        switch (i % 6) {
          case 0:
            // Truncate JSON at random offset.
            final cut = rng.nextInt(encodedValid.length);
            final mutated = encodedValid.substring(0, cut);
            expect(
              () => AptJsonSerializer.decode(mutated, deviceFactory: strictDeviceFactory),
              throwsA(isA<AptFormatException>()),
              reason: 'Truncated mutation #$i leaked non-AptFormatException',
            );
          case 1:
            // Corrupt a top-level field to wrong type.
            const keys = ['format', 'schemaVersion', 'title', 'instructions', 'devices', 'links', 'notes', 'scenarios'];
            final key = keys[rng.nextInt(keys.length)];
            const badVals = <Object?>[null, 999, true, 'corrupt', <Object?>[1, 2], <String, Object?>{'bad': 1}];
            doc[key] = badVals[rng.nextInt(badVals.length)];
            // Note: title: null / instructions: null are valid optional strings,
            // so force non-string invalid value if key is title/instructions.
            if ((key == 'title' || key == 'instructions') && doc[key] == null) {
              doc[key] = 12345;
            }
            expect(
              () => AptJsonSerializer.decode(jsonEncode(doc), deviceFactory: strictDeviceFactory),
              throwsA(isA<AptFormatException>()),
              reason: 'Top-level mutation #$i ($key=${doc[key]}) leaked unexpected error',
            );
          case 2:
            // Corrupt a device field.
            final devs = doc['devices']! as List<Object?>;
            final dev = devs[rng.nextInt(devs.length)]! as Map<String, Object?>;
            const dKeys = ['id', 'vendorId', 'modelId', 'displayName', 'x', 'y', 'poweredOn', 'config'];
            final dKey = dKeys[rng.nextInt(dKeys.length)];
            const badVals = <Object?>[null, -999, 1e308, 'bad', <Object?>[]];
            dev[dKey] = badVals[rng.nextInt(badVals.length)];
            if (dKey == 'vendorId' && (dev[dKey] == null || dev[dKey] == 'bad')) {
              dev[dKey] = 'bad_vendor';
            }
            if (dKey == 'displayName') dev[dKey] = rng.nextBool() ? 999 : <Object?>[];
            if (dKey == 'id' && dev[dKey] == 'bad') dev[dKey] = '   ';
            if (dKey == 'poweredOn') dev[dKey] = rng.nextBool() ? 'no' : 1;
            if (dKey == 'config') dev[dKey] = rng.nextBool() ? 'bad' : <Object?>[];
            if (dKey == 'x' || dKey == 'y') {
              dev[dKey] = rng.nextBool() ? 'nan' : -999;
            }
            expect(
              () => AptJsonSerializer.decode(jsonEncode(doc), deviceFactory: strictDeviceFactory),
              throwsA(isA<AptFormatException>()),
              reason: 'Device mutation #$i ($dKey=${dev[dKey]}) leaked unexpected error',
            );
          case 3:
            // Corrupt nested DeviceConfig field.
            final devs = doc['devices']! as List<Object?>;
            final cfg = (devs.first! as Map<String, Object?>)['config']! as Map<String, Object?>;
            const badTargets = ['hostname', 'interfaces', 'staticRoutes', 'vlans', 'dhcpExcluded', 'rip', 'ospf', 'localUsers'];
            final cKey = badTargets[rng.nextInt(badTargets.length)];
            cfg[cKey] = rng.nextBool() ? 12345 : <Object?>[null];
            expect(
              () => AptJsonSerializer.decode(jsonEncode(doc), deviceFactory: strictDeviceFactory),
              throwsA(isA<AptFormatException>()),
              reason: 'Config mutation #$i ($cKey=${cfg[cKey]}) leaked unexpected error',
            );
          case 4:
            // Corrupt link fields.
            final links = doc['links']! as List<Object?>;
            final link = links.first! as Map<String, Object?>;
            const lKeys = ['id', 'cable', 'a', 'b', 'dce'];
            final lKey = lKeys[rng.nextInt(lKeys.length)];
            link[lKey] = lKey == 'id'
                ? (rng.nextBool() ? '   ' : 42)
                : (rng.nextBool() ? 'invalid_ref' : 42);
            expect(
              () => AptJsonSerializer.decode(jsonEncode(doc), deviceFactory: strictDeviceFactory),
              throwsA(isA<AptFormatException>()),
              reason: 'Link mutation #$i ($lKey=${link[lKey]}) leaked unexpected error',
            );
          case 5:
            // Corrupt note or scenario.
            if (rng.nextBool()) {
              final notes = doc['notes']! as List<Object?>;
              (notes.first! as Map<String, Object?>)['x'] = -500;
            } else {
              final scenarios = doc['scenarios']! as List<Object?>;
              (scenarios.first! as Map<String, Object?>)['pdus'] = 'bad';
            }
            expect(
              () => AptJsonSerializer.decode(jsonEncode(doc), deviceFactory: strictDeviceFactory),
              throwsA(isA<AptFormatException>()),
              reason: 'Note/Scenario mutation #$i leaked unexpected error',
            );
        }
      }
    });

    test('direct DeviceConfig.fromJson rejects malformed maps with FormatException (zero TypeError/RangeError)', () {
      final badConfigs = <Map<String, Object?>>[
        {}, // missing hostname
        {'hostname': ''},
        {'hostname': 123},
        {'hostname': 'R1', 'interfaces': 'not-a-map'},
        {'hostname': 'R1', 'interfaces': {'Fa0': null}},
        {'hostname': 'R1', 'interfaces': {'Fa0': {'name': 123}}},
        {'hostname': 'R1', 'interfaces': {'Fa0': {'name': 'Fa0', 'ip': 123}}},
        {'hostname': 'R1', 'interfaces': {'Fa0': {'name': 'Fa0', 'trunkAllowed': [null]}}},
        {'hostname': 'R1', 'interfaces': {'Fa0': {'name': 'Fa0', 'trunkAllowed': [5000]}}},
        {'hostname': 'R1', 'interfaces': {'Fa0': {'name': 'Fa0', 'portSecurity': {'allowedMacs': ['bad']}}}},
        {'hostname': 'R1', 'staticRoutes': [null]},
        {'hostname': 'R1', 'dhcpExcluded': [<Object?>[]]},
        {'hostname': 'R1', 'dhcpPools': [{'name': ''}]},
        {'hostname': 'R1', 'vlans': {'1': 123}},
        {'hostname': 'R1', 'vlans': {'9999': 'BAD'}},
        {'hostname': 'R1', 'rip': {'networks': [null]}},
        {'hostname': 'R1', 'rip': {'passiveInterfaces': [123]}},
        {'hostname': 'R1', 'ospf': {'processId': 0}},
        {'hostname': 'R1', 'ospf': {'processId': 1, 'networks': [null]}},
        {'hostname': 'R1', 'accessLists': {'10': {'name': '10', 'type': 'standard', 'entries': [null]}}},
        {'hostname': 'R1', 'ipHosts': {'web': '999.0.0.1'}},
        {'hostname': 'R1', 'localUsers': {'admin': null}},
        {'hostname': 'R1', 'sshVersion': 9},
        {'hostname': 'R1', 'vtyTransportInput': 'ftp'},
      ];

      for (final bad in badConfigs) {
        expect(
          () => DeviceConfig.fromJson(bad),
          throwsA(isA<FormatException>()),
          reason: 'DeviceConfig.fromJson($bad) did not throw FormatException',
        );
      }
    });

    test('canonical v1.0.0-beta legacy .apt.json fixture decodes with 100% fidelity and safe Loop 3 defaults', () {
      // Exact v1.0.0-beta schema snapshot prior to Loop 3 additions:
      // omits accessLists, staticNatRules, patRules, portSecurity,
      // domainName, localUsers, ipHosts, rsaKeyBits, sshVersion,
      // vtyTransportInput, vtyLoginLocal, ospfCost, ospfPriority, scenarios.
      const legacyV1BetaFixture = '''
{
  "format": "android-packet-tracer",
  "schemaVersion": 1,
  "title": "Legacy v1.0.0-beta Lab",
  "instructions": "Verify connectivity between PC0 and R0.",
  "devices": [
    {
      "id": "r0",
      "vendorId": "cisco",
      "modelId": "cisco_1941",
      "displayName": "CoreRouter",
      "x": 220.0,
      "y": 140.0,
      "poweredOn": true,
      "config": {
        "hostname": "R0",
        "enableSecret": "cisco",
        "bannerMotd": "Authorized Personnel Only",
        "domainLookup": false,
        "passwordEncryption": true,
        "interfaces": {
          "GigabitEthernet0/0": {
            "name": "GigabitEthernet0/0",
            "description": "LAN Uplink",
            "adminUp": true,
            "ip": "192.168.10.1",
            "mask": "255.255.255.0"
          },
          "Serial0/0/0": {
            "name": "Serial0/0/0",
            "adminUp": true,
            "ip": "10.0.12.1",
            "mask": "255.255.255.252",
            "clockRate": 64000
          }
        },
        "staticRoutes": [
          {
            "network": "10.0.2.0",
            "mask": "255.255.255.0",
            "nextHop": "10.0.12.2",
            "ad": 1
          }
        ],
        "ipRouting": true,
        "lines": {
          "con 0": {"password": "class", "login": true},
          "vty 0 4": {"password": "vtypw", "login": true}
        },
        "vlans": {"1": "default"},
        "stpPriority": 32768,
        "dhcpExcluded": [["192.168.10.1", "192.168.10.10"]],
        "dhcpPools": [
          {
            "name": "LAN10",
            "network": "192.168.10.0",
            "mask": "255.255.255.0",
            "defaultRouter": "192.168.10.1",
            "dnsServer": "192.168.10.5",
            "maxUsers": 254
          }
        ]
      },
      "startupConfig": {
        "hostname": "R0",
        "domainLookup": false,
        "passwordEncryption": true,
        "interfaces": {
          "GigabitEthernet0/0": {
            "name": "GigabitEthernet0/0",
            "adminUp": true,
            "ip": "192.168.10.1",
            "mask": "255.255.255.0"
          }
        },
        "staticRoutes": [],
        "ipRouting": true,
        "lines": {"con 0": {"login": false}},
        "vlans": {"1": "default"},
        "stpPriority": 32768,
        "dhcpExcluded": [],
        "dhcpPools": []
      }
    },
    {
      "id": "sw0",
      "vendorId": "cisco",
      "modelId": "cisco_2960",
      "displayName": "AccessSwitch",
      "x": 220.0,
      "y": 260.0,
      "poweredOn": true,
      "config": {
        "hostname": "SW0",
        "domainLookup": true,
        "passwordEncryption": false,
        "interfaces": {
          "FastEthernet0/1": {
            "name": "FastEthernet0/1",
            "adminUp": true,
            "mode": "access",
            "accessVlan": 10,
            "portFast": true
          },
          "GigabitEthernet0/1": {
            "name": "GigabitEthernet0/1",
            "adminUp": true,
            "mode": "trunk",
            "nativeVlan": 99,
            "trunkAllowed": [1, 10, 99]
          }
        },
        "staticRoutes": [],
        "ipRouting": false,
        "lines": {"con 0": {"login": false}},
        "vlans": {"1": "default", "10": "USERS", "99": "NATIVE"},
        "stpPriority": 24576,
        "dhcpExcluded": [],
        "dhcpPools": []
      }
    },
    {
      "id": "pc0",
      "vendorId": "cisco",
      "modelId": "generic_pc",
      "displayName": "PC0",
      "x": 80.0,
      "y": 260.0,
      "poweredOn": true,
      "config": {
        "hostname": "PC0",
        "domainLookup": true,
        "passwordEncryption": false,
        "interfaces": {
          "FastEthernet0": {
            "name": "FastEthernet0",
            "adminUp": true,
            "ip": "192.168.10.20",
            "mask": "255.255.255.0",
            "mode": "access"
          }
        },
        "staticRoutes": [],
        "ipRouting": false,
        "host": {
          "dhcp": false,
          "gateway": "192.168.10.1",
          "dns": "192.168.10.5"
        },
        "lines": {"con 0": {"login": false}},
        "vlans": {"1": "default"},
        "stpPriority": 32768,
        "dhcpExcluded": [],
        "dhcpPools": []
      }
    }
  ],
  "links": [
    {
      "id": "lnk_1",
      "cable": "copperStraight",
      "a": "r0:GigabitEthernet0/0",
      "b": "sw0:GigabitEthernet0/1"
    },
    {
      "id": "lnk_2",
      "cable": "copperStraight",
      "a": "pc0:FastEthernet0",
      "b": "sw0:FastEthernet0/1"
    }
  ],
  "notes": [
    {
      "id": "note_1",
      "x": 60.0,
      "y": 40.0,
      "text": "v1.0.0-beta Topology",
      "colorHex": "#FFF59D"
    }
  ]
}
''';

      final doc = AptJsonSerializer.decode(
        legacyV1BetaFixture,
        deviceFactory: strictDeviceFactory,
      );

      expect(doc.title, 'Legacy v1.0.0-beta Lab');
      expect(doc.instructions, 'Verify connectivity between PC0 and R0.');
      expect(doc.scenarios, isEmpty);
      expect(doc.topology.devices.keys, containsAll(['r0', 'sw0', 'pc0']));
      expect(doc.topology.links.length, 2);
      expect(doc.topology.notes.single.text, 'v1.0.0-beta Topology');

      final r0 = doc.topology.devices['r0']!;
      expect(r0.displayName, 'CoreRouter');
      expect(r0.x, 220.0);
      expect(r0.y, 140.0);
      expect(r0.config.hostname, 'R0');
      expect(r0.config.enableSecret, 'cisco');
      expect(r0.config.bannerMotd, 'Authorized Personnel Only');
      expect(r0.config.domainLookup, isFalse);
      expect(r0.config.passwordEncryption, isTrue);
      expect(r0.config.interfaces['GigabitEthernet0/0']!.ip.toString(), '192.168.10.1');
      expect(r0.config.interfaces['Serial0/0/0']!.clockRate, 64000);
      expect(r0.config.staticRoutes.single.nextHop.toString(), '10.0.12.2');
      expect(r0.config.dhcpExcluded.single.$1.toString(), '192.168.10.1');
      expect(r0.config.dhcpPools.single.name, 'LAN10');
      expect(r0.startupConfig?.hostname, 'R0');
      // Loop 3 defaults on router
      expect(r0.config.accessLists, isEmpty);
      expect(r0.config.staticNatRules, isEmpty);
      expect(r0.config.patRules, isEmpty);
      expect(r0.config.ipHosts, isEmpty);
      expect(r0.config.domainName, isNull);
      expect(r0.config.localUsers, isEmpty);
      expect(r0.config.rsaKeyBits, 0);
      expect(r0.config.sshVersion, 2);
      expect(r0.config.vtyTransportInput, 'telnet');
      expect(r0.config.vtyLoginLocal, isFalse);
      expect(r0.config.interfaces['GigabitEthernet0/0']!.natRole, NatRole.none);
      expect(r0.config.interfaces['GigabitEthernet0/0']!.aclIn, isNull);
      expect(r0.config.interfaces['GigabitEthernet0/0']!.aclOut, isNull);
      expect(r0.config.interfaces['GigabitEthernet0/0']!.ospfCost, isNull);
      expect(r0.config.interfaces['GigabitEthernet0/0']!.ospfPriority, isNull);

      final sw0 = doc.topology.devices['sw0']!;
      expect(sw0.config.stpPriority, 24576);
      expect(sw0.config.vlans, {1: 'default', 10: 'USERS', 99: 'NATIVE'});
      expect(sw0.config.interfaces['FastEthernet0/1']!.accessVlan, 10);
      expect(sw0.config.interfaces['FastEthernet0/1']!.portFast, isTrue);
      expect(sw0.config.interfaces['FastEthernet0/1']!.portSecurity, isNull);
      expect(sw0.config.interfaces['GigabitEthernet0/1']!.trunkAllowed, {1, 10, 99});

      final pc0 = doc.topology.devices['pc0']!;
      expect(pc0.config.host?.gateway.toString(), '192.168.10.1');
      expect(pc0.config.host?.dns.toString(), '192.168.10.5');
      expect(pc0.config.interfaces['FastEthernet0']!.ip.toString(), '192.168.10.20');
    });

    test('Complex PDU scenario fields round-trip while legacy scenarios default optional fields to null', () {
      final docMap = baseValidDocMap();
      docMap['scenarios'] = <Object?>[
        <String, Object?>{
          'name': 'Mixed',
          'pdus': <Object?>[
            <String, Object?>{
              'srcId': 'pc0',
              'dstId': 'r0',
              'type': 'icmp',
              'colorHex': '#4CAF50',
            },
            <String, Object?>{
              'srcId': 'pc0',
              'dstId': '192.168.99.99',
              'type': 'http',
              'colorHex': '#2196F3',
              'destIp': '192.168.99.99',
              'srcPort': 50200,
              'dstPort': 80,
              'periodicIntervalMs': 2000,
              'customLabel': '/about.html',
              'status': 'successful',
            },
          ],
        },
      ];

      final decoded = AptJsonSerializer.decode(
        jsonEncode(docMap),
        deviceFactory: strictDeviceFactory,
      );
      final pdus = decoded.scenarios.single.pdus;
      expect(pdus.length, 2);

      // Legacy entry defaults all optional fields to null.
      expect(pdus[0].destIp, isNull);
      expect(pdus[0].srcPort, isNull);
      expect(pdus[0].dstPort, isNull);
      expect(pdus[0].periodicIntervalMs, isNull);
      expect(pdus[0].customLabel, isNull);
      expect(pdus[0].status, isNull);

      // Complex entry preserves every optional field across re-encode.
      final reEncoded = AptJsonSerializer.encode(decoded);
      final roundTripped = AptJsonSerializer.decode(
        reEncoded,
        deviceFactory: strictDeviceFactory,
      );
      final complex = roundTripped.scenarios.single.pdus[1];
      expect(complex.destIp, '192.168.99.99');
      expect(complex.srcPort, 50200);
      expect(complex.dstPort, 80);
      expect(complex.periodicIntervalMs, 2000);
      expect(complex.customLabel, '/about.html');
      expect(complex.status, 'successful');
    });
  });
}
