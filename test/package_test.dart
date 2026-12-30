import 'dart:io';

import 'package:dart_ratchet/src/version.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('only lib/src/analysis uses analyzer', () {
    final users = [
      for (final directory in ['lib', 'bin'])
        for (final file in Directory(directory).listSync(recursive: true))
          if (file is File &&
              file.readAsStringSync().contains('package:analyzer/'))
            p.posix.joinAll(p.split(file.path)),
    ];
    expect(users, isNotEmpty);
    expect(users, everyElement(startsWith('lib/src/analysis/')));
  });

  test('the version matches pubspec.yaml', () {
    final pubspec =
        loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    expect(packageVersion, pubspec['version']);
  });
}
