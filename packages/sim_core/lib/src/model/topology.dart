import 'device_config.dart';
import 'device_node.dart';
import 'enums.dart';
import 'link.dart';

typedef PeerConnection = ({DeviceNode device, PortSpec port, Link link});

/// Graph of placed devices, cables, and canvas notes.
final class Topology {
  final Map<String, DeviceNode> devices = <String, DeviceNode>{};
  final Map<String, Link> links = <String, Link>{};
  final List<CanvasNote> notes = <CanvasNote>[];

  int _nextLinkSeq = 1;

  void addDevice(DeviceNode device) {
    if (devices.containsKey(device.id)) {
      throw StateError('Device "${device.id}" already exists in topology');
    }
    devices[device.id] = device;
    recomputeLinkStates();
  }

  /// Removes device and all attached links; returns removed links for Undo support.
  List<Link> removeDevice(String deviceId) {
    devices.remove(deviceId);
    final removed = <Link>[];
    final toRemove = <String>[];
    for (final entry in links.entries) {
      if (entry.value.a.deviceId == deviceId || entry.value.b.deviceId == deviceId) {
        toRemove.add(entry.key);
        removed.add(entry.value);
      }
    }
    for (final id in toRemove) {
      links.remove(id);
    }
    recomputeLinkStates();
    return removed;
  }

  Link? linkAt(PortRef ref) {
    for (final link in links.values) {
      if (link.connects(ref)) return link;
    }
    return null;
  }

  PeerConnection? findPeer(PortRef ref) {
    final link = linkAt(ref);
    if (link == null) return null;
    final otherRef = link.otherEnd(ref);
    final otherDev = devices[otherRef.deviceId];
    if (otherDev == null) return null;
    final otherPort = otherDev.tryPort(otherRef.port);
    if (otherPort == null) return null;
    return (device: otherDev, port: otherPort, link: link);
  }

  static bool isMediaCompatible(PortMedia media, CableType cable) {
    return switch (cable) {
      CableType.autoChoose => true,
      CableType.copperStraight || CableType.copperCross => media == PortMedia.copper,
      CableType.console => media == PortMedia.console,
      CableType.serialDce || CableType.serialDte => media == PortMedia.serial,
    };
  }

  /// Resolves `CableType.autoChoose` using Packet Tracer's OSI-layer straight/cross rules.
  static CableType resolveAutoCable(
    DeviceNode devA,
    PortSpec portA,
    DeviceNode devB,
    PortSpec portB,
  ) {
    if (portA.media != portB.media) {
      throw ArgumentError('Incompatible port media: ${portA.media} vs ${portB.media}');
    }
    return switch (portA.media) {
      PortMedia.console => CableType.console,
      PortMedia.serial => CableType.serialDce,
      PortMedia.copper => _sameCopperGroup(devA.role, devB.role)
          ? CableType.copperCross
          : CableType.copperStraight,
    };
  }

  static bool _sameCopperGroup(DeviceRole a, DeviceRole b) {
    int group(DeviceRole r) => switch (r) {
          DeviceRole.hub || DeviceRole.l2Switch || DeviceRole.l3Switch => 1,
          DeviceRole.router || DeviceRole.pc || DeviceRole.server => 2,
        };
    return group(a) == group(b);
  }

  Link connect(
    PortRef a,
    PortRef b,
    CableType requestedCable, {
    String? id,
    PortRef? explicitDce,
  }) {
    if (a.deviceId == b.deviceId) {
      throw ArgumentError('Cannot connect a device to itself (${a.deviceId})');
    }
    final devA = devices[a.deviceId];
    final devB = devices[b.deviceId];
    if (devA == null || devB == null) {
      throw ArgumentError('Unknown device in link $a <-> $b');
    }
    final portA = devA.port(a.port);
    final portB = devB.port(b.port);
    if (linkAt(a) != null) {
      throw StateError('Port $a is already connected');
    }
    if (linkAt(b) != null) {
      throw StateError('Port $b is already connected');
    }
    final cable = requestedCable == CableType.autoChoose
        ? resolveAutoCable(devA, portA, devB, portB)
        : requestedCable;
    if (!isMediaCompatible(portA.media, cable) || !isMediaCompatible(portB.media, cable)) {
      throw ArgumentError('Cable $cable incompatible with ${portA.media}/${portB.media}');
    }
    PortRef? dce = explicitDce;
    if (dce == null) {
      if (cable == CableType.serialDce) {
        dce = a;
      } else if (cable == CableType.serialDte) {
        dce = b;
      }
    }
    final String linkId;
    if (id != null) {
      linkId = id;
      final m = RegExp(r'^lnk_(\d+)$').firstMatch(id);
      if (m != null) {
        final parsed = int.parse(m.group(1)!);
        if (parsed >= _nextLinkSeq) _nextLinkSeq = parsed + 1;
      }
    } else {
      while (links.containsKey('lnk_$_nextLinkSeq')) {
        _nextLinkSeq++;
      }
      linkId = 'lnk_${_nextLinkSeq++}';
    }
    final link = Link(id: linkId, cable: cable, a: a, b: b, dce: dce);
    links[linkId] = link;
    recomputeLinkStates();
    return link;
  }

  Link? disconnect(String linkId) {
    final removed = links.remove(linkId);
    recomputeLinkStates();
    return removed;
  }

