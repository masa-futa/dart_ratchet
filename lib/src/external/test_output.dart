import 'dart:convert';

import '../model/failure.dart';
import 'problem.dart';
import 'root_paths.dart';

/// The result of `dart test --file-reporter json:<file>`.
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

  /// The verdict of the tool itself (`done.success`).
  final bool success;

  bool get isEmpty => succeeded + skipped + failures.length == 0;

  /// If nothing ran, this is not a pass, even if the tool reports success.
  bool get passed => success && failures.isEmpty && !isEmpty;
}

/// For the format, see
/// https://github.com/dart-lang/test/blob/master/pkgs/test/doc/json_reporter.md.
///
/// Throws a [RatchetException] if the output ends midway.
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
    if (_isDone) throw const RatchetException('there are events after done');
    // Skip unknown types. The format's compatibility promise allows new ones.
    switch (event['type']) {
      case 'suite':
        final suite = event['suite']! as Map<String, Object?>;
        _suites[suite['id']! as int] = suite['path'] as String? ?? '';
      case 'testStart':
        final test = event['test']! as Map<String, Object?>;
        final id = test['id']! as int;
        if (_tests.containsKey(id)) {
          throw RatchetException('test $id started twice');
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
      (throw const RatchetException(
        'there is a result for a test that never started',
      ));

  TestResult finish() {
    final success = _success;
    if (success == null) {
      throw const RatchetException('the test run ended midway');
    }
    final tests = _tests.values;
    // Stopping early with `--fail-fast` leaves tests unfinished, but then the
    // run has failed.
    if (success && tests.any((t) => t.done == null)) {
      throw const RatchetException(
        'the run succeeded, but some tests never finished',
      );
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

  /// If a helper function called `test()`, points to the test file that called
  /// the helper.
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

  /// An error after the test is done is a failure. One before that may still be
  /// followed by a successful retry.
  void addError(String error) {
    if (done == null) {
      _errors.add(error);
    } else {
      _lateError ??= error;
    }
  }

  /// `testDone` comes only once, after the last retry.
  void finish(Map<String, Object?> event) {
    if (done != null) {
      throw RatchetException('test ${json['id']} finished twice');
    }
    done = event;
  }

  bool get _succeeded => done?['result'] == 'success';

  bool get failed => done != null && (!_succeeded || _lateError != null);

  bool get isCounted => done != null && !failed && done!['hidden'] != true;

  bool get isSkipped => done!['skipped'] == true;

  /// With retries, the error from the last attempt.
  String get message {
    if (_succeeded || _errors.isEmpty) return _lateError ?? '';
    return done!['retried'] == true ? _errors.last : _errors.first;
  }
}
