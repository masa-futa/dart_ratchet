import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/metrics/registry.dart';
import '../analysis/project_analyzer.dart';
import '../config/config.dart';
import '../evaluate/evaluate.dart';
import '../model/failure.dart';
import '../model/report.dart';
import '../render/text.dart';
import 'root.dart';
import 'runner.dart';

final class CheckCommand extends Command<int> {
  CheckCommand({required this.out, required this.cwd}) {
    argParser
      ..addOption('root', help: '相対パスの起点。省くと設定ファイルのある祖先を使う。')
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
    final root = resolveRoot(cwd: cwd, explicit: args.option('root'));
    final config = Config.recommended([
      for (final metric in allMetrics) metric.descriptor,
    ]);
    final result = analyzeProject(
      root: root,
      paths: _paths(args.rest, root),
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

  List<String> _paths(List<String> rest, String root) {
    if (rest.isNotEmpty) {
      return [for (final path in rest) p.normalize(p.join(cwd, path))];
    }
    final defaults = [
      for (final name in ['lib', 'bin'])
        if (Directory(p.join(root, name)).existsSync()) p.join(root, name),
    ];
    if (defaults.isEmpty) {
      throw const RatchetException('lib と bin がありません。計測するパスを指定してください');
    }
    return defaults;
  }
}
