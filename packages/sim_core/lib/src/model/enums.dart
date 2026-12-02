enum DeviceRole { router, l2Switch, l3Switch, pc, server, hub }

enum PortMedia { copper, serial, console }

enum CableType {
  autoChoose,
  copperStraight,
  copperCross,
  console,
  serialDce,
  serialDte,
}

enum LinkLight { up, down, blocking, console }

enum SwitchportMode { access, trunk, dynamicAuto, dynamicDesirable }

enum OperationalSwitchMode { access, trunk }

enum StpPortState { disabled, blocking, listening, learning, forwarding }

enum ProtocolType {
  ethernet,
  dtp,
  cdp,
  arp,
  icmp,
  stp,
  rip,
  ospf,
  dhcp,
  dns,
  tcp,
  telnet,
  ssh,
  http,
  udp,
}

enum OsiAction {
  encapsulate,
  deEncapsulate,
  transfer,
  accept,
  queue,
  drop,
  transmit,
}

enum SimMode { realtime, simulation }

enum PduDeliveryStatus { inProgress, successful, failed }

enum DnsRecordType { a, cname }

enum RouteSource { connected, staticRoute, rip, ospf }
