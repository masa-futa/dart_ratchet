import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/project_analyzer.dart';
import '../baseline/baseline.dart';
import '../baseline/progress.dart';
import '../baseline/reference.dart';
import 'project_options.dart';
import 'root.dart';
import 'runner.dart';

/// 一部だけを測ると残りの基準が消えるため、パスと指標の絞り込みは受け取らない。
final class BaselineCommand extends Command<int> {
  BaselineCommand({required this.out, required this.cwd}) {
    addProjectOptions(argParser);
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'baseline';

  @override
  String get description => '今の違反を $baselineFileName に記録し、以後は悪化だけを失敗にします。';

  @override
  String get invocation => 'dart_ratchet baseline';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.rest.isNotEmpty) {
      usageException('baseline はパスを受け取りません。範囲は設定の paths で決めてください');
    }
    final project = Project.load(args, cwd: cwd);
    final result = analyzeProject(
      root: project.root,
      paths: project.defaultPaths(),
      config: project.config,
    );
    final baseline = Baseline.of(project.config, result.measurements);
    final file = File(p.join(project.root, baselineFileName));
    final before = file.existsSync()
        ? Baseline.parse(
            file.readAsStringSync(),
            name: baselineFileName,
          ).reference
        : const Reference(metrics: {}, values: {});
    final change = compareProgress(
      before,
      currentState(project.root, project.config, result),
      next: baseline.reference,
    );
    file.writeAsStringSync(baseline.encode());
    out.writeln(
      '$baselineFileName に ${baseline.reference.values.length}件を記録しました'
      '(追加・緩和 ${change.loosened}件、改善・解消 ${change.improved}件、'
      '対象外になったもの ${change.dropped}件)',
    );
    return ExitCodes.passed;
  }
}
