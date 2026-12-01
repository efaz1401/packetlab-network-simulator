import 'dart:io';

Future<void> main() async {
  final root = Directory.current.path;
  final dartPackages = [
    'packages${Platform.pathSeparator}sim_core',
    'packages${Platform.pathSeparator}cli_framework',
    'packages${Platform.pathSeparator}vendor_cisco',
  ];

  for (final rel in dartPackages) {
    final dir = Directory('$root${Platform.pathSeparator}$rel');
    if (File('${dir.path}${Platform.pathSeparator}pubspec.yaml').existsSync()) {
      stdout.writeln('==> Checking $rel');
      await _run('dart', ['analyze'], dir.path);
      await _run('dart', ['test'], dir.path);
    }
  }

  final appDir = Directory('$root${Platform.pathSeparator}apps${Platform.pathSeparator}android_packet_tracer');
  if (File('${appDir.path}${Platform.pathSeparator}pubspec.yaml').existsSync()) {
    stdout.writeln('==> Checking apps/android_packet_tracer');
    await _run('flutter', ['analyze'], appDir.path);
    await _run('flutter', ['test'], appDir.path);
  }

  stdout.writeln('==> ALL CHECKS PASSED');
}

Future<void> _run(String exe, List<String> args, String workingDir) async {
  final res = await Process.run(exe, args, workingDirectory: workingDir, runInShell: true);
  if ((res.stdout as String).isNotEmpty) stdout.write(res.stdout);
  if ((res.stderr as String).isNotEmpty) stderr.write(res.stderr);
  if (res.exitCode != 0) {
    exit(res.exitCode);
  }
}
