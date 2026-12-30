import 'dart:convert';

import '../model/failure.dart';
import 'problem.dart';
import 'root_paths.dart';

/// `dart test --file-reporter json:<file>` の結果。
final class TestResult {
  const TestResult({
    required this.succeeded,
    required this.skipped,
    required this.failures,
    required this.success,
  });

  final int succeeded;
  final int skipped;
  final List<Problem> failures;

  /// ツール自身の判定(`done.success`)。
  final bool success;

  bool get isEmpty => succeeded + skipped + failures.length == 0;

  /// 1件も動かなかったときは、ツールが成功としても合格にしない。
  bool get passed => success && failures.isEmpty && !isEmpty;
}

/// 形式は https://github.com/dart-lang/test/blob/master/pkgs/test/doc/json_reporter.md 。
///
/// 途中で終わった出力は [RatchetException] にする。
TestResult parseTestOutput(String source, RootPaths paths) =>
    readFormat(() => _parse(source, paths));

TestResult _parse(String source, RootPaths paths) {
  final run = _Run(paths);
  for (final line in const LineSplitter().convert(source)) {
    if (line.trim().isNotEmpty) {
      run.add(jsonDecode(line) as Map<String, Object?>);
    }
  }
  return run.finish();
}

final class _Run {
  _Run(this.paths);

  final RootPaths paths;
  final _suites = <int, String>{};
  final _tests = <int, _Test>{};
  bool _isDone = false;
  bool? _success;

  void add(Map<String, Object?> event) {
    if (_isDone) throw const RatchetException('done の後に続きがあります');
    // 知らない type は、互換性の約束の範囲で増えるので読み飛ばす。
    switch (event['type']) {
      case 'suite':
        final suite = event['suite']! as Map<String, Object?>;
        _suites[suite['id']! as int] = suite['path'] as String? ?? '';
      case 'testStart':
        final test = event['test']! as Map<String, Object?>;
        final id = test['id']! as int;
        if (_tests.containsKey(id)) {
          throw RatchetException('テスト $id が2回始まっています');
        }
        _tests[id] = _Test(test);
      case 'error':
        _test(event).addError(event['error']! as String);
      case 'testDone':
        _test(event).finish(event);
      case 'done':
        _isDone = true;
        _success = event['success'] as bool?;
    }
  }

  _Test _test(Map<String, Object?> event) =>
      _tests[event['testID']! as int] ??
      (throw const RatchetException('始まっていないテストの結果があります'));

  TestResult finish() {
    final success = _success;
    if (success == null) {
      throw const RatchetException('テストが途中で終わっています');
    }
    final tests = _tests.values;
    // `--fail-fast` で打ち切ると、終わらないテストが残ったまま失敗になる。
    if (success && tests.any((t) => t.done == null)) {
      throw const RatchetException('成功なのに、終わっていないテストがあります');
    }
    return TestResult(
      succeeded: tests.where((t) => t.isCounted && !t.isSkipped).length,
      skipped: tests.where((t) => t.isCounted && t.isSkipped).length,
      failures: [
        for (final test in tests)
          if (test.failed) _problem(test),
      ]..sort(Problem.compare),
      success: success,
    );
  }

  Problem _problem(_Test test) {
    final (file, line) = _location(test.json);
    return Problem(
      title: paths.scrub(test.json['name']! as String),
      message: paths.scrub(test.message),
      file: file,
      line: line,
    );
  }

  /// `test()` を補助関数の中で呼んだときは、呼び出し元のテストファイルを指す。
  (String, int?) _location(Map<String, Object?> test) {
    for (final prefix in ['root_', '']) {
      final url = Uri.parse(test['${prefix}url'] as String? ?? '');
      if (url.isScheme('file')) {
        return (
          paths.relative(url.toFilePath()),
          test['${prefix}line'] as int?,
        );
      }
    }
    final suite = _suites[test['suiteID']] ?? '';
    return (suite.isEmpty ? '' : paths.relative(suite), null);
  }
}

final class _Test {
  _Test(this.json);

  final Map<String, Object?> json;
  final _errors = <String>[];
  String? _lateError;
  Map<String, Object?>? done;

  /// 終わった後のエラーは失敗。終わる前のものは、retry で成功することがある。
  void addError(String error) {
    if (done == null) {
      _errors.add(error);
    } else {
      _lateError ??= error;
    }
  }

  /// retry しても、`testDone` は最後の1回だけ。
  void finish(Map<String, Object?> event) {
    if (done != null) {
      throw RatchetException('テスト ${json['id']} が2回終わっています');
    }
    done = event;
  }

  bool get _succeeded => done?['result'] == 'success';

  bool get failed => done != null && (!_succeeded || _lateError != null);

  bool get isCounted => done != null && !failed && done!['hidden'] != true;

  bool get isSkipped => done!['skipped'] == true;

  /// retry したときは、最後の回のエラー。
  String get message {
    if (_succeeded || _errors.isEmpty) return _lateError ?? '';
    return done!['retried'] == true ? _errors.last : _errors.first;
  }
}
