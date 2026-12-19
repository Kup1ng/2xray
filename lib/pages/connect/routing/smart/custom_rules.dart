import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onexray/pages/connect/routing/smart/controller.dart';
import 'package:onexray/pages/connect/routing/widgets.dart';
import 'package:onexray/service/connect/routing/smart/installed_apps.dart';
import 'package:onexray/service/connect/settings.dart';

/// 2xray strings follow the app language: Persian or English.
String smartText(BuildContext context, String en, String fa) =>
    Localizations.localeOf(context).languageCode == 'fa' ? fa : en;

String smartActionLabel(BuildContext context, SmartRuleAction action) =>
    switch (action) {
      SmartRuleAction.proxy => smartText(context, 'Proxy', 'پروکسی'),
      SmartRuleAction.direct => smartText(context, 'Direct', 'دایرکت'),
      SmartRuleAction.block => smartText(context, 'Block', 'بلاک'),
    };

String smartTypeLabel(BuildContext context, SmartRuleType type) =>
    switch (type) {
      SmartRuleType.domain => smartText(context, 'Domain', 'دامنه'),
      SmartRuleType.ip => smartText(context, 'IP / CIDR', 'آی‌پی / رنج'),
      SmartRuleType.region => smartText(context, 'Country', 'کشور'),
      SmartRuleType.process => smartText(context, 'App', 'برنامه'),
    };

IconData smartTypeIcon(SmartRuleType type) => switch (type) {
  SmartRuleType.domain => LucideIcons.globe,
  SmartRuleType.ip => LucideIcons.network,
  SmartRuleType.region => LucideIcons.earth,
  SmartRuleType.process => LucideIcons.appWindow,
};

Color _actionColor(BuildContext context, SmartRuleAction action) {
  final scheme = Theme.of(context).colorScheme;
  return switch (action) {
    SmartRuleAction.proxy => scheme.primary,
    SmartRuleAction.direct => Colors.green.shade600,
    SmartRuleAction.block => scheme.error,
  };
}

/// 2xray: All (proxy by default) or None (direct by default).
class SmartModeCard extends StatelessWidget {
  final SmartRoutingEditorController controller;
  final SmartRoutingEditorState state;

