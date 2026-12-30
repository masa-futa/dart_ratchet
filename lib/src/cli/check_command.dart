import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/project_analyzer.dart';
import '../baseline/baseline.dart';
import '../baseline/reference.dart';
import '../config/config.dart';
import '../evaluate/evaluate.dart';
import '../model/failure.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import '../model/report.dart';
import '../render/text.dart';
import 'project_options.dart';
import 'root.dart';
import 'runner.dart';

final class CheckCommand extends Command<int> {
  CheckCommand({required this.out, required this.cwd}) {
    addProjectOptions(argParser);
    addMetricOptions(argParser);
    argParser
      ..addOption('baseline', help: '基準のファイル。省くとルートの $baselineFileName。')
      ..addFlag('no-baseline', negatable: false, help: '基準のファイルを使わない。')
      ..addOption(
        'base-report',
        help: '分岐元の check の JSON。「変更前」に使い、基準のファイルがなければ判定にも使う。',
      )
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
    final baseline = _readBaseline(project.root);
    final before = _readBaseReport();
    final result = analyzeProject(
      root: project.root,
      paths: args.rest.isEmpty
          ? project.defaultPaths()
          : [for (final path in args.rest) p.normalize(p.join(cwd, path))],
      config: config,
    );
    final measurements = _withBefore(result.measurements, config, before);
    final report = Report(
      files: result.files.length,
      excludedFiles: result.excludedFiles,
      suppressed: result.suppressed,
      metrics: [for (final m in config.metrics) m.info],
      suppressions: result.suppressions,
      findings: evaluate(
        config: config,
        measurements: measurements,
        baseline: baseline ?? before,
      ),
      measurements: measurements,
    );
    _write(
      args.option('format') == 'json'
          ? report.encode()
          : renderText(
              report,
              improved: baseline == null
                  ? 0
                  : _countImproved(baseline, config, result, project.root),
            ),
    );
    return report.passed ? ExitCodes.passed : ExitCodes.violation;
  }

  void _write(String text) {
    if (argResults!.option('output') case final output?) {
      File(p.join(cwd, output)).writeAsStringSync(text);
    } else {
      out.write(text);
    }
  }

  Reference? _readBaseline(String root) {
    final explicit = argResults!.option('baseline');
    if (argResults!.flag('no-baseline')) {
      if (explicit == null) return null;
      usageException('--baseline と --no-baseline は同時に使えません');
    }
    final file = File(
      explicit == null ? p.join(root, baselineFileName) : p.join(cwd, explicit),
    );
    if (!file.existsSync()) {
      if (explicit == null) return null;
      throw RatchetException('基準のファイル $explicit がありません');
    }
    return Baseline.parse(
      file.readAsStringSync(),
      name: explicit ?? baselineFileName,
    ).reference;
  }

  Reference? _readBaseReport() {
    final path = argResults!.option('base-report');
    if (path == null) return null;
    final file = File(p.join(cwd, path));
    if (!file.existsSync()) {
      throw RatchetException('分岐元の結果 $path がありません');
    }
    return Reference.fromReport(
      Report.parse(file.readAsStringSync(), name: path),
    );
  }
}

/// 「変更前」の値を入れる。出現を数える指標は、分岐元に記録がなければ 0。
List<Measurement> _withBefore(
  List<Measurement> measurements,
  Config config,
  Reference? before,
) {
  if (before == null) return measurements;
  final counted = {
    for (final m in config.metrics)
      if (m.descriptor.kind == MetricKind.increase &&
          before.metrics.contains(m.descriptor.id))
        m.descriptor.id,
  };
  return [
    for (final m in measurements)
      m.withBefore(before[m.key] ?? (counted.contains(m.metric) ? 0 : null)),
  ];
}

/// 基準より良くなった件数。今回測ったファイルか、消えたファイルだけを比べる。
int _countImproved(
  Reference baseline,
  Config config,
  AnalysisResult result,
  String root,
) {
  final enabled = {
    for (final m in config.metrics)
      if (m.enabled) m.descriptor.id,
  };
  final files = result.files.toSet();
  final values = {for (final m in result.measurements) m.key: m.value};
  return baseline.values.entries.where((entry) {
    final (metric, file, _) = entry.key;
    if (!enabled.contains(metric)) return false;
    if (!files.contains(file) && File(p.join(root, file)).existsSync()) {
      return false;
    }
    return (values[entry.key] ?? 0) < entry.value;
  }).length;
}
