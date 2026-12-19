@TestOn('windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/core/ffi/base_ffi_api.dart';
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
      final uplink = (await NetworkInterface.list()).first.name;
      final directory = await Directory.systemTemp.createTemp('core_start');
      addTearDown(() => directory.delete(recursive: true));
      final config = p.join(directory.path, 'xray.json');
      final tun = createTunInbound(
        gateway: ['198.18.0.1/15', 'fc00::1/64'],
        dns: ['8.8.8.8'],
        // Documentation range: the host keeps its own default route.
        autoSystemRoutingTable: ['198.51.100.0/24'],
        autoOutboundsInterface: uplink,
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
          interfaceName: uplink,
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
}
