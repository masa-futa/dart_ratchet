import 'dart:convert';

import 'package:dart_ratchet/src/external/root_paths.dart';
import 'package:dart_ratchet/src/external/test_output.dart';
import 'package:test/test.dart';

TestResult _parse(List<Map<String, Object?>> events) => parseTestOutput(
  [
    ...events,
    {'type': 'done', 'success': true},
  ].map(jsonEncode).join('\n'),
  RootPaths('/work/app'),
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
  test('retry で成功したら、途中のエラーは数えない', () {
    final result = _parse([
      _start(),
      _error('1回目'),
      _done('success', retried: true),
    ]);
    expect(result.passed, isTrue);
    expect(result.succeeded, 1);
  });

  test('retry しても失敗したら、最後の回のエラーを出す', () {
    final result = _parse([
      _start(),
      _error('1回目'),
      _error('2回目'),
      _done('error', retried: true),
    ]);
    expect(result.failures.single.message, '2回目');
  });

  test('隠れたテストも、終わった後にエラーが出たら失敗', () {
    final result = _parse([
      _start(),
      _done('success', hidden: true),
      _error('後'),
    ]);
    expect(result.passed, isFalse);
    expect(result.failures.single.message, '後');
    expect(result.succeeded, 0);
  });

  test('知らない result は失敗、知らない type は読み飛ばす', () {
    final result = _parse([
      {'type': 'future'},
      _start(),
      _done('timeout'),
    ]);
    expect(result.failures, hasLength(1));
  });

  test('補助関数で作ったテストは、呼び出し元の行を指す', () {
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
