import 'dart:convert';

import 'package:test/test.dart';

import '../support.dart';

const _on = 'metrics: {ignore-comment: true}';

void main() {
  /// The value and occurrences in lib/a.dart, or null if there are none.
  Future<String?> measured(
    String source, {
    String config = _on,
    List<String> arguments = const [],
  }) async {
    final project = TestProject({'quality.yaml': config, 'lib/a.dart': source});
    final result = await project.run([
      'check',
      '--format',
      'json',
      ...arguments,
    ]);
    expect(result.code, 0, reason: result.err);
    final json = jsonDecode(result.out) as Map<String, Object?>;
    final m = (json['measurements']! as List<Object?>)
        .cast<Map<String, Object?>>()
        .where((m) => m['metric'] == 'ignore-comment')
        .firstOrNull;
    if (m == null) return null;
    return '${m['value']} ${m['occurrences']}';
  }

  test('is measured only when the config or --only asks for it', () async {
    const source = '// ignore: a\nvar a;\n';
    expect(await measured(source, config: ''), isNull);
    expect(await measured(source), '1 [2]');
    expect(
      await measured(
        source,
        config: '',
        arguments: ['--only', 'ignore-comment'],
      ),
      '1 [2]',
    );
  });

  test('is suppressed by a comment above the ignore comment', () async {
    const suppress = '// quality:ignore ignore-comment -- why';
    for (final (source, expected) in [
      ('$suppress\n// ignore: a, b\nvar a;\n// ignore: c\nvar b;', '1 [5]'),
      ('$suppress\nvar a; // ignore: a\nvar b; // ignore: b', '1 [3]'),
      // Everything before the first code shares its line.
      (
        '$suppress\n// ignore_for_file: a\n// ignore_for_file: b, c\n\n'
            '// ignore: d\nvar a;',
        null,
      ),
      // Nothing follows that the suppression could target.
      ('var a;\n$suppress\n// ignore_for_file: a', '1 [3]'),
    ]) {
      expect(await measured(source), expected, reason: source);
    }
  });

  test('a suppression on the same line as an ignore is an error', () async {
    final project = TestProject({
      'quality.yaml': _on,
      'lib/a.dart':
          'var a; // ignore: a // quality:ignore ignore-comment -- why',
    });
    final result = await project.run(['check']);
    expect(result.code, 2);
    expect(result.err, contains('lib/a.dart:1: a suppression comment must'));
  });

  test('warns about an increase over the baseline', () async {
    final project = TestProject({
      'quality.yaml': _on,
      'lib/a.dart': '// ignore: a\nvar a;\n',
    });
    await project.run(['baseline']);
    expect((await project.run(['check'])).out, contains('0 warnings'));
    project.write('lib/a.dart', '// ignore: a, b\nvar a;\n');
    final result = await project.run(['check']);
    expect(result.code, 0);
    expect(result.out, contains('warning lib/a.dart:2'));
    expect(result.out, contains('[ignore-comment]'));
  });

  test(
    'reports nothing until a baseline without it is recorded again',
    () async {
      final project = TestProject({'lib/a.dart': '// ignore: a\nvar a;\n'});
      await project.run(['baseline']);
      project
        ..write('quality.yaml', _on)
        ..write('lib/a.dart', '// ignore: a, b\nvar a;\n');
      expect((await project.run(['check'])).out, contains('0 warnings'));
      await project.run(['baseline']);
      project.write('lib/a.dart', '// ignore: a, b, c\nvar a;\n');
      expect((await project.run(['check'])).out, contains('1 warning,'));
    },
  );

  test('uses a base report only if it measured the metric', () async {
    for (final (disable, expected) in [
      (false, '1 warning,'),
      (true, '0 warnings'),
    ]) {
      final project = TestProject({
        'quality.yaml': _on,
        'lib/a.dart': '// ignore: a\nvar a;\n',
      });
      await project.run([
        'check',
        '--format',
        'json',
        '--output',
        'base.json',
        if (disable) ...['--disable', 'ignore-comment'],
      ]);
      project.write('lib/a.dart', '// ignore: a, b\nvar a;\n');
      final result = await project.run(['check', '--base-report', 'base.json']);
      expect(result.out, contains(expected));
    }
  });
}
