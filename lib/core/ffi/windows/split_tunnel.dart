import 'dart:convert';
import 'dart:io';

/// A TUN that takes only some routes but all system DNS.
///
/// Windows then needs two things the Core does not set: the adapter behind the
/// physical one, and the tunnel DNS before the physical adapter's servers,
/// which the Core's `dns` leak block leaves unanswered.
class WindowsSplitTunnel {
  static const guardOption = '--split-tunnel';

  final String adapter;
  final String dnsServer;

  const WindowsSplitTunnel({required this.adapter, required this.dnsServer});

  /// Null when [config] has no TUN, takes the default route, or leaves DNS
  /// outside the tunnel reachable.
  static WindowsSplitTunnel? fromConfig(String config) {
    final root = jsonDecode(config);
    final inbounds = root is Map ? root['inbounds'] : null;
    if (inbounds is! List) return null;
    for (final inbound in inbounds) {
      if (inbound is! Map || inbound['protocol'] != 'tun') continue;
      final settings = inbound['settings'];
      if (settings is! Map) continue;
      final adapter = settings['name'];
      final routes = _strings(settings['autoSystemRoutingTable']);
      final blocked = _strings(settings['autoSystemWfpBlockLeak']);
      final dnsServer = _strings(settings['dns'])
          .where(
            (address) =>
                InternetAddress.tryParse(address)?.type ==
                InternetAddressType.IPv4,
          )
          .firstOrNull;
      if (adapter is! String ||
          adapter.isEmpty ||
          adapter.contains('"') ||
          dnsServer == null ||
          routes.isEmpty ||
          routes.any(_isDefaultRoute) ||
          !blocked.contains('dns')) {
        continue;
      }
      return WindowsSplitTunnel(adapter: adapter, dnsServer: dnsServer);
    }
    return null;
  }

  List<String> guardArguments(List<String> coreArguments) => [
    guardOption,
    adapter,
    dnsServer,
    ...coreArguments,
  ];

  static List<String> _strings(Object? value) =>
      value is List ? value.whereType<String>().toList() : const [];

  // Also the two halves that stand for a whole address family.
  static bool _isDefaultRoute(String route) =>
      route.endsWith('/0') || route.endsWith('/1');
}
