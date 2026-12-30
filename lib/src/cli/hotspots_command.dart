import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/metrics/cyclomatic_complexity.dart';
import '../analysis/project_analyzer.dart';
import '../git/history.dart';
import '../model/hotspots.dart';
import '../model/measurement.dart';
import '../render/hotspots_text.dart';
import '../render/printable.dart';
import 'project_options.dart';
import 'runner.dart';

/// 調べるための表示なので、結果にかかわらず合格の終了コードを返す。
final class HotspotsCommand extends Command<int> {
  HotspotsCommand({required this.out, required this.err, required this.cwd}) {
    addProjectOptions(argParser);
    argParser
      ..addOption('top', defaultsTo: '10', help: '表示する件数。')
      ..addOption(
        'since',
        valueHelp: 'YYYY-MM-DD',
        help: 'この日(UTC)以降のコミットだけを数える。省くと全履歴。',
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
  final StringSink err;
  final String cwd;

  @override
  String get name => 'hotspots';

  @override
  String get description => 'よく変わり、複雑なファイルの上位を表示します。';

  @override
  String get invocation => 'dart_ratchet hotspots';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.rest.isNotEmpty) {
      usageException('hotspots はパスを受け取りません。範囲は設定の paths で決めてください');
    }
    final top = _parseTop(args.option('top')!);
    final since = _parseSince(args.option('since'));
    final project = Project.load(args, cwd: cwd);
    final history = readHistory(project.root, since: since);
    if (history.isShallow) {
      err.writeln(
        '注意: 浅い clone のため、履歴の一部しか見ていません。'
        '`git fetch --unshallow` で全履歴を取得できます',
      );
    }
    final result = _measure(project);
    _noteUntracked(result.files, history.tracked);
    final report = HotspotsReport(
      files: result.files.length,
      excludedFiles: result.excludedFiles,
      isShallow: history.isShallow,
      since: since,
      hotspots: rankHotspots(
        complexities: _sumByFile(result.measurements),
        changes: history.changes,
        top: top,
      ),
    );
    _write(
      args.option('format') == 'json'
          ? report.encode()
          : renderHotspots(report),
    );
    return ExitCodes.passed;
  }

  /// 記録と名前が違うファイル(濁点の表し方、大文字と小文字)も、黙って消さない。
  void _noteUntracked(List<String> files, Set<String> tracked) {
    final missing = files.where((file) => !tracked.contains(file)).toList();
    if (missing.isEmpty) return;
    final rest = missing.length > 3 ? ' ほか${missing.length - 3}件' : '';
    err.writeln(
      '注意: Git の記録に同じ名前がないため、数えていないファイルがあります: '
      '${missing.take(3).map(printable).join(', ')}$rest',
    );
  }

  int _parseTop(String value) {
    final top = int.tryParse(value);
    if (top == null || top < 1) usageException('--top は1以上の整数で指定してください');
    return top;
  }

  /// git は読めない日付や 1970〜2099 年の外を、断らずに現在時刻から補う。
  String? _parseSince(String? value) {
    if (value == null) return null;
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)
        ? DateTime.tryParse('${value}T00:00:00Z')
        : null;
    // 2月30日などは、DateTime が翌月に繰り越す。
    if (date == null || !date.toIso8601String().startsWith(value)) {
      usageException('--since は YYYY-MM-DD で指定してください');
    }
    if (date.year < 1970 || date.year > 2099) {
      usageException('--since は 1970 年から 2099 年までで指定してください');
    }
    return value;
  }

  void _write(String text) {
    if (argResults!.option('output') case final output?) {
      File(p.join(cwd, output)).writeAsStringSync(text);
    } else {
      out.write(text);
    }
  }
}

/// 複雑度だけを、設定で無効でも、除外コメントがあっても測る。
AnalysisResult _measure(Project project) => analyzeProject(
  root: project.root,
  paths: project.defaultPaths(),
  config: project.config.withEnabled(
    (m) => m.descriptor.id == const CyclomaticComplexity().descriptor.id,
  ),
  useSuppressions: false,
);

Map<String, int> _sumByFile(List<Measurement> measurements) {
  final sums = <String, int>{};
  for (final m in measurements) {
    sums[m.file] = (sums[m.file] ?? 0) + m.value;
  }
  return sums;
}
