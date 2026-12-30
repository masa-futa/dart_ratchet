import 'package:args/command_runner.dart';

import '../model/cycles.dart';
import '../render/cycles_text.dart';
import 'output_options.dart';
import 'project_options.dart';
import 'runner.dart';
import 'structures.dart';

/// Only shows information, so it exits with the passed code whatever it finds.
final class CyclesCommand extends Command<int> {
  CyclesCommand({required this.out, required this.cwd}) {
    addProjectOptions(argParser);
    addTopOption(argParser, things: 'cycles');
    addOutputOptions(argParser);
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'cycles';

  @override
  String get description =>
      'Show the files that depend on each other in a circle, and why.';

  @override
  String get invocation => 'dart_ratchet cycles';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.rest.isNotEmpty) {
      usageException(
        'cycles takes no paths. Set the scope with "paths" in the config.',
      );
    }
    final top = parseTop();
    final project = Project.load(args, cwd: cwd);
    final (:result, :files, :findPackage) = readStructures(project);
    final cycles = findCycles(collectUses(files, findPackage: findPackage));
    final report = CyclesReport(
      files: result.files.length,
      excludedFiles: result.excludedFiles,
      cycleCount: cycles.length,
      cycles: cycles.take(top).toList(),
    );
    writeResult(
      text: () => renderCycles(report),
      json: report.encode,
      out: out,
      cwd: cwd,
    );
    return ExitCodes.passed;
  }
}
