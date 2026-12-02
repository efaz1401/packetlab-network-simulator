import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/cisco_lab.dart';

void main() {
  test('ssh_setup_blocks_telnet_and_authenticates_ssh_v2_on_tcp_22', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r1')
      ..add('cisco_1941', 'r2')
      ..add('generic_pc', 'pc0')
      ..add('cisco_2960', 'sw0')
      ..link('r1:GigabitEthernet0/0', 'sw0:FastEthernet0/1')
      ..link('r2:GigabitEthernet0/0', 'sw0:FastEthernet0/2')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/3');

    lab.setHostIp('pc0', '10.10.0.10/24', gateway: '10.10.0.1');
    lab.cli('r1').run([
      'en',
      'conf t',
      'hostname R1',
      'int g0/0',
      'ip add 10.10.0.1 255.255.255.0',
      'no shut',
      'end',
    ]);

    // Configure R2 with SSHv2 only (transport input ssh + login local).
    final sshOut = lab.cli('r2').run([
      'en',
      'conf t',
      'hostname R2',
      'int g0/0',
      'ip add 10.10.0.2 255.255.255.0',
      'no shut',
      'exit',
      'ip domain-name lab.local',
      'username admin secret cisco123',
      'crypto key generate rsa',
      'ip ssh version 2',
      'line vty 0 4',
      'transport input ssh',
      'login local',
      'end',
    ]);
    expect(
      sshOut.join('\n'),
      contains('% The name for the keys will be: R2.lab.local'),
    );
    expect(sshOut.join('\n'), contains('Key generation complete (1024 bits)'));

    final showSsh = lab.cli('r2').run(['show ip ssh']).single;
    expect(showSsh, contains('SSH Enabled - version 2'));

    final runCfg = lab.cli('r2').run(['show running-config']).single;
    expect(runCfg, contains('ip domain-name lab.local'));
    expect(runCfg, contains('username admin'));
    expect(runCfg, contains('ip ssh version 2'));
    expect(runCfg, contains('transport input ssh'));
    expect(runCfg, contains('login local'));

    // Backward-compatible DeviceConfig JSON round-trip.
    final decodedCfg = DeviceConfig.fromJson(lab.dev('r2').config.toJson());
    expect(decodedCfg.domainName, 'lab.local');
    expect(decodedCfg.rsaKeyBits, 1024);
    expect(decodedCfg.sshVersion, 2);
    expect(decodedCfg.localUsers['admin'], 'cisco123');
    expect(decodedCfg.vtyTransportInput, 'ssh');
    expect(decodedCfg.vtyLoginLocal, isTrue);

    final legacyCfg = DeviceConfig.fromJson({'hostname': 'LEGACY'});
    expect(legacyCfg.domainName, isNull);
    expect(legacyCfg.rsaKeyBits, 0);
    expect(legacyCfg.sshVersion, 2);
    expect(legacyCfg.localUsers, isEmpty);
    expect(legacyCfg.vtyTransportInput, 'telnet');
    expect(legacyCfg.vtyLoginLocal, isFalse);

    lab.engine.fastForward(35000);

    // 1. Telnet TCP:23 MUST be refused (RST) because transport input ssh.
    final telnetFail = lab.cli('r1').runJob('telnet 10.10.0.2');
    expect(
      telnetFail.join('\n'),
      contains('% Connection refused by remote host'),
    );
    expect(lab.cli('r1').prompt, 'R1#');

    // 2. SSH with wrong password fails and closes connection after 3 attempts.
    final sshConnectWrong = lab.cli('r1').runJob('ssh -l admin 10.10.0.2');
    expect(sshConnectWrong.join('\n'), contains('Open'));
    expect(lab.cli('r1').prompt, 'Password: ');

    final badOut = lab.cli('r1').run(['wrong1', 'wrong2', 'wrong3']);
    expect(badOut.join('\n'), contains('Connection closed'));
    expect(lab.cli('r1').prompt, 'R1#');

    // 3. SSH from R1 IOS CLI succeeds on TCP:22 with valid credentials.
    final sshConnectOk = lab.cli('r1').runJob('ssh -l admin 10.10.0.2');
    expect(sshConnectOk.join('\n'), contains('Open'));
    expect(lab.cli('r1').prompt, 'Password: ');

    lab.cli('r1').run(['cisco123']);
    expect(lab.cli('r1').prompt, 'R2>');
    expect(lab.cli('r1').run(['show version']).single, contains('Hostname: R2'));
    lab.cli('r1').run(['exit']);
    expect(lab.cli('r1').prompt, 'R1#');

    // 4. SSH from PC0 Host Command Prompt also works on TCP:22.
    final hostSshOut = lab.host('pc0').runJob('ssh -l admin 10.10.0.2');
    expect(hostSshOut.join('\n'), contains('Open'));
    expect(lab.host('pc0').prompt, 'Password: ');
    lab.host('pc0').run(['cisco123']);
    expect(lab.host('pc0').prompt, 'R2>');
    lab.host('pc0').run(['exit']);
    expect(lab.host('pc0').prompt, r'C:\>');

    // 5. transport input all allows both Telnet (with Username: prompt) and SSH.
    lab.cli('r2').run([
      'conf t',
      'line vty 0 4',
      'transport input all',
      'end',
    ]);
    final telnetAllOut = lab.cli('r1').runJob('telnet 10.10.0.2');
    expect(telnetAllOut.join('\n'), contains('Open'));
    expect(lab.cli('r1').prompt, 'Username: ');
    lab.cli('r1').run(['admin']);
    expect(lab.cli('r1').prompt, 'Password: ');
    lab.cli('r1').run(['cisco123']);
    expect(lab.cli('r1').prompt, 'R2>');
    lab.cli('r1').run(['exit']);
    expect(lab.cli('r1').prompt, 'R1#');

    // 6. crypto key generate rsa requires domain-name and supports zeroize / no username.
    lab.cli('r1').run(['conf t']);
    expect(
      lab.cli('r1').run(['crypto key generate rsa']).single,
      contains('Please define a domain-name first'),
    );
    lab.cli('r1').run([
      'ip domain-name test.local',
      'crypto key generate rsa general-keys modulus 2048',
      'end',
    ]);
    expect(lab.dev('r1').config.rsaKeyBits, 2048);

    lab.cli('r2').run([
      'conf t',
      'no crypto key zeroize rsa',
      'no username admin',
      'no ip domain-name',
      'end',
    ]);
    expect(lab.dev('r2').config.rsaKeyBits, 0);
    expect(lab.dev('r2').config.localUsers, isEmpty);
    expect(lab.dev('r2').config.domainName, isNull);
    final sshDisabledOut = lab.cli('r1').runJob('ssh -l admin 10.10.0.2');
    expect(sshDisabledOut.join('\n'), contains('% Connection refused by remote host'));
  });

  test('complex_pdu_dispatches_tcp_and_udp_packets_and_tracks_scenario', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc0')
      ..add('cisco_2960', 'sw0')
      ..add('generic_server', 'srv0')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:FastEthernet0/2', 'srv0:FastEthernet0');

    lab.setHostIp('pc0', '192.168.5.10/24', dns: '192.168.5.5');
    lab.setHostIp('srv0', '192.168.5.5/24');
    lab.dev('srv0').config.services = ServerServicesConfig(
      dnsEnabled: true,
      httpEnabled: true,
      dnsRecords: [
        DnsRecord(
          name: 'web.lab.local',
          type: DnsRecordType.a,
          value: '192.168.5.5',
        ),
      ],
    );
    lab.engine.fastForward(35000);

    // Send TCP port 80 Complex PDU (SYN -> SYN-ACK on HTTP server).
    final tcpPdu = lab.engine.sendComplexPdu(
      srcId: 'pc0',
      dstId: 'srv0',
      protocol: ProtocolType.tcp,
      srcPort: 50100,
      dstPort: 80,
    );
    lab.engine.runUntil(
      () => tcpPdu.status != PduDeliveryStatus.inProgress,
      maxMs: 6000,
    );
    expect(tcpPdu.type, ProtocolType.tcp);
    expect(tcpPdu.status, PduDeliveryStatus.successful);

    // Send UDP port 5000 Complex PDU.
    final udpPdu = lab.engine.sendComplexPdu(
      srcId: 'pc0',
      dstId: 'srv0',
      protocol: ProtocolType.udp,
      srcPort: 50101,
      dstPort: 5000,
    );
    lab.engine.runUntil(
      () => udpPdu.status != PduDeliveryStatus.inProgress,
      maxMs: 6000,
    );
    expect(udpPdu.type, ProtocolType.udp);
    expect(udpPdu.status, PduDeliveryStatus.successful);

    // Send ICMP Complex PDU.
    final icmpPdu = lab.engine.sendComplexPdu(
      srcId: 'pc0',
      dstId: 'srv0',
      protocol: ProtocolType.icmp,
    );
    lab.engine.runUntil(
      () => icmpPdu.status != PduDeliveryStatus.inProgress,
      maxMs: 6000,
    );
    expect(icmpPdu.type, ProtocolType.icmp);
    expect(icmpPdu.status, PduDeliveryStatus.successful);

    // Send DNS & HTTP Complex PDUs.
    final dnsPdu = lab.engine.sendComplexPdu(
      srcId: 'pc0',
      dstId: 'srv0',
      protocol: ProtocolType.dns,
      queryName: 'web.lab.local',
    );
    lab.engine.runUntil(
      () => dnsPdu.status != PduDeliveryStatus.inProgress,
      maxMs: 6000,
    );
    expect(dnsPdu.type, ProtocolType.dns);
    expect(dnsPdu.status, PduDeliveryStatus.successful);

    final httpPdu = lab.engine.sendComplexPdu(
      srcId: 'pc0',
      dstId: 'srv0',
      protocol: ProtocolType.http,
      httpPath: '/index.html',
    );
    lab.engine.runUntil(
      () => httpPdu.status != PduDeliveryStatus.inProgress,
      maxMs: 6000,
    );
    expect(httpPdu.type, ProtocolType.http);
    expect(httpPdu.status, PduDeliveryStatus.successful);
    expect(lab.engine.simplePdus.length, 5);

    // Replay TCP PDU and verify status transitions back to inProgress then successful.
    lab.engine.replaySimplePdu(0);
    expect(lab.engine.simplePdus[0].status, PduDeliveryStatus.inProgress);
    lab.engine.runUntil(
      () => lab.engine.simplePdus[0].status != PduDeliveryStatus.inProgress,
      maxMs: 6000,
    );
    expect(lab.engine.simplePdus[0].status, PduDeliveryStatus.successful);

    // Periodic Complex PDU fires on schedule and stops firing once deleted.
    final periodicPdu = lab.engine.sendComplexPdu(
      srcId: 'pc0',
      dstId: 'srv0',
      protocol: ProtocolType.udp,
      dstPort: 6000,
      periodicIntervalMs: 1000,
    );
    lab.engine.fastForward(1500);
    expect(periodicPdu.status, PduDeliveryStatus.successful);
    final eventsBeforeDelete = lab.engine.historyLog.length;
    lab.engine.deleteSimplePdu(lab.engine.simplePdus.indexOf(periodicPdu));
    lab.engine.fastForward(2500);
    expect(
      lab.engine.historyLog.skip(eventsBeforeDelete).where((e) => e.pduTagId == periodicPdu.id),
      isEmpty,
    );

    // Delete middle PDU cleanly.
    final beforeDeleteLen = lab.engine.simplePdus.length;
    lab.engine.deleteSimplePdu(1);
    expect(lab.engine.simplePdus.length, beforeDeleteLen - 1);
  });
}
