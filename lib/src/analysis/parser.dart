import 'dart:io';

import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../model/failure.dart';
import 'source_file.dart';

/// 構文だけを解析する。対象の `pub get` は要らない。
///
/// [languageVersion] が null なら、`analyzer` が知る最新の文法を使う。
SourceFile parseSource({
  required String path,
  required String content,
  Version? languageVersion,
}) {
  final result = parseString(
    content: content,
    path: path,
    featureSet: languageVersion == null
        ? FeatureSet.latestLanguageVersion()
        : FeatureSet.fromEnableFlags2(
            sdkLanguageVersion: languageVersion,
            flags: const [],
          ),
    throwIfDiagnostics: false,
  );
  if (result.errors.firstOrNull case final error?) {
    final line = result.lineInfo.getLocation(error.offset).lineNumber;
    final version = languageVersion == null
        ? '最新'
        : '${languageVersion.major}.${languageVersion.minor}';
    throw RatchetException(
      '$path:$line: 構文エラーのため計測できません: ${error.message}'
      '(Dart $version の文法で解析)',
    );
  }
  return SourceFile(path: path, unit: result.unit, lineInfo: result.lineInfo);
}

/// ファイルに最も近い pubspec.yaml から言語バージョンを決める。
final class LanguageVersions {
  final _cache = <String, Version?>{};

  /// 分からなければ null。
  Version? forDirectory(String directory) =>
      _cache.putIfAbsent(directory, () => _find(directory));

  Version? _find(String directory) {
    final pubspec = File(p.join(directory, 'pubspec.yaml'));
    if (pubspec.existsSync()) return _read(pubspec);
    final parent = p.dirname(directory);
    return parent == directory ? null : forDirectory(parent);
  }

  Version? _read(File pubspec) {
    try {
      if (loadYaml(pubspec.readAsStringSync()) case {
        'environment': {'sdk': final String constraint},
      }) {
        if (VersionConstraint.parse(constraint) case VersionRange(
          :final min?,
        )) {
          return Version(min.major, min.minor, 0);
        }
      }
    } on FormatException {
      // 壊れた pubspec の指摘は pub の役目。最新の文法で続ける。
    }
    return null;
  }
}
