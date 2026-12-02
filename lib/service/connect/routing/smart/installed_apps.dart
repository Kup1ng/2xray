import 'dart:convert';
import 'dart:io';

/// 2xray: one Windows program that a Smart app rule can match.
final class InstalledApp {
  final String name;
  final String path;

  const InstalledApp({required this.name, required this.path});

  String get fileName {
    final parts = path.replaceAll('\\', '/').split('/');
    return parts.isEmpty ? path : parts.last;
  }
}

/// Lists Start menu programs, desktop shortcuts and running processes.
abstract final class InstalledApps {
  static const _script = r'''
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$shell = New-Object -ComObject WScript.Shell
$found = @{}
function Add-App([string]$name, [string]$path) {
  if (-not $path) { return }
  if (-not $path.ToLower().EndsWith('.exe')) { return }
  $key = $path.ToLower()
  if ($found.ContainsKey($key)) { return }
  if (-not (Test-Path -LiteralPath $path)) { return }
  $found[$key] = [pscustomobject]@{ name = $name; path = $path }
}
$dirs = @(
  "$env:ProgramData\Microsoft\Windows\Start Menu\Programs",
  "$env:APPDATA\Microsoft\Windows\Start Menu\Programs",
  [Environment]::GetFolderPath('Desktop'),
  [Environment]::GetFolderPath('CommonDesktopDirectory')
)
foreach ($dir in $dirs) {
  if (-not $dir) { continue }
  Get-ChildItem -LiteralPath $dir -Recurse -Filter *.lnk | ForEach-Object {
    $target = $shell.CreateShortcut($_.FullName).TargetPath
    Add-App $_.BaseName $target
  }
}
Get-Process | Where-Object { $_.Path } | ForEach-Object {
  $title = $_.Product
  if (-not $title) { $title = $_.ProcessName }
  Add-App $title $_.Path
}
ConvertTo-Json -InputObject @($found.Values | Sort-Object name) -Compress
''';

  static Future<List<InstalledApp>> list() async {
    if (!Platform.isWindows) return const [];
    final result = await Process.run(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        _script,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(const Duration(seconds: 45));
    final text = '${result.stdout}'.trim();
    if (text.isEmpty) return const [];
    final decoded = jsonDecode(text);
    final items = decoded is List ? decoded : [decoded];
    final apps = <InstalledApp>[];
    final seen = <String>{};
    for (final item in items) {
      if (item is! Map) continue;
      final path = '${item['path'] ?? ''}'.trim();
      if (path.isEmpty || !seen.add(path.toLowerCase())) continue;
      final name = '${item['name'] ?? ''}'.trim();
      apps.add(InstalledApp(name: name.isEmpty ? path : name, path: path));
    }
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return apps;
  }
}
