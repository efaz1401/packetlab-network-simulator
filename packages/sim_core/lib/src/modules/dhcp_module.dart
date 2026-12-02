import 'dart:async';

import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../jobs/ping_traceroute_jobs.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/l4_l7_packets.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// Async virtual-time DHCP DORA renew job with retry + 5s APIPA fallback.
final class DhcpRenewJob implements SimJob {
  DhcpRenewJob({
    required this.engine,
    required this.device,
    required this.ifaceName,
    required this.xid,
  });

  final SimulationEngine engine;
  final DeviceNode device;
  final String ifaceName;
  final int xid;

  bool _done = false;
  bool succeeded = false;
  bool assignedApipa = false;
  final StreamController<String> _lines =
      StreamController<String>.broadcast(sync: true);

  @override
  bool get isDone => _done;

  @override
  Stream<String> get lineStream => _lines.stream;

  void emitLine(String line) {
    if (!_lines.isClosed) _lines.add(line);
  }

  void finish({required bool ok, bool apipa = false}) {
    if (_done) return;
    _done = true;
    succeeded = ok;
    assignedApipa = apipa;
    _lines.close();
  }

  @override
  void cancel() => finish(ok: false);
}

/// DHCP Server (Router & Server-PT pools), DHCP Relay (`ip helper-address`
/// using `giaddr`), and DHCP Client (DORA + APIPA `169.254.x.y/16` fallback).
final class DhcpModule implements ProtocolModule {
  DhcpRenewJob? _activeJob;
  int _nextXid = 0x1000;

  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    _activeJob?.cancel();
    _activeJob = null;
  }

  /// Starts a DHCP DORA lease acquisition on [ifaceName].
  DhcpRenewJob startRenew(
    DeviceNode dev,
    String ifaceName,
    SimulationEngine engine,
  ) {
    _activeJob?.cancel();
    final xid = _nextXid++;
    final job = DhcpRenewJob(
      engine: engine,
      device: dev,
      ifaceName: ifaceName,
      xid: xid,
    );
    _activeJob = job;

    final cfg = dev.config.interfaces[ifaceName];
    if (cfg != null) {
      cfg
        ..ip = null
        ..mask = null
        ..ipFromDhcp = true;
    }
    if (dev.config.host != null) {
      dev.config.host!
        ..dhcp = true
        ..gateway = null
        ..dns = null;
    }
    dev.runtime.hostLease = null;

    void sendDiscover() {
      if (job.isDone) return;
      final discover = DhcpPacket(
        messageType: DhcpMessageType.discover,
        xid: xid,
        clientMac: dev.macFor(ifaceName),
      );
      engine.stackFor(dev.id).udp!.sendDatagram(
        dev,
        dstIp: Ipv4Address.broadcast,
        srcIpOverride: Ipv4Address.zero,
        forceEgressInterface: ifaceName,
        srcPort: 68,
        dstPort: 67,
        payload: discover,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: 'DHCP Discover (xid=0x${xid.toRadixString(16)})',
            details: ['Broadcasting DHCP Discover on $ifaceName.'],
            action: OsiAction.encapsulate,
          ),
        ],
        engine: engine,
      );
    }

    // Initial Discover + retry at 1500ms (recovers cleanly from cold ARP on relay router).
    engine.schedule(0, sendDiscover);
    engine.schedule(1500, sendDiscover);

    // 5s DHCP timeout -> APIPA 169.254.x.y/16 fallback.
    engine.schedule(SimConstants.dhcpTimeoutMs, () {
      if (job.isDone) return;
      final mac = dev.macFor(ifaceName);
      final oct3 = (mac.bytes[4] == 0 ? 1 : mac.bytes[4]).clamp(1, 254);
      final oct4 = (mac.bytes[5] == 0 ? 1 : mac.bytes[5]).clamp(1, 254);
      final apipa = Ipv4Address.fromOctets(169, 254, oct3, oct4);
      final mask = SubnetMask.fromPrefixLength(16);
      final ifaceCfg = dev.config.interfaces[ifaceName];
      if (ifaceCfg != null) {
        ifaceCfg
          ..ip = apipa
          ..mask = mask;
      }
      engine.topology.recomputeLinkStates();
      job.emitLine('DHCP failed. APIPA is being used ($apipa/16).');
      job.finish(ok: false, apipa: true);
    });

    return job;
  }

  /// Releases the current DHCP lease on [ifaceName].
  void release(DeviceNode dev, String ifaceName) {
    final cfg = dev.config.interfaces[ifaceName];
    if (cfg != null) {
      cfg
        ..ip = null
        ..mask = null;
    }
    if (dev.config.host != null) {
      dev.config.host!
        ..gateway = null
        ..dns = null;
    }
    dev.runtime.hostLease = null;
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
    if (udp.payload is! DhcpPacket) return;
    final dhcp = udp.payload as DhcpPacket;
    final physPort =
        dev.config.interfaces[ingressIface]?.parentInterfaceName ?? ingressIface;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    inLayers.add(
      OsiLayerStep(
        layerNumber: 7,
        summary: dhcp.shortSummary,
        details: ['Received ${dhcp.shortSummary} on $ingressIface.'],
        action: OsiAction.accept,
      ),
    );
    engine.recordFrameEvent(
      protocol: ProtocolType.dhcp,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: physPort,
      inboundFrame: frame,
      inLayers: inLayers,
    );

    // 1. Router DHCP Relay Agent (incoming client broadcast or returning server unicast).
    if (dev.role == DeviceRole.router ||
        (dev.role == DeviceRole.l3Switch && dev.config.ipRouting)) {
      final ifaceCfg = dev.config.interfaces[ingressIface];
      if ((dhcp.messageType == DhcpMessageType.discover ||
              dhcp.messageType == DhcpMessageType.request) &&
          ifaceCfg?.helperAddress != null &&
          (dhcp.giaddr == null || dhcp.giaddr!.isZero) &&
          ifaceCfg?.ip != null) {
        final relayed = DhcpPacket(
          messageType: dhcp.messageType,
          xid: dhcp.xid,
          clientMac: dhcp.clientMac,
          offeredIp: dhcp.offeredIp,
          mask: dhcp.mask,
          routerIp: dhcp.routerIp,
          dnsIp: dhcp.dnsIp,
          serverIp: dhcp.serverIp,
          giaddr: ifaceCfg!.ip,
        );
        engine.stackFor(dev.id).udp!.sendDatagram(
          dev,
          dstIp: ifaceCfg.helperAddress!,
          srcIpOverride: ifaceCfg.ip,
          srcPort: 67,
          dstPort: 67,
          payload: relayed,
          upperOutLayers: [
            OsiLayerStep(
              layerNumber: 7,
              summary: 'DHCP Relay -> ${ifaceCfg.helperAddress}',
              details: [
                'Relaying ${dhcp.shortSummary} with giaddr=${ifaceCfg.ip} to helper ${ifaceCfg.helperAddress}.',
              ],
              action: OsiAction.transfer,
            ),
          ],
          engine: engine,
        );
        return;
      }

      if ((dhcp.messageType == DhcpMessageType.offer ||
              dhcp.messageType == DhcpMessageType.ack) &&
          dhcp.giaddr != null &&
          !dhcp.giaddr!.isZero) {
        final clientIface = _findInterfaceByIp(dev, dhcp.giaddr!);
        if (clientIface != null) {
          engine.stackFor(dev.id).udp!.sendDatagram(
            dev,
            dstIp: Ipv4Address.broadcast,
            srcIpOverride: dhcp.giaddr,
            forceEgressInterface: clientIface,
            srcPort: 67,
            dstPort: 68,
            payload: dhcp,
            upperOutLayers: [
              OsiLayerStep(
                layerNumber: 7,
                summary: 'DHCP Relay Reply -> $clientIface',
                details: ['Forwarding ${dhcp.shortSummary} back to client LAN $clientIface.'],
                action: OsiAction.transfer,
              ),
            ],
            engine: engine,
          );
          return;
        }
      }
    }

    // 2. DHCP Server (Router with pools or Server-PT with services.dhcpEnabled).
    final isServerEnabled =
        (dev.role == DeviceRole.server &&
            (dev.config.services?.dhcpEnabled ?? false)) ||
        ((dev.role == DeviceRole.router || dev.role == DeviceRole.l3Switch) &&
            dev.config.dhcpPools.isNotEmpty);

    if (isServerEnabled &&
        (dhcp.messageType == DhcpMessageType.discover ||
            dhcp.messageType == DhcpMessageType.request)) {
      _handleServerMessage(dev, ingressIface, dhcp, engine);
      return;
    }

    // 3. DHCP Client receiving Offer or Ack.
    final job = _activeJob;
    if (job == null ||
        job.isDone ||
        dhcp.xid != job.xid ||
        dhcp.clientMac != dev.macFor(job.ifaceName)) {
      return;
    }

    if (dhcp.messageType == DhcpMessageType.offer && dhcp.offeredIp != null) {
      final req = DhcpPacket(
        messageType: DhcpMessageType.request,
        xid: dhcp.xid,
        clientMac: dev.macFor(job.ifaceName),
        offeredIp: dhcp.offeredIp,
        serverIp: dhcp.serverIp,
      );
      engine.stackFor(dev.id).udp!.sendDatagram(
        dev,
        dstIp: Ipv4Address.broadcast,
        srcIpOverride: Ipv4Address.zero,
        forceEgressInterface: job.ifaceName,
        srcPort: 68,
        dstPort: 67,
        payload: req,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: 'DHCP Request (${dhcp.offeredIp})',
            details: ['Requesting offered IP ${dhcp.offeredIp} from ${dhcp.serverIp}.'],
            action: OsiAction.encapsulate,
          ),
        ],
        engine: engine,
      );
      return;
    }

    if (dhcp.messageType == DhcpMessageType.ack &&
        dhcp.offeredIp != null &&
        dhcp.mask != null) {
      final ifaceCfg = dev.config.interfaces[job.ifaceName];
      if (ifaceCfg != null) {
        ifaceCfg
          ..ip = dhcp.offeredIp
          ..mask = dhcp.mask
          ..ipFromDhcp = true;
      }
      if (dev.config.host != null) {
        dev.config.host!
          ..dhcp = true
          ..gateway = dhcp.routerIp
          ..dns = dhcp.dnsIp;
      }
      dev.runtime.hostLease = HostLease(
        ip: dhcp.offeredIp!,
        mask: dhcp.mask!,
        gateway: dhcp.routerIp,
        dns: dhcp.dnsIp,
        serverIp: dhcp.serverIp ?? ipv4.srcIp,
      );
      engine.topology.recomputeLinkStates();
      job.emitLine(
        'DHCP request successful: ${dhcp.offeredIp} / ${dhcp.mask}'
        '${dhcp.routerIp != null ? ' gw ${dhcp.routerIp}' : ''}',
      );
      job.finish(ok: true);
    }
  }

  void _handleServerMessage(
    DeviceNode server,
    String ingressIface,
    DhcpPacket req,
    SimulationEngine engine,
  ) {
    final serverIp = server.config.interfaces[ingressIface]?.ip;
    if (serverIp == null) return;
    final hasGiaddr = req.giaddr != null && !req.giaddr!.isZero;
    final lookupIp = hasGiaddr ? req.giaddr! : serverIp;
    final pool = _matchPool(server, lookupIp);
    if (pool == null || pool.network == null || pool.mask == null) return;

    final ip = _allocateIp(server, pool, req.clientMac, req.offeredIp);
    if (ip == null) return;

    final isAck = req.messageType == DhcpMessageType.request;
    if (isAck) {
      server.runtime.dhcpBindings[req.clientMac] = DhcpBinding(
        ip: ip,
        clientMac: req.clientMac,
        poolName: pool.name,
        leasedAtMs: engine.clockMs,
      );
    }

    final reply = DhcpPacket(
      messageType: isAck ? DhcpMessageType.ack : DhcpMessageType.offer,
      xid: req.xid,
      clientMac: req.clientMac,
      offeredIp: ip,
      mask: pool.mask,
      routerIp: pool.defaultRouter,
      dnsIp: pool.dnsServer,
      serverIp: serverIp,
      giaddr: req.giaddr,
    );

    if (hasGiaddr) {
      // Relayed client: send unicast back to relay agent GIADDR on UDP/67.
      engine.stackFor(server.id).udp!.sendDatagram(
        server,
        dstIp: req.giaddr!,
        srcIpOverride: serverIp,
        srcPort: 67,
        dstPort: 67,
        payload: reply,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: reply.shortSummary,
            details: ['Sending ${reply.shortSummary} to relay agent ${req.giaddr}.'],
            action: OsiAction.encapsulate,
          ),
        ],
        engine: engine,
      );
    } else {
      // Directly connected client: broadcast on ingress LAN on UDP/68.
      engine.stackFor(server.id).udp!.sendDatagram(
        server,
        dstIp: Ipv4Address.broadcast,
        srcIpOverride: serverIp,
        forceEgressInterface: ingressIface,
        srcPort: 67,
        dstPort: 68,
        payload: reply,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: reply.shortSummary,
            details: ['Broadcasting ${reply.shortSummary} on $ingressIface.'],
            action: OsiAction.encapsulate,
          ),
        ],
        engine: engine,
      );
    }
  }

  DhcpPoolConfig? _matchPool(DeviceNode server, Ipv4Address subnetIp) {
    for (final p in server.config.dhcpPools) {
      if (p.network == null || p.mask == null) continue;
      if (p.mask!.contains(p.network!, subnetIp)) return p;
    }
    return null;
  }

  Ipv4Address? _allocateIp(
    DeviceNode server,
    DhcpPoolConfig pool,
    MacAddress clientMac,
    Ipv4Address? preferred,
  ) {
    if (pool.maxUsers <= 0) return null;

    final existing = server.runtime.dhcpBindings[clientMac];
    if (existing != null &&
        pool.mask!.contains(pool.network!, existing.ip) &&
        !_isExcluded(server, existing.ip)) {
      return existing.ip;
    }

    final activeInPool = server.runtime.dhcpBindings.values
        .where(
          (b) =>
              b.clientMac != clientMac &&
              pool.mask!.contains(pool.network!, b.ip),
        )
        .length;
    if (activeInPool >= pool.maxUsers) return null;

    final netRaw = pool.mask!.networkOf(pool.network!).raw;
    final bcastRaw = pool.mask!.broadcastOf(pool.network!).raw;
    final startRaw = (pool.startIp != null &&
            pool.mask!.contains(pool.network!, pool.startIp!))
        ? pool.startIp!.raw
        : netRaw + 1;

    final usedByOthers = <Ipv4Address>{
      for (final b in server.runtime.dhcpBindings.values)
        if (b.clientMac != clientMac) b.ip,
      for (final iface in server.config.interfaces.values)
        if (iface.ip != null) iface.ip!,
    };

    if (preferred != null &&
        preferred.raw > netRaw &&
        preferred.raw < bcastRaw &&
        !_isExcluded(server, preferred) &&
        !usedByOthers.contains(preferred)) {
      return preferred;
    }

    for (var raw = startRaw; raw < bcastRaw; raw++) {
      final candidate = Ipv4Address(raw);
      if (_isExcluded(server, candidate)) continue;
      if (usedByOthers.contains(candidate)) continue;
      return candidate;
    }
    return null;
  }

  bool _isExcluded(DeviceNode server, Ipv4Address ip) {
    for (final range in server.config.dhcpExcluded) {
      if (ip.raw >= range.$1.raw && ip.raw <= range.$2.raw) return true;
    }
    return false;
  }

  String? _findInterfaceByIp(DeviceNode dev, Ipv4Address ip) {
    for (final entry in dev.config.interfaces.entries) {
      if (entry.value.ip == ip) return entry.key;
    }
    return null;
  }
}
