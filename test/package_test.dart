import 'dart:io';

import 'package:dart_ratchet/src/version.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('analyzer を使うのは lib/src/analysis だけ', () {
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

  test('バージョンが pubspec.yaml と一致する', () {
    final pubspec =
        loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    expect(packageVersion, pubspec['version']);
  });
}
