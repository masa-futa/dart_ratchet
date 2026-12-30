import 'dart:io';

import 'package:args/command_runner.dart';

import '../model/failure.dart';
import '../render/printable.dart';
import '../version.dart';
import 'baseline_command.dart';
import 'check_command.dart';
import 'cycles_command.dart';
import 'hotspots_command.dart';
import 'modules_command.dart';
import 'report_command.dart';

/// Exit codes.
abstract final class ExitCodes {
  static const passed = 0;
  static const violation = 1;
  static const failure = 2;
}

/// Runs the CLI and returns the exit code.
Future<int> runCli(
  List<String> arguments, {
  required StringSink out,
  required StringSink err,
  String? workingDirectory,
}) async {
  final cwd = workingDirectory ?? Directory.current.path;
  final runner = _Runner(out)
    ..addCommand(CheckCommand(out: out, cwd: cwd))
    ..addCommand(BaselineCommand(out: out, cwd: cwd))
    ..addCommand(HotspotsCommand(out: out, err: err, cwd: cwd))
    ..addCommand(ModulesCommand(out: out, cwd: cwd))
    ..addCommand(CyclesCommand(out: out, cwd: cwd))
    ..addCommand(ReportCommand(out: out, cwd: cwd));
  try {
    return await runner.run(arguments) ?? ExitCodes.passed;
  } on UsageException catch (e) {
    err.writeln(e);
  } on RatchetException catch (e) {
    err.writeln('Error: ${printable(e.message)}');
  } on FileSystemException catch (e) {
    err.writeln('Error: ${printable('${e.path ?? ''}: ${e.message}')}');
  } catch (e, stackTrace) {
    // Keep unexpected crashes distinct from "violations found".
    err.writeln('Internal error: $e\n$stackTrace');
  }
  return ExitCodes.failure;
}

final class _Runner extends CommandRunner<int> {
  _Runner(this.out)
    : super(
        'dart_ratchet',
        'Measures Dart and Flutter code quality and fails only on regressions.',
      ) {
    argParser.addFlag('version', negatable: false, help: 'Print the version.');
  }

  final StringSink out;

  @override
  void printUsage() => out.writeln(usage);

  @override
  Future<int?> run(Iterable<String> args) async {
    final results = parse(args);
    if (results.flag('version')) {
      out.writeln('dart_ratchet $packageVersion');
      return ExitCodes.passed;
    }
    return runCommand(results);
  }
}
