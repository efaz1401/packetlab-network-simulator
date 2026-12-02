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

/// Result returned by an HTTP GET request in the simulator.
final class HttpResponseResult {
  const HttpResponseResult({
    required this.statusCode,
    required this.body,
    this.error,
  });

  final int statusCode;
  final String body;
  final String? error;
}

/// Async virtual-time HTTP GET job (optional DNS + TCP 3-way handshake + GET).
final class HttpGetJob implements SimJob {
  HttpGetJob({required this.url});

  final String url;
  HttpResponseResult? response;
  bool _done = false;
  final StreamController<String> _lines =
      StreamController<String>.broadcast(sync: true);

  @override
  bool get isDone => _done;

  @override
  Stream<String> get lineStream => _lines.stream;

  void finish(HttpResponseResult res) {
    if (_done) return;
    response = res;
    _done = true;
    if (!_lines.isClosed) _lines.add('HTTP ${res.statusCode}');
    _lines.close();
  }

  @override
  void cancel() => finish(
    const HttpResponseResult(statusCode: 0, body: '', error: 'Cancelled'),
  );
}

/// Async virtual-time TCP/23 reachability probe for simulated `telnet <ip>`.
final class TelnetConnectJob implements SimJob {
  TelnetConnectJob({required this.targetIp});

  final Ipv4Address targetIp;
  bool connected = false;
  String? targetDeviceId;
  String? error;
  bool _done = false;
  final StreamController<String> _lines =
      StreamController<String>.broadcast(sync: true);

  @override
  bool get isDone => _done;

  @override
  Stream<String> get lineStream => _lines.stream;

  void finish({required bool ok, String? deviceId, String? err}) {
    if (_done) return;
    connected = ok;
    targetDeviceId = deviceId;
    error = err;
    _done = true;
    _lines.close();
  }

  @override
  void cancel() => finish(ok: false, err: 'Cancelled');
}

/// Wrapper job combining optional DNS resolution followed by [PingJob].
final class HostPingJob implements SimJob {
  HostPingJob({
    required this.engine,
    required this.sourceDeviceId,
    required this.targetHost,
    required this.count,
    this.iosStyle,
  }) {
    final direct = Ipv4Address.tryParse(targetHost.trim());
    if (direct != null) {
      _startPing(direct);
    } else {
      final dns = engine.startDnsLookup(sourceDeviceId, targetHost);
      dns.lineStream.listen(
        (_) {},
        onDone: () {
          if (_done) return;
          if (dns.resolvedIp == null) {
            _done = true;
            _error = 'Could not resolve host "$targetHost".';
            if (!_lines.isClosed) {
              _lines.add(_error!);
              _lines.close();
            }
          } else {
            _startPing(dns.resolvedIp!);
          }
        },
      );
    }
  }

  final SimulationEngine engine;
  final String sourceDeviceId;
  final String targetHost;
  final int count;
  final bool? iosStyle;

  PingJob? _inner;
  Ipv4Address? _resolvedIp;
  String? _error;
  bool _done = false;
  final StreamController<String> _lines =
      StreamController<String>.broadcast(sync: true);

  @override
  bool get isDone => _done;

  Ipv4Address? get resolvedIp => _resolvedIp;
  String? get error => _error;

  PingResult get result =>
      _inner?.result ??
      PingResult(
        resolvedIp: _resolvedIp,
        sent: 0,
        received: 0,
        lost: 0,
        ttlExceededCount: 0,
        unreachableCount: 0,
        rttsMs: const [],
        pattern: '',
      );

  @override
  Stream<String> get lineStream => _lines.stream;

  void _startPing(Ipv4Address ip) {
    if (!engine.topology.devices.containsKey(sourceDeviceId)) {
      cancel();
      return;
    }
    _resolvedIp = ip;
    final ping = engine.startPing(
      sourceDeviceId,
      ip,
      count: count,
      iosStyle: iosStyle,
    );
    _inner = ping;
    ping.lineStream.listen(
      (line) {
        if (!_lines.isClosed) _lines.add(line);
      },
      onDone: () {
        _done = true;
        if (!_lines.isClosed) _lines.close();
      },
    );
  }

