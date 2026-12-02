import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

void main() {
  test('ipv4 and subnet mask compute network, broadcast, containment, and overlap', () {
    final ip = Ipv4Address.parse('192.168.10.42');
    final mask = SubnetMask.parse('255.255.255.0');
    expect(mask.prefixLength, 24);
    expect(mask.wildcardMask.toString(), '0.0.0.255');
    expect(mask.networkOf(ip).toString(), '192.168.10.0');
    expect(mask.broadcastOf(ip).toString(), '192.168.10.255');
    expect(mask.contains(Ipv4Address.parse('192.168.10.0'), ip), isTrue);
    expect(mask.contains(Ipv4Address.parse('192.168.20.0'), ip), isFalse);
    expect(
      SubnetMask.overlaps(
        ip,
        mask,
        Ipv4Address.parse('192.168.10.99'),
        SubnetMask.fromPrefixLength(25),
      ),
      isTrue,
    );
    expect(
      SubnetMask.overlaps(
        ip,
        mask,
        Ipv4Address.parse('192.168.11.1'),
        mask,
      ),
      isFalse,
    );
    expect(Ipv4Address.parse('169.254.12.34').isApipa, isTrue);
    expect(Ipv4Address.parse('224.0.0.5').isMulticast, isTrue);
    expect(Ipv4Address.parse('127.0.0.1').isLoopback, isTrue);
    expect(() => SubnetMask.parse('255.0.255.0'), throwsFormatException);
    expect(() => Ipv4Address.parse('999.1.1.1'), throwsFormatException);
  });

  test('mac address formats Cisco dotted-hex and derives deterministically per port', () {
    final mac = MacAddress.parse('00:30:a3:7a:e3:53');
    expect(mac.toCiscoString(), '0030.A37A.E353');
    expect(MacAddress.parse('0030.a37a.e353'), mac);
    expect(
      MacAddress.forPort('r0', 'GigabitEthernet0/0'),
      MacAddress.forPort('r0', 'GigabitEthernet0/0'),
    );
    expect(
      MacAddress.forPort('r0', 'GigabitEthernet0/0'),
      isNot(MacAddress.forPort('r0', 'GigabitEthernet0/1')),
    );
    expect(MacAddress.forPort('r0', 'GigabitEthernet0/0').isMulticast, isFalse);
    expect(MacAddress.broadcast.isBroadcast, isTrue);
    expect(MacAddress.zero.toCiscoString(), '0000.0000.0000');
  });

  test('ipv4_parse_rejects_leading_zeros_and_signs', () {
    expect(Ipv4Address.tryParse('192.168.01.1'), isNull);
    expect(Ipv4Address.tryParse('00.0.0.1'), isNull);
    expect(Ipv4Address.tryParse('+1.2.3.4'), isNull);
    expect(Ipv4Address.tryParse('-1.2.3.4'), isNull);
    expect(Ipv4Address.tryParse('-0.1.2.3'), isNull);
    expect(Ipv4Address.tryParse('192.168. 1.1'), isNull);
    expect(Ipv4Address.tryParse('0.0.0.0')?.toString(), '0.0.0.0');
    expect(Ipv4Address.tryParse('10.0.0.1')?.toString(), '10.0.0.1');
  });
}
