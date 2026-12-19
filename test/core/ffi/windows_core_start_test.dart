@TestOn('windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/core/ffi/base_ffi_api.dart';
import 'package:onexray/core/ffi/windows/core_process.dart';
import 'package:onexray/core/ffi/windows/split_tunnel.dart';
import 'package:onexray/service/shared/xray/runtime_inbounds.dart';
import 'package:path/path.dart' as p;

/// Runs the packaged Core as the app does, so a Core revision that no longer
/// accepts the app's arguments or TUN settings cannot be shipped.
///
/// Needs administrator rights and changes the network, so it only runs where
/// `WINDOWS_CORE` names the Core to start (the Windows build job).
void main() {
  final core = Platform.environment['WINDOWS_CORE'];

  test(
    'the packaged Core accepts the app arguments and opens the TUN',
    () async {
      final directory = await Directory.systemTemp.createTemp('core_start');
      addTearDown(() => directory.delete(recursive: true));
      final config = p.join(directory.path, 'xray.json');
      final tun = createTunInbound(
        gateway: ['198.18.0.1/15', 'fc00::1/64'],
        dns: ['8.8.8.8'],
        // Documentation range: the host keeps its own default route.
        autoSystemRoutingTable: ['198.51.100.0/24'],
        autoOutboundsInterface: 'auto',
        autoSystemWfpBlockLeak: ['dns'],
      );
      await File(config).writeAsString(
        jsonEncode({
          'inbounds': [tun],
          'outbounds': [
            {'protocol': 'freedom'},
          ],
        }),
      );
      final errorFile = desktopCoreErrorFile(config);
      await errorFile.writeAsString('');

      final process = await Process.start(
        core!,
        desktopCoreRunArguments(
          setDns: false,
          dns: '8.8.8.8',
          configPath: config,
          errorFile: errorFile.path,
        ),
        workingDirectory: p.dirname(core),
      );
      int? exitCode;
      final exited = process.exitCode.then((code) => exitCode = code);
      addTearDown(() async {
        process.kill();
        await exited;
      });
      final output = StringBuffer();
      process.stdout.transform(utf8.decoder).listen(output.write);
      process.stderr.transform(utf8.decoder).listen(output.write);

      var opened = false;
      final waiting = Stopwatch()..start();
      while (!opened && exitCode == null && waiting.elapsed.inSeconds < 20) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        opened = (await NetworkInterface.list())
            .any((interface) => interface.name == '2xrayTun');
      }
      await Future<void>.delayed(const Duration(seconds: 2));

      expect(exitCode, isNull, reason: 'Core exited: $output');
      expect(opened, isTrue, reason: 'No 2xrayTun adapter: $output');
      expect(await errorFile.readAsString(), isEmpty);
    },
    skip: core == null ? 'WINDOWS_CORE is not set' : false,
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test(
    'a split tunnel stays behind the physical adapter and answers DNS fast',
    () async {
      final directory = await Directory.systemTemp.createTemp('split_tunnel');
      addTearDown(() => directory.delete(recursive: true));
      final config = p.join(directory.path, 'xray.json');
      final tun = createTunInbound(
        gateway: ['198.18.0.1/15', 'fc00::1/64'],
        dns: ['8.8.8.8'],
        autoSystemRoutingTable: ['198.19.0.0/16', '8.8.8.8/32'],
        autoOutboundsInterface: 'auto',
        autoSystemWfpBlockLeak: ['dns'],
      );
      final text = jsonEncode({
        'dns': {
          'servers': [
            {
              'address': 'fakedns',
              'domains': ['domain:split.test'],
              'skipFallback': true,
            },
            {'address': 'tcp://8.8.8.8', 'tag': 'direct-dns'},
          ],
          'queryStrategy': 'UseIPv4',
        },
        'fakedns': [
          {'ipPool': '198.19.0.0/16', 'poolSize': 1024},
        ],
        'inbounds': [tun],
        'outbounds': [
          {'protocol': 'freedom', 'tag': 'direct'},
          {'protocol': 'dns', 'tag': 'dns-out'},
        ],
        'routing': {
          'rules': [
            {
              'inboundTag': ['direct-dns'],
              'outboundTag': 'direct',
            },
            {
              'inboundTag': ['tunIn'],
              'port': '53',
              'outboundTag': 'dns-out',
            },
          ],
        },
      });
      await File(config).writeAsString(text);
      final errorFile = desktopCoreErrorFile(config);
      await errorFile.writeAsString('');

      final pid = await WindowsCoreProcess().startSplitTunnel(
        p.join(p.dirname(core!), '2xray.exe'),
        WindowsSplitTunnel.fromConfig(text)!,
        desktopCoreRunArguments(
          setDns: false,
          dns: '',
          configPath: config,
          errorFile: errorFile.path,
        ),
      );
      addTearDown(WindowsCoreProcess().stopAll);
      expect(pid, isPositive);
      await Future<void>.delayed(const Duration(seconds: 8));
      expect(await errorFile.readAsString(), isEmpty);

      expect(
        await _powershell(
          '(Get-NetIPInterface -InterfaceAlias 2xrayTun '
          '-AddressFamily IPv4).InterfaceMetric',
        ),
        '500',
      );
      for (final (host, fake) in [
        ('a.split.test', true),
        ('example.com', false),
        ('b.split.test', true),
        ('example.org', false),
      ]) {
        final watch = Stopwatch()..start();
        final found = await InternetAddress.lookup(
          host,
          type: InternetAddressType.IPv4,
        );
        printOnFailure('$host $found ${watch.elapsedMilliseconds} ms');
        expect(found.first.address.startsWith('198.19.'), fake);
        expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
      }

      await WindowsCoreProcess().stopAll();
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(
        await _powershell('@(Get-DnsClientNrptRule).Count'),
        '0',
        reason: 'The DNS rule must not outlive the Core',
      );
      expect(await InternetAddress.lookup('example.net'), isNotEmpty);
    },
    skip: core == null ? 'WINDOWS_CORE is not set' : false,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}

Future<String> _powershell(String command) async {
  final result = await Process.run('powershell.exe', [
    '-NoProfile',
    '-Command',
    command,
  ]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return '${result.stdout}'.trim();
}
