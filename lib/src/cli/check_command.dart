import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/project_analyzer.dart';
import '../evaluate/evaluate.dart';
import '../model/report.dart';
import '../render/text.dart';
import 'project_options.dart';
import 'runner.dart';

final class CheckCommand extends Command<int> {
  CheckCommand({required this.out, required this.cwd}) {
    addProjectOptions(argParser);
    addMetricOptions(argParser);
    argParser
      ..addOption(
        'format',
        allowed: ['text', 'json'],
        defaultsTo: 'text',
        help: '出力の形式。',
      )
      ..addOption('output', abbr: 'o', help: '結果を書くファイル。省くと標準出力。');
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'check';

  @override
  String get description => 'コード品質を測り、違反があれば終了コード 1 を返します。';

  @override
  String get invocation => 'dart_ratchet check [paths]';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    final project = Project.load(args, cwd: cwd);
    final config = selectMetrics(project.config, args);
    final result = analyzeProject(
      root: project.root,
      paths: args.rest.isEmpty
          ? project.defaultPaths()
          : [for (final path in args.rest) p.normalize(p.join(cwd, path))],
      config: config,
    );
    final report = Report(
      files: result.files,
      excludedFiles: result.excludedFiles,
      suppressed: result.suppressed,
      metrics: [for (final m in config.metrics) m.info],
      suppressions: result.suppressions,
      findings: evaluate(config: config, measurements: result.measurements),
      measurements: result.measurements,
    );
    final text = args.option('format') == 'json'
        ? report.encode()
        : renderText(report);
    if (args.option('output') case final output?) {
      File(p.join(cwd, output)).writeAsStringSync(text);
    } else {
      out.write(text);
    }
    return report.passed ? ExitCodes.passed : ExitCodes.violation;
  }
}
