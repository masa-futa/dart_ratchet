import 'dart:io';

import 'package:dart_ratchet/src/cli/runner.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runCli(arguments, out: stdout, err: stderr);
}
