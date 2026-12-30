import 'package:dart_ratchet/src/analysis/parser.dart';
import 'package:dart_ratchet/src/model/failure.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  test('the language version decides whether a parameter can be final', () {
    void parseAs(Version version) => parseSource(
      path: 'a.dart',
      content: 'void f(final int x) {}',
      languageVersion: version,
    );

    expect(() => parseAs(Version(3, 12, 0)), returnsNormally);
    expect(
      () => parseAs(Version(3, 13, 0)),
      throwsA(
        isA<RatchetException>().having(
          (e) => e.message,
          'message',
          allOf(contains('a.dart:1'), contains('Dart 3.13')),
        ),
      ),
    );
  });

  test('uses the lower bound in the nearest pubspec.yaml', () {
    final project = TestProject({
      'pubspec.yaml': "environment:\n  sdk: '>=3.4.0 <4.0.0'\n",
      'packages/a/pubspec.yaml': 'environment:\n  sdk: ^3.13.2\n',
      'packages/a/lib/a.dart': '',
      'packages/b/pubspec.yaml': ': broken: yaml: [',
      'packages/b/lib/b.dart': '',
      'lib/c.dart': '',
    });
    final versions = LanguageVersions();
    Version? of(String path) =>
        versions.forDirectory('${project.root.path}/$path');

    expect(of('packages/a/lib'), Version(3, 13, 0));
    expect(of('packages/b/lib'), isNull);
    expect(of('lib'), Version(3, 4, 0));
  });
}
