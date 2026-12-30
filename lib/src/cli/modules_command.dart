import 'package:args/command_runner.dart';

import '../analysis/packages.dart';
import '../analysis/project_analyzer.dart';
import '../analysis/structure.dart';
import '../model/file_structure.dart';
import '../model/modules.dart';
import '../render/modules_text.dart';
import 'output_options.dart';
import 'project_options.dart';
import 'runner.dart';

/// Only shows information, so it exits with the passed code whatever it finds.
final class ModulesCommand extends Command<int> {
  ModulesCommand({required this.out, required this.cwd}) {
    addProjectOptions(argParser);
    addTopOption(argParser, things: 'modules');
    addOutputOptions(argParser);
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'modules';

  @override
  String get description =>
      'Show the directories that many files use and that depend on many files.';

  @override
  String get invocation => 'dart_ratchet modules';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.rest.isNotEmpty) {
      usageException(
        'modules takes no paths. Set the scope with "paths" in the config.',
      );
    }
    final top = parseTop();
    final project = Project.load(args, cwd: cwd);
    final files = <FileStructure>[];
    final result = analyzeProject(
      root: project.root,
      paths: project.defaultPaths(),
      config: project.config.withEnabled((_) => false),
      useSuppressions: false,
      onSource: (source) => files.add(readStructure(source)),
    );
    final packages = Packages(project.root, result.files);
    final (:modules, :reExportOnly) = collectModules(
      files,
      findPackage: packages.find,
    );
    final report = ModulesReport(
      files: result.files.length,
      excludedFiles: result.excludedFiles,
      moduleCount: modules.length,
      reExportOnly: reExportOnly,
      modules: modules.take(top).toList(),
    );
    writeResult(
      text: () => renderModules(report),
      json: report.encode,
      out: out,
      cwd: cwd,
    );
    return ExitCodes.passed;
  }
}
