import 'dart:async';

import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../jobs/ping_traceroute_jobs.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/l4_l7_packets.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// Async virtual-time DNS resolution job (UDP/53, 4.5s timeout).
final class DnsLookupJob implements SimJob {
  DnsLookupJob({
    required this.queryId,
    required this.queryName,
    required this.dnsServerIp,
  });

  final int queryId;
  final String queryName;
  final Ipv4Address? dnsServerIp;

  Ipv4Address? resolvedIp;
  String? canonicalName;
  bool nxDomain = false;
  bool timedOut = false;
  bool _done = false;
  final StreamController<String> _lines =
      StreamController<String>.broadcast(sync: true);

  @override
  bool get isDone => _done;

  @override
  Stream<String> get lineStream => _lines.stream;

  void complete({
    Ipv4Address? ip,
    String? cname,
    bool notFound = false,
    bool timedOut = false,
    String? message,
  }) {
    if (_done) return;
    resolvedIp = ip;
    canonicalName = cname;
    nxDomain = notFound;
    this.timedOut = timedOut;
    _done = true;
    if (message != null && !_lines.isClosed) _lines.add(message);
    _lines.close();
  }

  @override
  void cancel() => complete(notFound: true, timedOut: true);
}

/// DNS Client & Server module (UDP port 53) supporting A and CNAME records
/// with a strict max recursion depth of 5 and cycle protection.
final class DnsModule implements ProtocolModule {
  static const int maxCnameDepth = 5;

  final Map<int, DnsLookupJob> _pending = <int, DnsLookupJob>{};
  int _nextQueryId = 1;
  int _nextEphemeralPort = 49152;

  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    for (final job in _pending.values.toList()) {
      job.cancel();
    }
    _pending.clear();
  }

  DnsLookupJob startLookup(
    DeviceNode dev,
    String hostname,
    SimulationEngine engine, {
    Ipv4Address? serverIpOverride,
    int? srcPortOverride,
    String? pduTagId,
  }) {
    final directIp = serverIpOverride == null
        ? Ipv4Address.tryParse(hostname.trim())
        : null;
    if (directIp != null) {
      final job = DnsLookupJob(
        queryId: _nextQueryId++,
        queryName: hostname,
        dnsServerIp: null,
      );
      job.complete(ip: directIp);
      return job;
    }

    final dnsServer = serverIpOverride ?? dev.config.host?.dns;
    final qid = _nextQueryId++;
    final job = DnsLookupJob(
      queryId: qid,
      queryName: hostname.trim(),
      dnsServerIp: dnsServer,
    );
    if (dnsServer == null) {
      job.complete(
        notFound: true,
        timedOut: true,
        message: 'No DNS server configured.',
      );
      return job;
    }

    _pending[qid] = job;
    final srcPort = (srcPortOverride != null && srcPortOverride >= 1024)
        ? srcPortOverride
        : _nextEphemeralPort++;
    if (_nextEphemeralPort > 65000) _nextEphemeralPort = 49152;

    void sendQuery() {
      if (job.isDone) return;
      final pkt = DnsPacket(
        queryId: qid,
        isResponse: false,
        queryName: job.queryName,
      );
      engine.stackFor(dev.id).udp!.sendDatagram(
        dev,
        dstIp: dnsServer,
        srcPort: srcPort,
        dstPort: 53,
        payload: pkt,
        pduTagId: pduTagId,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: 'DNS Query A ${job.queryName}',
            details: ['Sending DNS query for ${job.queryName} to $dnsServer.'],
            action: OsiAction.encapsulate,
          ),
        ],
        engine: engine,
      );
    }

    for (final delayMs in const [0, 500, 1200, 2100]) {
      engine.schedule(delayMs, sendQuery);
    }
    engine.schedule(4500, () {
      if (!job.isDone) {
        _pending.remove(qid);
        job.complete(
          notFound: true,
          timedOut: true,
          message: 'DNS request timed out.',
        );
      }
    });
    return job;
  }

  void handleIngress(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    Ipv4Packet ipv4,
    UdpDatagram udp,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (udp.payload is! DnsPacket) return;
    final dns = udp.payload as DnsPacket;
    final physPort =
        dev.config.interfaces[ingressIface]?.parentInterfaceName ?? ingressIface;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    inLayers.add(
      OsiLayerStep(
        layerNumber: 7,
        summary: dns.shortSummary,
        details: ['Received ${dns.shortSummary} on $ingressIface.'],
        action: OsiAction.accept,
      ),
    );
    engine.recordFrameEvent(
      protocol: ProtocolType.dns,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: physPort,
      inboundFrame: frame,
      inLayers: inLayers,
    );

    if (!dns.isResponse) {
      // Server-PT DNS lookup
      final services = dev.config.services;
      if (dev.role != DeviceRole.server ||
          services == null ||
          !services.dnsEnabled) {
        return;
      }
      final resolved = _resolveRecords(services.dnsRecords, dns.queryName);
      final resp = DnsPacket(
        queryId: dns.queryId,
        isResponse: true,
        queryName: dns.queryName,
        answerIp: resolved.ip,
        canonicalName: resolved.cname,
        nxDomain: resolved.ip == null,
      );
      engine.stackFor(dev.id).udp!.sendDatagram(
        dev,
        dstIp: ipv4.srcIp,
        srcPort: 53,
        dstPort: udp.srcPort,
        payload: resp,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: resp.shortSummary,
            details: ['Replying to DNS query for ${dns.queryName}.'],
            action: OsiAction.encapsulate,
          ),
        ],
        engine: engine,
      );
      return;
    }

    // Client receiving DNS response
    final job = _pending.remove(dns.queryId);
    if (job == null || job.isDone) return;
    job.complete(
      ip: dns.answerIp,
      cname: dns.canonicalName,
      notFound: dns.nxDomain || dns.answerIp == null,
    );
  }

  static ({Ipv4Address? ip, String? cname}) _resolveRecords(
    List<DnsRecord> records,
    String queryName,
  ) {
    var current = queryName.trim().toLowerCase();
    final visited = <String>{};
    String? canonical;

    for (var depth = 0; depth <= maxCnameDepth; depth++) {
      if (!visited.add(current)) {
        // CNAME cycle detected -> NXDOMAIN.
        return (ip: null, cname: null);
      }
      // Prefer direct A record first
      for (final r in records) {
        if (r.type == DnsRecordType.a && r.name.trim().toLowerCase() == current) {
          final parsed = Ipv4Address.tryParse(r.value);
          if (parsed != null) return (ip: parsed, cname: canonical);
        }
      }
      // Follow CNAME if present
      DnsRecord? cnameRec;
      for (final r in records) {
        if (r.type == DnsRecordType.cname &&
            r.name.trim().toLowerCase() == current) {
          cnameRec = r;
          break;
        }
      }
      if (cnameRec == null) return (ip: null, cname: null);
      canonical = cnameRec.value.trim();
      current = canonical.toLowerCase();
    }
    return (ip: null, cname: null);
  }
}
