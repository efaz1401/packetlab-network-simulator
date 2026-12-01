import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/link_frame.dart';
import 'arp_module.dart';
import 'cdp_module.dart';
import 'dhcp_module.dart';
import 'dns_module.dart';
import 'dtp_module.dart';
import 'hub_module.dart';
import 'icmp_module.dart';
import 'ipv4_module.dart';
import 'nic_module.dart';
import 'ospf_module.dart';
import 'rip_module.dart';
import 'stp_module.dart';
import 'switch_module.dart';
import 'tcp_http_module.dart';
import 'udp_module.dart';

/// Base contract for pluggable protocol modules on a [DeviceStack].
abstract interface class ProtocolModule {
  void start(DeviceNode device, SimulationEngine engine);
  void stop(DeviceNode device, SimulationEngine engine);
}

typedef FrameHandlerFn = void Function(
  DeviceNode device,
  String ingressPort,
  LinkFrame frame,
  SimulationEngine engine,
  List<OsiLayerStep> inLayers,
);

typedef Ipv4UpperHandlerFn = void Function(
  DeviceNode device,
  String ingressIface,
  LinkFrame frame,
  Ipv4Packet ipv4,
  SimulationEngine engine,
  List<OsiLayerStep> inLayers,
);

/// L2/L3/L4-7 protocol pipeline attached to a single [DeviceNode].
final class DeviceStack {
  final DeviceNode device;
  final HubModule? hub;
  final SwitchModule? switchMod;
  final NicModule? nic;
  final ArpModule? arp;
  final Ipv4Module? ipv4;
  final IcmpModule? icmp;
  final UdpModule? udp;
  final DhcpModule? dhcp;
  final DnsModule? dns;
  final TcpHttpModule? tcpHttp;
  FrameHandlerFn? onReceiveIpv4;
  FrameHandlerFn? onReceiveStp;
  FrameHandlerFn? onReceiveDtp;
  FrameHandlerFn? onReceiveCdp;
  Ipv4UpperHandlerFn? onReceiveUdp;
  Ipv4UpperHandlerFn? onReceiveTcp;
  Ipv4UpperHandlerFn? onReceiveOspf;
  final List<ProtocolModule> modules;

  DeviceStack({
    required this.device,
    this.hub,
    this.switchMod,
    this.nic,
    this.arp,
    this.ipv4,
    this.icmp,
    this.udp,
    this.dhcp,
    this.dns,
    this.tcpHttp,
    this.onReceiveIpv4,
    this.onReceiveStp,
    this.onReceiveDtp,
    this.onReceiveCdp,
    this.onReceiveUdp,
    this.onReceiveTcp,
    this.onReceiveOspf,
    List<ProtocolModule>? modules,
  }) : modules = modules ?? <ProtocolModule>[];

  void startAll(SimulationEngine engine) {
    for (final m in modules) {
      m.start(device, engine);
    }
  }

  void stopAll(SimulationEngine engine) {
    for (final m in modules) {
      m.stop(device, engine);
    }
  }

  void receive(String ingressPort, LinkFrame frame, SimulationEngine engine) {
    final inLayers = <OsiLayerStep>[
      OsiLayerStep(
        layerNumber: 1,
        summary: 'Port $ingressPort',
        details: ['$ingressPort receives the frame.'],
        action: OsiAction.deEncapsulate,
      ),
    ];
    if (hub != null) {
      hub!.handleIngress(device, ingressPort, frame, engine, inLayers);
      return;
    }
    if (switchMod != null) {
      switchMod!.handleIngress(device, ingressPort, frame, engine, inLayers);
      return;
    }
    if (nic != null) {
      nic!.handleIngress(device, ingressPort, frame, engine, inLayers);
      return;
    }
    engine.recordFrameEvent(
      protocol: frame.protocolType,
      lastDeviceId: engine.topology.findPeer(PortRef(device.id, ingressPort))?.device.id,
      atDeviceId: device.id,
      ingressPortName: ingressPort,
      inboundFrame: frame,
      inLayers: inLayers,
    );
  }
}

