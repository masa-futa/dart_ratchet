import 'dart:io';

import 'package:test/test.dart';

import '../support.dart';

void main() {
  test('the example config in the spec can be read as is', () async {
    final spec = File('docs/specification.md').readAsStringSync();
    final example = RegExp(
      r'```yaml\n(.*?)```',
      dotAll: true,
    ).firstMatch(spec)![1]!;
    final project = TestProject({
      'quality.yaml': example,
      'lib/a.dart': '',
      'bin/b.dart': '',
    });
    final result = await project.run(['check']);
    expect(result.err, isEmpty);
    expect(result.code, 0);
    expect(result.out, contains('Disabled metrics: max-nesting'));
  });
}