  const SmartModeCard({
    super.key,
    required this.controller,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final direct = state.draft.defaultDirect;
    final enabled = !state.busy && state.original != null;
    return RoutingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RoutingCardHeader(
            title: smartText(context, 'Default route', 'مسیر پیش‌فرض'),
            icon: LucideIcons.route,
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      key: const ValueKey('smart-mode-all'),
                      label: Text(
                        smartText(
                          context,
                          'All — everything via proxy',
                          'All — همه از پروکسی',
                        ),
                      ),
                      selected: !direct,
                      onSelected: enabled
                          ? (_) => controller.update('defaultDirect', false)
                          : null,
                    ),
                    ChoiceChip(
                      key: const ValueKey('smart-mode-none'),
                      label: Text(
                        smartText(
                          context,
                          'None — everything direct',
                          'None — همه دایرکت',
                        ),
                      ),
                      selected: direct,
                      onSelected: enabled
                          ? (_) => controller.update('defaultDirect', true)
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  direct
                      ? smartText(
                          context,
                          'Traffic goes direct. Only your Proxy rules use the VPN, Block rules are dropped.',
                          'همه ترافیک دایرکت می‌رود. فقط قوانینی که «پروکسی» هستند از VPN رد می‌شوند و قوانین «بلاک» مسدود می‌شوند.',
                        )
                      : smartText(
                          context,
                          'Traffic uses the VPN. Your Direct and Block rules, and the switches below, make exceptions.',
                          'همه ترافیک از VPN می‌رود. قوانین «دایرکت» و «بلاک» شما و گزینه‌های پایین استثنا هستند.',
                        ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (direct) ...[
                  const SizedBox(height: 6),
                  SwitchListTile(
                    key: const ValueKey('smart-split-tunnel'),
                    contentPadding: EdgeInsets.zero,
                    value: state.draft.splitTunnel,
                    onChanged: enabled
                        ? (value) => controller.update('splitTunnel', value)
                        : null,
                    title: Text(
                      smartText(
                        context,
                        'Split tunnel (for PacketRaft and games)',
                        'Split tunnel (برای PacketRaft و بازی‌ها)',
                      ),
                    ),
                    subtitle: Text(
                      smartText(
                        context,
                        'Only Proxy/Block domains and IPs enter the VPN; all other traffic skips it completely, so PacketRaft, games and anti-cheat see the normal network. Discord, Telegram, Steam, Docker, Claude, VS Code and Git app rules get their domains automatically; for other apps add Domain or IP rules.',
                        'فقط دامنه‌ها و آی‌پی‌های «پروکسی/بلاک» وارد VPN می‌شوند و بقیه ترافیک اصلاً از VPN رد نمی‌شود؛ پس PacketRaft و بازی‌ها و آنتی‌چیت شبکه عادی را می‌بینند. برای برنامه‌های Discord، Telegram، Steam، Docker، Claude، VS Code و Git دامنه‌هایشان خودکار اضافه می‌شود؛ برای برنامه‌های دیگر قانون دامنه یا آی‌پی اضافه کنید.',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 2xray: user rules for domains, IPs, countries and Windows apps.
class SmartCustomRulesCard extends StatelessWidget {
  final SmartRoutingEditorController controller;
  final SmartRoutingEditorState state;

  const SmartCustomRulesCard({
    super.key,
    required this.controller,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final rules = state.draft.customRules;
    final enabled = !state.busy && state.original != null;
    return RoutingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RoutingCardHeader(
            title: smartText(context, 'My rules', 'قوانین من'),
            icon: LucideIcons.listOrdered,
            description: smartText(
              context,
              'Checked top to bottom, before every other Smart option.',
              'از بالا به پایین بررسی می‌شوند و بر همه گزینه‌های دیگر اولویت دارند.',
            ),
          ),
          if (rules.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 8),
              child: Text(
                smartText(context, 'No rules yet.', 'هنوز قانونی اضافه نشده.'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          for (final (index, rule) in rules.indexed)
            _ruleTile(context, index, rule, enabled, rules.length),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in [
                  if (Platform.isWindows) SmartRuleType.process,
                  SmartRuleType.domain,
                  SmartRuleType.ip,
                  SmartRuleType.region,
                ])
                  OutlinedButton.icon(
                    key: ValueKey('smart-add-${type.name}'),
                    onPressed: enabled ? () => _add(context, type) : null,
                    icon: Icon(smartTypeIcon(type), size: 16),
                    label: Text(
                      '${smartText(context, 'Add', 'افزودن')} ${smartTypeLabel(context, type)}',
                    ),
                  ),
                if (rules.isNotEmpty)
                  TextButton.icon(
                    onPressed: enabled ? () => _clear(context) : null,
                    icon: const Icon(LucideIcons.trash2, size: 16),
                    label: Text(smartText(context, 'Remove all', 'حذف همه')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ruleTile(
    BuildContext context,
    int index,
    SmartCustomRule rule,
    bool enabled,
    int count,
  ) {
    final color = _actionColor(context, rule.action);
    final title = rule.type == SmartRuleType.process
        ? SmartCustomRule.processName(rule.value)
        : rule.value;
    final subtitle =
        rule.type == SmartRuleType.process &&
            rule.value.contains(RegExp(r'[\\/]'))
        ? rule.value
        : smartTypeLabel(context, rule.type);
    return ListTile(
      key: ValueKey('smart-rule-$index'),
      dense: true,
      leading: Icon(smartTypeIcon(rule.type), size: 18),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<SmartRuleAction>(
            enabled: enabled,
            tooltip: smartText(context, 'Action', 'عملکرد'),
            initialValue: rule.action,
            onSelected: (action) =>
                controller.setCustomRuleAction(index, action),
            itemBuilder: (_) => [
              for (final action in SmartRuleAction.values)
                PopupMenuItem(
                  value: action,
                  child: Text(smartActionLabel(context, action)),
                ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                smartActionLabel(context, rule.action),
                style: TextStyle(color: color, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          IconButton(
            tooltip: smartText(context, 'Move up', 'بالا'),
            onPressed: enabled && index > 0
                ? () => controller.moveCustomRule(index, -1)
                : null,
            icon: const Icon(LucideIcons.arrowUp, size: 16),
          ),
          IconButton(
            tooltip: smartText(context, 'Move down', 'پایین'),
            onPressed: enabled && index < count - 1
                ? () => controller.moveCustomRule(index, 1)
                : null,
            icon: const Icon(LucideIcons.arrowDown, size: 16),
          ),
          IconButton(
            tooltip: smartText(context, 'Delete', 'حذف'),
            onPressed: enabled
                ? () => controller.removeCustomRule(index)
                : null,
            icon: const Icon(LucideIcons.x, size: 16),
          ),
        ],
      ),
    );
  }

  Future<void> _clear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          smartText(context, 'Remove all rules?', 'همه قوانین حذف شوند؟'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(smartText(context, 'Cancel', 'انصراف')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(smartText(context, 'Remove', 'حذف')),
          ),
        ],
      ),
    );
    if (confirmed == true) controller.clearCustomRules();
  }

  Future<void> _add(BuildContext context, SmartRuleType type) async {
    final defaultAction = state.draft.defaultDirect
        ? SmartRuleAction.proxy
        : SmartRuleAction.direct;
    final rules = await showDialog<List<SmartCustomRule>>(
      context: context,
      builder: (_) => type == SmartRuleType.process
          ? _AppRuleDialog(action: defaultAction)
          : _TextRuleDialog(
              type: type,
              action: defaultAction,
              regionCodes: state.original?.regions.regionCodes ?? const [],
            ),
    );
    if (rules != null && rules.isNotEmpty) controller.addCustomRules(rules);
  }
}

class _ActionPicker extends StatelessWidget {
  final SmartRuleAction value;
  final ValueChanged<SmartRuleAction> onChanged;

  const _ActionPicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final action in SmartRuleAction.values)
        ChoiceChip(
          label: Text(smartActionLabel(context, action)),
          selected: value == action,
          onSelected: (_) => onChanged(action),
        ),
    ],
  );
}

/// Domains, IPs or countries; one value per line, commas also split.
class _TextRuleDialog extends StatefulWidget {
  final SmartRuleType type;
  final SmartRuleAction action;
  final List<String> regionCodes;

  const _TextRuleDialog({
    required this.type,
    required this.action,
    required this.regionCodes,
  });

  @override
  State<_TextRuleDialog> createState() => _TextRuleDialogState();
}

class _TextRuleDialogState extends State<_TextRuleDialog> {
  final _text = TextEditingController();
  late SmartRuleAction _action = widget.action;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<String> get _values => {
    for (final part in _text.text.split(RegExp(r'[\n,;]+')))
      if (part.trim().isNotEmpty) part.trim(),
  }.toList();

  String _hint(BuildContext context) => switch (widget.type) {
    SmartRuleType.domain => smartText(
      context,
      'example.com\ngeosite:category-ads-all\nfull:www.example.com\nkeyword:google',
      'example.com\ngeosite:category-ads-all\nfull:www.example.com\nkeyword:google',
    ),
    SmartRuleType.ip => '1.1.1.1\n10.0.0.0/8\n2001:db8::/32\ngeoip:ir',
    SmartRuleType.region => 'IR\nCN\nRU',
    SmartRuleType.process => '',
  };

  void _submit() {
    final values = _values;
    if (values.isEmpty) {
      setState(
        () => _error = smartText(
          context,
          'Enter at least one value.',
          'حداقل یک مقدار وارد کنید.',
        ),
      );
      return;
    }
    if (widget.type == SmartRuleType.ip) {
      final invalid = values.where((value) => !_validIp(value)).toList();
      if (invalid.isNotEmpty) {
        setState(
          () => _error =
              '${smartText(context, 'Invalid IP', 'آی‌پی نامعتبر')}: ${invalid.join(', ')}',
        );
        return;
      }
    }
    Navigator.pop(context, [
      for (final value in values)
        SmartCustomRule(
          type: widget.type,
          value: widget.type == SmartRuleType.region
              ? value.toUpperCase()
              : value,
          action: _action,
        ),
    ]);
  }

  static bool _validIp(String value) {
    if (value.startsWith('geoip:') || value.startsWith('ext:')) {
      return true;
    }
    final parts = value.split('/');
    if (parts.length > 2) return false;
    if (InternetAddress.tryParse(parts.first) == null) return false;
    if (parts.length == 2) {
      final prefix = int.tryParse(parts[1]);
      final max = parts.first.contains(':') ? 128 : 32;
      if (prefix == null || prefix < 0 || prefix > max) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final codes = widget.regionCodes;
    return AlertDialog(
      title: Text(
        '${smartText(context, 'Add', 'افزودن')} ${smartTypeLabel(context, widget.type)}',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _text,
                autofocus: true,
                minLines: 4,
                maxLines: 10,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: _hint(context),
                  helperText: smartText(
                    context,
                    'One per line. No limit.',
                    'هر مورد در یک خط. بدون محدودیت تعداد.',
                  ),
                  errorText: _error,
                ),
              ),
              if (widget.type == SmartRuleType.region && codes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  smartText(context, 'Installed countries', 'کشورهای موجود'),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final code in codes)
                      ActionChip(
                        label: Text(code),
                        onPressed: () {
                          final current = _values;
                          if (current.contains(code)) return;
                          _text.text = [...current, code].join('\n');
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              _ActionPicker(
                value: _action,
                onChanged: (value) => setState(() => _action = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(smartText(context, 'Cancel', 'انصراف')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(smartText(context, 'Add', 'افزودن')),
        ),
      ],
    );
  }
}

/// Installed Windows programs, plus Browse and manual process names.
class _AppRuleDialog extends StatefulWidget {
  final SmartRuleAction action;

  const _AppRuleDialog({required this.action});

  @override
  State<_AppRuleDialog> createState() => _AppRuleDialogState();
}

class _AppRuleDialogState extends State<_AppRuleDialog> {
  final _search = TextEditingController();
  final _manual = TextEditingController();
  final _selected = <String>{};
  late SmartRuleAction _action = widget.action;
  List<InstalledApp>? _apps;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final apps = await InstalledApps.list();
      if (mounted) setState(() => _apps = apps);
    } catch (error) {
      if (mounted) {
        setState(() {
          _apps = const [];
          _error = '$error';
        });
      }
    }
  }

  Future<void> _browse() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['exe'],
      );
      final path = file?.path;
      if (path == null || !mounted) return;
      setState(() {
        _selected.add(path);
        final apps = _apps ?? const <InstalledApp>[];
        if (!apps.any((app) => app.path.toLowerCase() == path.toLowerCase())) {
          _apps = [
            InstalledApp(name: SmartCustomRule.processName(path), path: path),
            ...apps,
          ];
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  void _submit() {
    final values = <String>{
      ..._selected,
      for (final part in _manual.text.split(RegExp(r'[\n,;]+')))
        if (part.trim().isNotEmpty) part.trim(),
    };
    if (values.isEmpty) {
      setState(
        () => _error = smartText(
          context,
          'Select at least one app.',
          'حداقل یک برنامه انتخاب کنید.',
        ),
      );
      return;
    }
    Navigator.pop(context, [
      for (final value in values)
        SmartCustomRule(
          type: SmartRuleType.process,
          value: value,
          action: _action,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final apps = (_apps ?? const <InstalledApp>[])
        .where(
          (app) =>
              query.isEmpty ||
              app.name.toLowerCase().contains(query) ||
              app.path.toLowerCase().contains(query),
        )
        .toList();
    return AlertDialog(
      title: Text(smartText(context, 'Add apps', 'افزودن برنامه')),
      content: SizedBox(
        width: 560,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(LucideIcons.search, size: 16),
                      hintText: smartText(
                        context,
                        'Search apps',
                        'جستجوی برنامه',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _browse,
                  icon: const Icon(LucideIcons.folder, size: 16),
                  label: Text(
                    smartText(context, 'Browse .exe', 'انتخاب فایل exe'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _apps == null
                  ? const Center(child: CircularProgressIndicator())
                  : apps.isEmpty
                  ? Center(
                      child: Text(
                        smartText(
                          context,
                          'No apps found.',
                          'برنامه‌ای پیدا نشد.',
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: apps.length,
                      itemBuilder: (context, index) {
                        final app = apps[index];
                        return CheckboxListTile(
                          dense: true,
                          value: _selected.contains(app.path),
                          onChanged: (value) => setState(() {
                            if (value == true) {
                              _selected.add(app.path);
                            } else {
                              _selected.remove(app.path);
                            }
                          }),
                          title: Text(
                            app.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            app.path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _manual,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                labelText: smartText(
                  context,
                  'Or type process names (chrome.exe, Telegram.exe)',
                  'یا نام پردازش را بنویسید (chrome.exe, Telegram.exe)',
                ),
              ),
            ),
            const SizedBox(height: 10),
            _ActionPicker(
              value: _action,
              onChanged: (value) => setState(() => _action = value),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(smartText(context, 'Cancel', 'انصراف')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(
            '${smartText(context, 'Add', 'افزودن')}${_selected.isEmpty ? '' : ' (${_selected.length})'}',
          ),
        ),
      ],
    );
  }
}