/// Builds the [DeviceStack] for any [DeviceNode] based on its [DeviceRole].
typedef StackBuilderFn = DeviceStack Function(DeviceNode device);

final class StackFactory {
  static StackBuilderFn builder = defaultBuilder;

  static DeviceStack createFor(DeviceNode device) => builder(device);

  static DeviceStack defaultBuilder(DeviceNode device) {
    if (device.role == DeviceRole.hub) {
      final hub = HubModule();
      return DeviceStack(device: device, hub: hub, modules: [hub]);
    }
    final nic = NicModule();
    final arp = ArpModule();
    final ipv4 = Ipv4Module();
    final icmp = IcmpModule();
    final udp = UdpModule();
    final dhcp = DhcpModule();
    final dns = DnsModule();
    final tcpHttp = TcpHttpModule();
    udp
      ..onDhcp = dhcp.handleIngress
      ..onDns = dns.handleIngress;
    if (device.role == DeviceRole.l2Switch || device.role == DeviceRole.l3Switch) {
      final sw = SwitchModule();
      final dtp = DtpModule();
      final stp = StpModule();
      final cdp = CdpModule();
      final rip = device.role == DeviceRole.l3Switch ? RipModule() : null;
      final ospf = device.role == DeviceRole.l3Switch ? OspfModule() : null;
      if (rip != null) {
        udp.onRip = rip.handleIngress;
      }
      return DeviceStack(
        device: device,
        switchMod: sw,
        nic: nic,
        arp: arp,
        ipv4: ipv4,
        icmp: icmp,
        udp: udp,
        dhcp: dhcp,
        dns: dns,
        tcpHttp: tcpHttp,
        onReceiveIpv4: ipv4.handleIngress,
        onReceiveUdp: udp.handleIngress,
        onReceiveTcp: tcpHttp.handleIngress,
        onReceiveOspf: ospf?.handleIngress,
        onReceiveDtp: dtp.handleIngress,
        onReceiveStp: stp.handleIngress,
        onReceiveCdp: cdp.handleIngress,
        modules: [
          sw,
          stp,
          dtp,
          cdp,
          nic,
          arp,
          ipv4,
          icmp,
          udp,
          dhcp,
          dns,
          tcpHttp,
          if (rip != null) rip,
          if (ospf != null) ospf,
        ],
      );
    }
    if (device.role == DeviceRole.router) {
      final cdp = CdpModule();
      final rip = RipModule();
      final ospf = OspfModule();
      udp.onRip = rip.handleIngress;
      return DeviceStack(
        device: device,
        nic: nic,
        arp: arp,
        ipv4: ipv4,
        icmp: icmp,
        udp: udp,
        dhcp: dhcp,
        dns: dns,
        tcpHttp: tcpHttp,
        onReceiveIpv4: ipv4.handleIngress,
        onReceiveUdp: udp.handleIngress,
        onReceiveTcp: tcpHttp.handleIngress,
        onReceiveOspf: ospf.handleIngress,
        onReceiveCdp: cdp.handleIngress,
        modules: [cdp, nic, arp, ipv4, icmp, udp, dhcp, dns, tcpHttp, rip, ospf],
      );
    }
    return DeviceStack(
      device: device,
      nic: nic,
      arp: arp,
      ipv4: ipv4,
      icmp: icmp,
      udp: udp,
      dhcp: dhcp,
      dns: dns,
      tcpHttp: tcpHttp,
      onReceiveIpv4: ipv4.handleIngress,
      onReceiveUdp: udp.handleIngress,
      onReceiveTcp: tcpHttp.handleIngress,
      modules: [nic, arp, ipv4, icmp, udp, dhcp, dns, tcpHttp],
    );
  }
}