  @override
  void cancel() {
    _done = true;
    _inner?.cancel();
    if (!_lines.isClosed) _lines.close();
  }
}

final class _PendingHttpClient {
  _PendingHttpClient({
    required this.job,
    required this.dstIp,
    required this.hostHeader,
    required this.path,
  });

  final HttpGetJob job;
  final Ipv4Address dstIp;
  final String hostHeader;
  final String path;
  bool handshakeDone = false;
}

/// Simplified Layer 4 TCP & Layer 7 HTTP / Telnet module (ports 80 & 23).
final class TcpHttpModule implements ProtocolModule {
  final Map<int, _PendingHttpClient> _httpClients = <int, _PendingHttpClient>{};
  final Map<int, TelnetConnectJob> _telnetClients = <int, TelnetConnectJob>{};
  int _nextEphemeral = 50000;

  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    for (final c in _httpClients.values.toList()) {
      c.job.cancel();
    }
    for (final t in _telnetClients.values.toList()) {
      t.cancel();
    }
    _httpClients.clear();
    _telnetClients.clear();
  }

  int _allocPort() {
    final p = _nextEphemeral++;
    if (_nextEphemeral > 65000) _nextEphemeral = 50000;
    return p;
  }

  HttpGetJob startHttpGet(
    DeviceNode dev,
    String rawUrl,
    SimulationEngine engine,
  ) {
    final job = HttpGetJob(url: rawUrl);
    final normalized = rawUrl.trim().startsWith('http://') ||
            rawUrl.trim().startsWith('https://')
        ? rawUrl.trim()
        : 'http://${rawUrl.trim()}';
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      job.finish(
        const HttpResponseResult(statusCode: 0, body: '', error: 'Invalid URL'),
      );
      return job;
    }
    final path = uri.path.isEmpty || uri.path == '/' ? '/index.html' : uri.path;

    void beginTcp(Ipv4Address targetIp) {
      if (job.isDone) return;
      final srcPort = _allocPort();
      final client = _PendingHttpClient(
        job: job,
        dstIp: targetIp,
        hostHeader: uri.host,
        path: path,
      );
      _httpClients[srcPort] = client;

      void sendSyn() {
        if (job.isDone || client.handshakeDone) return;
        _sendTcp(
          dev,
          dstIp: targetIp,
          srcPort: srcPort,
          dstPort: 80,
          syn: true,
          seq: 100,
          engine: engine,
        );
      }

      for (final delayMs in const [0, 500, 1200, 2100]) {
        engine.schedule(delayMs, sendSyn);
      }
      engine.schedule(5000, () {
        if (!job.isDone) {
          _httpClients.remove(srcPort);
          job.finish(
            const HttpResponseResult(
              statusCode: 0,
              body: '',
              error: 'Request timed out.',
            ),
          );
        }
      });
    }

    final directIp = Ipv4Address.tryParse(uri.host);
    if (directIp != null) {
      beginTcp(directIp);
    } else {
      final dns = engine.startDnsLookup(dev.id, uri.host);
      dns.lineStream.listen(
        (_) {},
        onDone: () {
          if (job.isDone) return;
          if (dns.resolvedIp == null) {
            job.finish(
              HttpResponseResult(
                statusCode: 0,
                body: '',
                error: 'Host Name Unresolved: ${uri.host}',
              ),
            );
          } else {
            beginTcp(dns.resolvedIp!);
          }
        },
      );
    }
    return job;
  }

  TelnetConnectJob startTelnetProbe(
    DeviceNode dev,
    Ipv4Address targetIp,
    SimulationEngine engine,
  ) {
    final job = TelnetConnectJob(targetIp: targetIp);
    final srcPort = _allocPort();
    _telnetClients[srcPort] = job;

    void sendSyn() {
      if (job.isDone) return;
      _sendTcp(
        dev,
        dstIp: targetIp,
        srcPort: srcPort,
        dstPort: 23,
        syn: true,
        seq: 1,
        engine: engine,
      );
    }

    for (final delayMs in const [0, 500, 1200, 2100]) {
      engine.schedule(delayMs, sendSyn);
    }
    engine.schedule(4500, () {
      if (!job.isDone) {
        _telnetClients.remove(srcPort);
        job.finish(ok: false, err: '% Connection timed out; remote host not responding');
      }
    });
    return job;
  }

  void _sendTcp(
    DeviceNode dev, {
    required Ipv4Address dstIp,
    required int srcPort,
    required int dstPort,
    bool syn = false,
    bool ack = false,
    bool fin = false,
    bool rst = false,
    int seq = 1,
    int ackNum = 0,
    PduPayload? payload,
    required SimulationEngine engine,
    List<OsiLayerStep>? upperOutLayers,
  }) {
    final seg = TcpSegment(
      srcPort: srcPort,
      dstPort: dstPort,
      syn: syn,
      ack: ack,
      fin: fin,
      rst: rst,
      seq: seq,
      ackNum: ackNum,
      payload: payload,
    );
    final outLayers = <OsiLayerStep>[
      ...?upperOutLayers,
      OsiLayerStep(
        layerNumber: 4,
        summary: 'TCP $srcPort -> $dstPort [${seg.flagsText}]',
        details: ['Encapsulating ${seg.shortSummary} into TCP segment.'],
        action: OsiAction.encapsulate,
      ),
    ];
    engine.stackFor(dev.id).ipv4!.sendPacket(
      dev,
      dstIp: dstIp,
      protocol: 6,
      payload: seg,
      upperOutLayers: outLayers,
      engine: engine,
    );
  }

  void handleIngress(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    Ipv4Packet ipv4,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (ipv4.payload is! TcpSegment) return;
    final seg = ipv4.payload as TcpSegment;
    final physPort =
        dev.config.interfaces[ingressIface]?.parentInterfaceName ?? ingressIface;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    inLayers.add(
      OsiLayerStep(
        layerNumber: 4,
        summary: 'TCP ${seg.srcPort} -> ${seg.dstPort} [${seg.flagsText}]',
        details: ['Received ${seg.shortSummary} from ${ipv4.srcIp}.'],
        action: OsiAction.accept,
      ),
    );
    engine.recordFrameEvent(
      protocol: seg.protocolType,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: physPort,
      inboundFrame: frame,
      inLayers: inLayers,
    );

    // 1. HTTP Server on port 80
    if (seg.dstPort == 80) {
      final services = dev.config.services;
      final httpEnabled =
          dev.role == DeviceRole.server && (services?.httpEnabled ?? false);
      if (!httpEnabled) {
        if (seg.syn) {
          _sendTcp(
            dev,
            dstIp: ipv4.srcIp,
            srcPort: 80,
            dstPort: seg.srcPort,
            rst: true,
            ack: true,
            ackNum: seg.seq + 1,
            engine: engine,
          );
        }
        return;
      }
      if (seg.syn && !seg.ack) {
        _sendTcp(
          dev,
          dstIp: ipv4.srcIp,
          srcPort: 80,
          dstPort: seg.srcPort,
          syn: true,
          ack: true,
          seq: 200,
          ackNum: seg.seq + 1,
          engine: engine,
        );
        return;
      }
      if (seg.payload is HttpPacket && !(seg.payload! as HttpPacket).isResponse) {
        final req = seg.payload! as HttpPacket;
        final page = services!.httpPages[req.path] ??
            (req.path == '/' ? services.httpPages['/index.html'] : null);
        final resp = page != null
            ? HttpPacket(isResponse: true, statusCode: 200, body: page)
            : const HttpPacket(
                isResponse: true,
                statusCode: 404,
                body: '<h1>404 Not Found</h1>',
              );
        _sendTcp(
          dev,
          dstIp: ipv4.srcIp,
          srcPort: 80,
          dstPort: seg.srcPort,
          ack: true,
          fin: true,
          seq: 201,
          ackNum: seg.seq + 1,
          payload: resp,
          upperOutLayers: [
            OsiLayerStep(
              layerNumber: 7,
              summary: 'HTTP/1.1 ${resp.statusCode}',
              details: ['Serving ${req.path} (${resp.statusCode}).'],
              action: OsiAction.encapsulate,
            ),
          ],
          engine: engine,
        );
      }
      return;
    }

    // 2. Telnet Server on port 23 (Cisco Routers & Switches)
    if (seg.dstPort == 23) {
      final supportsVty = dev.role == DeviceRole.router ||
          dev.role == DeviceRole.l2Switch ||
          dev.role == DeviceRole.l3Switch;
      if (seg.syn && !seg.ack) {
        if (supportsVty) {
          _sendTcp(
            dev,
            dstIp: ipv4.srcIp,
            srcPort: 23,
            dstPort: seg.srcPort,
            syn: true,
            ack: true,
            seq: 10,
            ackNum: seg.seq + 1,
            payload: TelnetPacket(text: dev.id),
            engine: engine,
          );
        } else {
          _sendTcp(
            dev,
            dstIp: ipv4.srcIp,
            srcPort: 23,
            dstPort: seg.srcPort,
            rst: true,
            ack: true,
            ackNum: seg.seq + 1,
            engine: engine,
          );
        }
      }
      return;
    }

    // 3. HTTP Client receiving SYN-ACK / RST / HTTP Response
    final httpClient = _httpClients[seg.dstPort];
    if (httpClient != null) {
      if (seg.rst) {
        _httpClients.remove(seg.dstPort);
        httpClient.job.finish(
          const HttpResponseResult(
            statusCode: 0,
            body: '',
            error: 'Connection refused (HTTP service disabled).',
          ),
        );
        return;
      }
      if (seg.syn && seg.ack && !httpClient.handshakeDone) {
        httpClient.handshakeDone = true;
        final getReq = HttpPacket(
          isResponse: false,
          method: 'GET',
          path: httpClient.path,
          host: httpClient.hostHeader,
        );
        _sendTcp(
          dev,
          dstIp: httpClient.dstIp,
          srcPort: seg.dstPort,
          dstPort: 80,
          ack: true,
          seq: seg.ackNum,
          ackNum: seg.seq + 1,
          payload: getReq,
          upperOutLayers: [
            OsiLayerStep(
              layerNumber: 7,
              summary: 'HTTP GET ${httpClient.path}',
              details: ['TCP established. Sending HTTP GET ${httpClient.path}.'],
              action: OsiAction.encapsulate,
            ),
          ],
          engine: engine,
        );
        return;
      }
      if (seg.payload is HttpPacket && (seg.payload! as HttpPacket).isResponse) {
        final resp = seg.payload! as HttpPacket;
        _httpClients.remove(seg.dstPort);
        httpClient.job.finish(
          HttpResponseResult(statusCode: resp.statusCode, body: resp.body),
        );
      }
      return;
    }

    // 4. Telnet Client receiving SYN-ACK / RST
    final telnetJob = _telnetClients[seg.dstPort];
    if (telnetJob != null) {
      _telnetClients.remove(seg.dstPort);
      if (seg.rst) {
        telnetJob.finish(
          ok: false,
          err: '% Connection refused by remote host',
        );
      } else if (seg.syn && seg.ack) {
        final targetId = seg.payload is TelnetPacket
            ? (seg.payload! as TelnetPacket).text
            : null;
        telnetJob.finish(ok: true, deviceId: targetId);
      }
    }
  }
}
