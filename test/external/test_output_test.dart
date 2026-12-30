import 'dart:convert';

import 'package:dart_ratchet/src/external/root_paths.dart';
import 'package:dart_ratchet/src/external/test_output.dart';
import 'package:dart_ratchet/src/model/failure.dart';
import 'package:test/test.dart';

TestResult _parse(
  List<Map<String, Object?>> events, {
  bool success = true,
  List<Map<String, Object?>> after = const [],
}) => parseTestOutput(
  [
    ...events,
    {'type': 'done', 'success': success},
    ...after,
  ].map(jsonEncode).join('\n'),
  RootPaths('/work/app'),
);

Matcher _unreadable(String message) => throwsA(
  isA<RatchetException>().having((e) => e.message, 'message', message),
);

Map<String, Object?> _start({Map<String, Object?> test = const {}}) => {
  'type': 'testStart',
  'test': {'id': 1, 'name': 't', 'suiteID': 0, ...test},
};

Map<String, Object?> _error(String message) => {
  'type': 'error',
  'testID': 1,
  'error': message,
};

Map<String, Object?> _done(
  String result, {
  bool hidden = false,
  bool retried = false,
}) => {
  'type': 'testDone',
  'testID': 1,
  'result': result,
  'hidden': hidden,
  'skipped': false,
  'retried': retried,
};

void main() {
  test('ignores earlier errors if a retry succeeds', () {
    final result = _parse([
      _start(),
      _error('first'),
      _done('success', retried: true),
    ]);
    expect(result.passed, isTrue);
    expect(result.succeeded, 1);
  });

  test('shows the error from the last attempt if the retries fail too', () {
    final result = _parse([
      _start(),
      _error('first'),
      _error('second'),
      _done('error', retried: true),
    ]);
    expect(result.failures.single.message, 'second');
  });

  test('an error after the end is a failure, even for a hidden test', () {
    final result = _parse([
      _start(),
      _done('success', hidden: true),
      _error('late'),
    ]);
    expect(result.passed, isFalse);
    expect(result.failures.single.message, 'late');
    expect(result.succeeded, 0);
  });

  test('an unknown result is a failure, and an unknown type is skipped', () {
    final result = _parse([
      {'type': 'future'},
      _start(),
      _done('timeout'),
    ]);
    expect(result.failures, hasLength(1));
  });

  test('rejects malformed records', () {
    final done = _done('success');
    expect(
      () => _parse([_start(), done], after: [_error('late')]),
      _unreadable('there are events after done'),
    );
    expect(
      () => _parse([_start(), _done('failure'), done]),
      _unreadable('test 1 finished twice'),
    );
    expect(
      () => _parse([_start(), _done('failure'), _start(), done]),
      _unreadable('test 1 started twice'),
    );
    expect(
      () => _parse([_start()]),
      _unreadable('the run succeeded, but some tests never finished'),
    );
  });

  test('reads a run with unfinished tests from --fail-fast as a failure', () {
    final result = _parse([
      _start(),
      _done('failure'),
      _start(test: {'id': 2}),
    ], success: false);
    expect(result.passed, isFalse);
    expect(result.failures, hasLength(1));
    expect(result.succeeded, 0);
  });

  test('leaves no absolute paths in test names and errors', () {
    final result = _parse([
      _start(test: {'name': 'loading /home/runner/x/a_test.dart'}),
      _error("Cannot open file, path = '/var/folders/a b/T/x.json'"),
      _done('error'),
    ]);
    final problem = result.failures.single;
    expect(problem.title, 'loading a_test.dart');
    expect(problem.message, "Cannot open file, path = 'x.json'");
  });

  test('a test created by a helper points to the line of the caller', () {
    final result = _parse([
      _start(
        test: {
          'url': 'package:helper/helper.dart',
          'line': 9,
          'root_url': 'file:///work/app/test/a_test.dart',
          'root_line': 3,
        },
      ),
      _done('failure'),
    ]);
    final problem = result.failures.single;
    expect((problem.file, problem.line), ('test/a_test.dart', 3));
  });
}
