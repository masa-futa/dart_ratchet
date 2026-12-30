import 'dart:io';

import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../model/failure.dart';
import 'source_file.dart';

/// Parses syntax only, so the project does not need `pub get`.
///
/// If [languageVersion] is null, uses the latest grammar that `analyzer` knows.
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
        ? 'latest Dart'
        : 'Dart ${languageVersion.major}.${languageVersion.minor}';
    throw RatchetException(
      '$path:$line: syntax error, so the file cannot be measured: '
      '${error.message} '
      '(parsed with the $version grammar)',
    );
  }
  return SourceFile(path: path, unit: result.unit, lineInfo: result.lineInfo);
}

/// Finds the language version from the pubspec.yaml nearest to a file.
final class LanguageVersions {
  final _cache = <String, Version?>{};

  /// Null if unknown.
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
      // Reporting a broken pubspec is pub's job. Continue with the latest
      // grammar.
    } on FileSystemException {
      // The same goes for one that is not valid UTF-8.
    }
    return null;
  }
}
