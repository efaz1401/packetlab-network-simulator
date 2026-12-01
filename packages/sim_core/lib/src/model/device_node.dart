import '../net/network_types.dart';
import 'device_config.dart';
import 'device_runtime.dart';
import 'enums.dart';

/// A network device placed in a Topology.
final class DeviceNode {
  final String id;
  final String vendorId;
  final String modelId;
  final DeviceRole role;
  String displayName;
  double x;
  double y;
  bool poweredOn;
  final List<PortSpec> ports;
  final DeviceConfig factoryConfig;
  DeviceConfig config;
  DeviceConfig? startupConfig;
  final DeviceRuntime runtime;

  DeviceNode({
    required this.id,
    required this.vendorId,
    required this.modelId,
    required this.role,
    required this.displayName,
    required this.x,
    required this.y,
    required this.ports,
    required this.factoryConfig,
    DeviceConfig? config,
    this.startupConfig,
    this.poweredOn = true,
  })  : config = config ?? factoryConfig.copy(),
        runtime = DeviceRuntime();

  PortSpec port(String name) => ports.firstWhere(
        (p) => p.name == name,
        orElse: () => throw ArgumentError('Port "$name" not found on device "$id"'),
      );

  PortSpec? tryPort(String name) {
    for (final p in ports) {
      if (p.name == name) return p;
    }
    return null;
  }

  /// Base device MAC (used for STP Bridge ID and SVI virtual interfaces).
  MacAddress get baseMac =>
      ports.isNotEmpty ? ports.first.mac : MacAddress.forPort(id, 'base');

  /// Effective MAC for any physical interface, sub-interface, or SVI.
  MacAddress macFor(String ifaceName) {
    final override = config.interfaces[ifaceName]?.macOverride;
    if (override != null) return override;
    final parent = config.interfaces[ifaceName]?.parentInterfaceName;
    final phys = tryPort(parent ?? ifaceName);
    if (phys != null) return phys.mac;
    return baseMac;
  }

  void saveStartup() {
    startupConfig = config.copy();
  }

  void eraseStartup() {
    startupConfig = null;
  }

  void reload() {
    if (role == DeviceRole.router ||
        role == DeviceRole.l2Switch ||
        role == DeviceRole.l3Switch) {
      config = (startupConfig ?? factoryConfig).copy();
    }
    runtime.clear();
  }
}
