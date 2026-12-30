import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../external/analyze_output.dart';
import '../external/root_paths.dart';
import '../external/test_output.dart';
import '../model/failure.dart';
import '../model/report.dart';
import '../render/summary.dart';
import 'root.dart';
import 'runner.dart';

final class ReportCommand extends Command<int> {
  ReportCommand({required this.out, required this.cwd}) {
    argParser
      ..addOption('input', help: 'check --format json の結果。必須。')
      ..addOption('analyze', help: 'dart analyze --format=json の結果。')
      ..addOption('tests', help: 'dart test --file-reporter json:<file> の結果。')
      ..addOption('arch-tests', help: '依存ルールのテストの結果。形式は --tests と同じ。')
      ..addOption('root', help: '相対パスの起点。省くと設定ファイルのある祖先を使う。')
      ..addOption('id', help: '同じ PR に要約を複数出すときの区別(パッケージの場所など)。')
      ..addOption('output', abbr: 'o', help: '要約を書くファイル。省くと標準出力。')
      ..addOption('annotations', help: '差分の行へのコメントを JSON で書くファイル。');
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'report';

  @override
  String get description => '各チェックの結果を1つの Markdown にまとめ、失敗があれば終了コード 1 を返します。';

  @override
  String get invocation =>
      'dart_ratchet report --input <check の JSON> [arguments]';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.option('input') == null) usageException('--input を指定してください');
    if (args.rest.isNotEmpty) usageException('余分な引数です: ${args.rest.join(' ')}');

    final paths = RootPaths(
      resolveRoot(cwd: cwd, explicit: args.option('root')),
    );
    final failures = <String>[];
    final checks = _checks(paths, failures);
    _write(checks);
    // 読めない入力があっても、PR に古い要約を残さないよう、書いてから終わる。
    if (failures.isNotEmpty) throw RatchetException(failures.join(' / '));
    return checks.every((c) => c.passed)
        ? ExitCodes.passed
        : ExitCodes.violation;
  }

  List<SummaryCheck> _checks(RootPaths paths, List<String> failures) => [
    ?_read(
      'analyze',
      AnalyzeCheck.checkName,
      (source) => AnalyzeCheck(parseAnalyzeOutput(source, paths)),
      failures,
    ),
    ?_read(
      'tests',
      TestCheck.checkName,
      (source) => TestCheck(parseTestOutput(source, paths)),
      failures,
    ),
    ?_read(
      'arch-tests',
      ArchTestCheck.checkName,
      (source) => ArchTestCheck(parseTestOutput(source, paths)),
      failures,
    ),
    ?_read(
      'input',
      MetricsCheck.checkName,
      (source) => MetricsCheck(Report.parse(source, name: 'check の結果')),
      failures,
    ),
  ];

  /// 渡されなければ `null`。読めなければ、理由を [failures] に足す。
  SummaryCheck? _read(
    String option,
    String name,
    SummaryCheck Function(String source) parse,
    List<String> failures,
  ) {
    final path = argResults!.option(option);
    if (path == null) return null;
    try {
      return parse(File(p.join(cwd, path)).readAsStringSync());
    } on RatchetException catch (e) {
      failures.add('--$option $path: ${e.message}');
    } on FileSystemException catch (e) {
      failures.add('--$option $path: ${e.message}');
    }
    return UnreadableCheck(name);
  }

  void _write(List<SummaryCheck> checks) {
    final args = argResults!;
    final summary = renderSummary(checks, id: args.option('id') ?? '');
    if (args.option('output') case final output?) {
      File(p.join(cwd, output)).writeAsStringSync(summary);
    } else {
      out.write(summary);
    }
    if (args.option('annotations') case final annotations?) {
      final items = [
        for (final c in checks.whereType<MetricsCheck>())
          ...renderAnnotations(c.report, id: args.option('id') ?? ''),
      ];
      File(p.join(cwd, annotations)).writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(items)}\n',
      );
    }
  }
}
