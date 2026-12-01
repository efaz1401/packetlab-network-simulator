import 'package:sim_core/sim_core.dart';

import 'command_tree.dart';
import 'terminal_session.dart';

/// Describes a hardware device template offered by a [VendorPlugin].
class DeviceTemplate {
  const DeviceTemplate({
    required this.id,
    required this.vendorId,
    required this.displayName,
    required this.category,
    required this.role,
    required this.description,
    required this.defaultPorts,
  });

  final String id;
  final String vendorId;
  final String displayName;
  final String category;
  final DeviceRole role;
  final String description;
  final List<PortSpec> defaultPorts;
}

/// Vendor-specific CLI implementation plugged into [TerminalSession].
abstract interface class CliDialect {
  String get prompt;
  bool get isAwaitingPassword;
  String get bootBanner;

  String execute(String line, TerminalSession session);
  TabCompleteResult tabComplete(String input);
  List<CliHelpItem> contextHelp(String input);
  void ctrlZ(TerminalSession session);
  void ctrlC(TerminalSession session);
  void reset();
}

/// Vendor extension boundary: packages new device hardware catalogs, CLI
/// dialects, and config renderers without modifying `sim_core`.
abstract interface class VendorPlugin {
  String get vendorId;
  String get displayName;
  List<DeviceTemplate> get deviceTemplates;

  DeviceNode instantiate(
    String templateId, {
    required String id,
    required String displayName,
    required double x,
    required double y,
  });

  CliDialect? createCliDialect(
    DeviceNode device,
    Topology topology,
    SimulationEngine engine,
  );

  String renderRunningConfig(DeviceNode device);
}

/// Registry holding all active [VendorPlugin]s (Cisco in Beta; MikroTik/Juniper/etc. later).
class VendorRegistry {
  final Map<String, VendorPlugin> _plugins = {};

  void register(VendorPlugin plugin) {
    _plugins[plugin.vendorId] = plugin;
  }

  VendorPlugin? byId(String vendorId) => _plugins[vendorId];

  List<VendorPlugin> get plugins => List.unmodifiable(_plugins.values);

  List<DeviceTemplate> get allTemplates => [
    for (final p in _plugins.values) ...p.deviceTemplates,
  ];

  DeviceTemplate? findTemplate(String vendorId, String templateId) {
    final plugin = _plugins[vendorId];
    if (plugin == null) return null;
    for (final t in plugin.deviceTemplates) {
      if (t.id == templateId) return t;
    }
    return null;
  }

  DeviceNode instantiate(
    String vendorId,
    String templateId, {
    required String id,
    required String displayName,
    required double x,
    required double y,
  }) {
    final plugin = _plugins[vendorId];
    if (plugin == null) {
      throw ArgumentError('Unknown vendorId: $vendorId');
    }
    return plugin.instantiate(
      templateId,
      id: id,
      displayName: displayName,
      x: x,
      y: y,
    );
  }
}
