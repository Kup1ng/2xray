import 'package:onexray/service/connect/routing/options.dart';

enum ConnectionPlatform { ios, macos, android, windows, linux }

enum SelectionKind { automatic, source, server }

enum TrafficMode { smart, allVpn, custom }

class ServerSelection {
  final SelectionKind kind;
  final int? id;

  const ServerSelection.automatic() : kind = SelectionKind.automatic, id = null;
  const ServerSelection.server(int this.id) : kind = SelectionKind.server;
  const ServerSelection.source(int this.id) : kind = SelectionKind.source;

  factory ServerSelection.fromJson(Map<String, dynamic> value) {
    final kind = SelectionKind.values
        .where((kind) => kind.name == value['kind'])
        .firstOrNull;
    return switch (kind) {
      SelectionKind.automatic => const ServerSelection.automatic(),
      SelectionKind.server => ServerSelection.server(value['id'] as int),
      SelectionKind.source => ServerSelection.source(value['id'] as int),
      null => const ServerSelection.automatic(),
    };
  }

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    if (id != null) 'id': id,
  };
}

/// 2xray: what a user Smart rule matches.
enum SmartRuleType { domain, ip, region, process }

/// 2xray: where a matched user Smart rule sends traffic.
enum SmartRuleAction { proxy, direct, block }

/// 2xray: one user-defined Smart routing rule. Rules keep their order and run
/// before the built-in Smart categories, so they always win.
class SmartCustomRule {
  final SmartRuleType type;
  final String value;
  final SmartRuleAction action;

  const SmartCustomRule({
    required this.type,
    required this.value,
    required this.action,
  });

  factory SmartCustomRule.fromJson(Map<String, dynamic> json) =>
      SmartCustomRule(
        type: SmartRuleType.values.firstWhere(
          (type) => type.name == json['type'],
          orElse: () => SmartRuleType.domain,
        ),
        value: json['value'] as String? ?? '',
        action: SmartRuleAction.values.firstWhere(
          (action) => action.name == json['action'],
          orElse: () => SmartRuleAction.proxy,
        ),
      );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'value': value.trim(),
    'action': action.name,
  };

  SmartCustomRule copyWith({
    SmartRuleType? type,
    String? value,
    SmartRuleAction? action,
  }) => SmartCustomRule(
    type: type ?? this.type,
    value: value ?? this.value,
    action: action ?? this.action,
  );

  /// File name of a process path, keeping the user's spelling.
  static String processName(String value) {
    final normalized = value.trim().replaceAll('\\', '/');
    final parts = normalized.split('/');
    return parts.isEmpty ? normalized : parts.last;
  }

  /// Xray `process` matcher values. Names are case-sensitive in Xray, so the
  /// common spellings are emitted together; folders keep a trailing slash.
  List<String> processMatchers() {
    final raw = value.trim();
    if (raw.isEmpty) return const [];
    final normalized = raw.replaceAll('\\', '/');
    if (normalized.endsWith('/')) return [normalized];
    final name = processName(normalized);
    if (name.isEmpty) return const [];
    String capitalized(String text) => text.isEmpty
        ? text
        : text[0].toUpperCase() + text.substring(1).toLowerCase();
    return {name, name.toLowerCase(), capitalized(name)}.toList();
  }

  /// Plain names match the domain and all of its subdomains.
  String domainMatcher() {
    final raw = value.trim();
    if (raw.contains(':')) return raw;
    final host = raw.startsWith('*.') ? raw.substring(2) : raw;
    return 'domain:${host.toLowerCase()}';
  }

  void validate() {
    if (value.trim().isEmpty) {
      throw const FormatException('Smart rule value is empty');
    }
  }
}

class SmartRoutingSettings {
  final int entryCount;
  final int? finalExitId;
  final List<String> directRegions;
  final bool directPrivate;
  final bool directApple;
  final bool directWindows;
  final bool proxyGooglePlay;
  final bool directDns;
  final RoutingDnsSettings dns;
  final RoutingSniffingSettings sniffing;
  final RoutingSelectionSettings selection;
  String get directDnsAddress => dns.directAddress;
  final bool fakeDns;
  final bool fragment;
  final bool blockAds;

  /// 2xray "None" mode: unmatched traffic goes direct instead of the proxy.
  final bool defaultDirect;

  /// 2xray user rules (domain, IP, country or app), without a count limit.
  final List<SmartCustomRule> customRules;

  /// 2xray split tunnel (None mode only): the TUN routes only proxied/blocked
  /// destinations, so everything else (games, PacketRaft) never enters it.
  final bool splitTunnel;

  bool get effectiveSplitTunnel => defaultDirect && splitTunnel;

  bool get hasCnDirect =>
      directRegions.any((code) => code.toUpperCase() == 'CN');

  SmartRoutingSettings({
    this.entryCount = 1,
    this.finalExitId,
    Iterable<String> directRegions = const ['CN'],
    this.directPrivate = true,
    this.directApple = true,
    this.directWindows = true,
    this.proxyGooglePlay = false,
    this.directDns = true,
    String? directDnsAddress,
    RoutingDnsSettings dns = const RoutingDnsSettings(),
    this.sniffing = const RoutingSniffingSettings(),
    this.selection = const RoutingSelectionSettings(),
    this.fakeDns = false,
    this.fragment = false,
    this.blockAds = false,
    this.defaultDirect = false,
    Iterable<SmartCustomRule> customRules = const [],
    this.splitTunnel = false,
  }) : dns = directDnsAddress == null
           ? dns
           : dns.withDirectAddress(directDnsAddress),
       directRegions = List.unmodifiable(directRegions),
       customRules = List.unmodifiable(customRules) {
    if (entryCount < 1 || entryCount > 3) {
      throw const FormatException('Entry count must be 1–3');
    }
  }