  /// Recomputes L1 carrier & L2 line-protocol state on every device port, sub-interface, loopback, and SVI.
  void recomputeLinkStates() {
    for (final dev in devices.values) {
      // 1. Physical ports
      for (final p in dev.ports) {
        final cfg = dev.config.interfaces[p.name];
        final st = dev.runtime.portState(p.name);
        final adminUp = cfg?.adminUp ?? (dev.role == DeviceRole.hub || dev.role == DeviceRole.pc || dev.role == DeviceRole.server);
        final peer = findPeer(PortRef(dev.id, p.name));
        if (!dev.poweredOn || !adminUp || st.errDisabled || peer == null || !peer.device.poweredOn) {
          st.carrierUp = false;
          st.lineProtocolUp = false;
          if ((dev.role == DeviceRole.l2Switch || dev.role == DeviceRole.l3Switch) &&
              cfg != null &&
              !cfg.isRoutedPort &&
              cfg.mode != SwitchportMode.trunk) {
            st.switchMode = OperationalSwitchMode.access;
          }
          continue;
        }
        final peerCfg = peer.device.config.interfaces[peer.port.name];
        final peerSt = peer.device.runtime.portState(peer.port.name);
        final peerAdminUp = peerCfg?.adminUp ??
            (peer.device.role == DeviceRole.hub ||
                peer.device.role == DeviceRole.pc ||
                peer.device.role == DeviceRole.server);
        if (!peerAdminUp || peerSt.errDisabled) {
          st.carrierUp = false;
          st.lineProtocolUp = false;
          if ((dev.role == DeviceRole.l2Switch || dev.role == DeviceRole.l3Switch) &&
              cfg != null &&
              !cfg.isRoutedPort &&
              cfg.mode != SwitchportMode.trunk) {
            st.switchMode = OperationalSwitchMode.access;
          }
          continue;
        }
        st.carrierUp = true;
        if (p.media == PortMedia.serial) {
          final dceRef = peer.link.dce;
          final dceDev = dceRef == null ? null : devices[dceRef.deviceId];
          final dceClock = dceDev?.config.interfaces[dceRef!.port]?.clockRate;
          st.lineProtocolUp = dceClock != null && dceClock > 0;
        } else {
          st.lineProtocolUp = true;
          if ((dev.role == DeviceRole.l2Switch || dev.role == DeviceRole.l3Switch) &&
              cfg != null &&
              !cfg.isRoutedPort) {
            if (cfg.mode == SwitchportMode.trunk) {
              st.switchMode = OperationalSwitchMode.trunk;
            } else if (cfg.mode == SwitchportMode.access || cfg.nonegotiate) {
              st.switchMode = OperationalSwitchMode.access;
            }
          }
        }
      }

      // 2. Virtual interfaces (sub-interfaces, loopbacks, SVIs)
      for (final entry in dev.config.interfaces.entries) {
        final name = entry.key;
        final cfg = entry.value;
        if (dev.tryPort(name) != null) continue;
        final st = dev.runtime.portState(name);
        if (!dev.poweredOn || !cfg.adminUp) {
          st.carrierUp = false;
          st.lineProtocolUp = false;
        } else if (cfg.isLoopback) {
          st.carrierUp = true;
          st.lineProtocolUp = true;
        } else if (cfg.isSubInterface) {
          final parent = cfg.parentInterfaceName!;
          final parentState = dev.runtime.portState(parent);
          st.carrierUp = parentState.carrierUp;
          st.lineProtocolUp = parentState.lineProtocolUp;
        } else if (cfg.isSvi) {
          final vlanId = cfg.sviVlanId;
          final active = vlanId != null && _hasActiveForwardingPortForVlan(dev, vlanId);
          st.carrierUp = active;
          st.lineProtocolUp = active;
        }
      }
    }
  }

  bool _hasActiveForwardingPortForVlan(DeviceNode dev, int vlanId) {
    if (!dev.config.vlans.containsKey(vlanId)) return false;
    for (final p in dev.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = dev.config.interfaces[p.name];
      if (cfg == null || cfg.isRoutedPort) continue;
      final st = dev.runtime.portState(p.name);
      if (!st.lineProtocolUp) continue;
      final stpState = dev.runtime.stp.portStates[p.name];
      if (stpState != null && stpState != StpPortState.forwarding) continue;
      if (st.switchMode == OperationalSwitchMode.trunk) {
        if (cfg.allowsVlanOnTrunk(vlanId)) return true;
      } else if (cfg.accessVlan == vlanId) {
        return true;
      }
    }
    return false;
  }

  LinkLight linkLight(PortRef ref) {
    final link = linkAt(ref);
    if (link == null) return LinkLight.down;
    if (link.cable == CableType.console) return LinkLight.console;
    final dev = devices[ref.deviceId];
    if (dev == null) return LinkLight.down;
    final st = dev.runtime.portState(ref.port);
    if (st.errDisabled || !st.carrierUp || !st.lineProtocolUp) return LinkLight.down;
    if (dev.role == DeviceRole.l2Switch || dev.role == DeviceRole.l3Switch) {
      final cfg = dev.config.interfaces[ref.port];
      if (cfg != null && !cfg.isRoutedPort) {
        final stpState = dev.runtime.stp.portStates[ref.port];
        if (stpState != null && stpState != StpPortState.forwarding) {
          return LinkLight.blocking;
        }
      }
    }
    return LinkLight.up;
  }
}