  factory SmartRoutingSettings.fromJson(Map<String, dynamic> value) =>
      SmartRoutingSettings(
        entryCount: value['entryCount'] as int? ?? 1,
        finalExitId: value['finalExitId'] as int?,
        directRegions:
            (value['directRegions'] as List?)?.cast<String>() ?? ['CN'],
        directPrivate: value['directPrivate'] as bool? ?? true,
        directApple: value['directApple'] as bool? ?? true,
        directWindows: value['directWindows'] as bool? ?? true,
        proxyGooglePlay: value['proxyGooglePlay'] as bool? ?? false,
        directDns: value['directDns'] as bool? ?? true,
        directDnsAddress: value['directDnsAddress'] as String?,
        dns: RoutingDnsSettings.fromJson(
          value['dns'] as Map<String, dynamic>? ?? {},
        ),
        sniffing: RoutingSniffingSettings.fromJson(
          value['sniffing'] as Map<String, dynamic>? ?? {},
        ),
        selection: RoutingSelectionSettings.fromJson(
          value['selection'] as Map<String, dynamic>? ?? {},
        ),
        fakeDns: value['fakeDns'] as bool? ?? false,
        fragment: value['fragment'] as bool? ?? false,
        blockAds: value['blockAds'] as bool? ?? false,
        defaultDirect: value['defaultDirect'] as bool? ?? false,
        splitTunnel: value['splitTunnel'] as bool? ?? false,
        customRules: [
          for (final rule in value['customRules'] as List? ?? const [])
            if (rule is Map)
              SmartCustomRule.fromJson(Map<String, dynamic>.from(rule)),
        ],
      );

  Map<String, dynamic> toJson() => {
    'entryCount': entryCount,
    'finalExitId': finalExitId,
    'directRegions': directRegions,
    'directPrivate': directPrivate,
    'directApple': directApple,
    'directWindows': directWindows,
    'proxyGooglePlay': proxyGooglePlay,
    'directDns': directDns,
    'dns': dns.toJson(),
    'sniffing': sniffing.toJson(),
    'selection': selection.toJson(),
    'fakeDns': fakeDns,
    'fragment': fragment,
    'blockAds': blockAds,
    'defaultDirect': defaultDirect,
    'splitTunnel': splitTunnel,
    'customRules': [for (final rule in customRules) rule.toJson()],
  };

  void validate() {
    for (final rule in customRules) {
      rule.validate();
    }
    dns.validate(directEnabled: directDns || defaultDirect);
    sniffing.validate(fakeDns: fakeDns);
    selection.validate();
  }
}

/// Retains the normal selection while Raw is active. The coordinator stores
/// this value together with tunnel/log settings in one database transaction.
class ConnectionSettings {
  final bool expert;
  final int? rawId;
  final ServerSelection selection;

  /// Device-local ordinary intent retained while a provider graph is selected.
  /// It is never an input to compilation or part of connection-asset backups.
  final ServerSelection? rememberedOrdinarySelection;
  final TrafficMode trafficMode;
  final int? customId;
  final SmartRoutingSettings smart;

  ConnectionSettings({
    this.expert = false,
    this.rawId,
    this.selection = const ServerSelection.automatic(),
    this.rememberedOrdinarySelection,
    this.trafficMode = TrafficMode.smart,
    this.customId,
    SmartRoutingSettings? smart,
  }) : smart = smart ?? SmartRoutingSettings();

  factory ConnectionSettings.fromJson(Map<String, dynamic> value) =>
      ConnectionSettings(
        expert: value['expert'] as bool? ?? false,
        rawId: value['rawId'] as int?,
        selection: ServerSelection.fromJson(
          value['selection'] as Map<String, dynamic>? ?? {'kind': 'automatic'},
        ),
        rememberedOrdinarySelection: _readRememberedSelection(
          value['rememberedOrdinarySelection'],
        ),
        trafficMode: TrafficMode.values.byName(
          value['trafficMode'] as String? ?? 'smart',
        ),
        customId: value['customId'] as int?,
        smart: SmartRoutingSettings.fromJson(
          value['smart'] as Map<String, dynamic>? ?? {},
        ),
      );

  Map<String, dynamic> toJson() => {
    'expert': expert,
    'rawId': rawId,
    'selection': selection.toJson(),
    if (rememberedOrdinarySelection != null)
      'rememberedOrdinarySelection': rememberedOrdinarySelection!.toJson(),
    'trafficMode': trafficMode.name,
    'customId': customId,
    'smart': smart.toJson(),
  };

  int requiredEntries({int? customEntryCount}) {
    if (expert) return 0;
    if (selection.kind == SelectionKind.server ||
        trafficMode == TrafficMode.allVpn) {
      return 1;
    }
    return switch (trafficMode) {
      TrafficMode.smart => smart.entryCount,
      TrafficMode.allVpn => 1,
      TrafficMode.custom =>
        customEntryCount ?? (throw StateError('Custom route is required')),
    };
  }

  int? get finalExitId =>
      !expert && trafficMode == TrafficMode.smart ? smart.finalExitId : null;

  static ServerSelection? _readRememberedSelection(Object? value) {
    if (value is! Map) return null;
    final kind = value['kind'];
    if (kind == 'automatic') return const ServerSelection.automatic();
    final id = value['id'];
    if (id is! int) return null;
    if (kind == 'source' && id >= 0) return ServerSelection.source(id);
    if (kind == 'server' && id > 0) return ServerSelection.server(id);
    return null;
  }
}
