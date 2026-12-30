import 'dart:io';

import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;

import '../config/config.dart';
import '../model/failure.dart';
import '../model/measurement.dart';
import '../model/report.dart';
import 'generated.dart';
import 'metrics/registry.dart';
import 'parser.dart';
import 'source_file.dart';
import 'suppressions.dart';

final class AnalysisResult {
  const AnalysisResult({
    required this.files,
    required this.excludedFiles,
    required this.suppressed,
    required this.suppressedKeys,
    required this.suppressions,
    required this.measurements,
  });

  /// 計測したファイルの、ルートからの相対パス。
  final List<String> files;
  final int excludedFiles;
  final int suppressed;

  /// 除外コメントで値が変わったもの。
  final Set<MeasurementKey> suppressedKeys;
  final List<Suppression> suppressions;
  final List<Measurement> measurements;
}

/// [paths] の Dart ファイルを測る。[root] と [paths] は絶対パス。
///
/// [useSuppressions] が false なら除外コメントを読まず、書き損じも断らない。
///
/// [allowEmpty] なら、ないパスを飛ばし、0ファイルでも続ける。
AnalysisResult analyzeProject({
  required String root,
  required List<String> paths,
  required Config config,
  bool useSuppressions = true,
  bool allowEmpty = false,
}) {
  final excludes = [
    for (final pattern in config.exclude) Glob(pattern, context: p.posix),
  ];
  final versions = LanguageVersions();
  final collector = _Collector(config, useSuppressions: useSuppressions);
  final files = <String>[];
  var excluded = 0;
  for (final (absolute, relative) in _dartFiles(root, [
    for (final path in paths)
      if (!allowEmpty || _exists(path)) path,
  ])) {
    if (excludes.any((glob) => glob.matches(relative))) {
      excluded++;
      continue;
    }
    final content = _read(absolute, relative);
    if (isGenerated(content)) {
      excluded++;
      continue;
    }
    files.add(relative);
    collector.add(
      parseSource(
        path: relative,
        content: content,
        languageVersion: versions.forDirectory(p.dirname(absolute)),
      ),
    );
  }
  if (files.isEmpty && !allowEmpty) {
    throw RatchetException('計測する Dart ファイルがありません(対象外 $excluded件)');
  }
  return AnalysisResult(
    files: files,
    excludedFiles: excluded,
    suppressed: collector.suppressed,
    suppressedKeys: collector.suppressedKeys,
    suppressions: collector.suppressions,
    measurements: collector.measurements..sort(Measurement.compare),
  );
}

bool _exists(String path) =>
    FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;

/// ファイルごとの計測を集める。
final class _Collector {
  _Collector(Config config, {required this.useSuppressions})
    : _knownMetrics = {for (final m in config.metrics) m.descriptor.id},
      _settings = {
        for (final m in config.metrics)
          if (m.enabled) m.descriptor.id: m,
      };

  final bool useSuppressions;
  final Set<String> _knownMetrics;
  final Map<String, MetricSettings> _settings;
  final measurements = <Measurement>[];
  final suppressions = <Suppression>[];
  final suppressedKeys = <MeasurementKey>{};
  int suppressed = 0;

  void add(SourceFile source) {
    final comments = useSuppressions
        ? parseSuppressions(source, _knownMetrics)
        : const <SuppressionComment>[];
    suppressions.addAll([for (final c in comments) c.suppression]);
    for (final metric in allMetrics) {
      final id = metric.descriptor.id;
      final settings = _settings[id];
      if (settings == null) continue;
      final lines = {
        for (final c in comments)
          if (c.suppression.metrics.contains(id)) ?c.targetLine,
      };
      metric.measure(source, settings.options).forEach((m) => _add(m, lines));
    }
  }

  void _add(Measurement measurement, Set<int> suppressedLines) {
    final (rest, count) = applySuppressions(measurement, suppressedLines);
    suppressed += count;
    if (count > 0) suppressedKeys.add(measurement.key);
    if (rest != null) measurements.add(rest);
  }
}

String _resolve(String path) {
  if (!_exists(path)) {
    throw RatchetException('$path がありません');
  }
  return File(path).resolveSymbolicLinksSync();
}

String _read(String absolute, String relative) {
  try {
    return File(absolute).readAsStringSync();
  } on FileSystemException catch (e) {
    throw RatchetException('$relative: 読めません(${e.message})');
  }
}

/// 重なりを除いた Dart ファイルを、相対パスの順で返す。
List<(String absolute, String relative)> _dartFiles(
  String root,
  List<String> paths,
) {
  final found = <String, String>{};
  void add(String absolute) =>
      found[p.posix.joinAll(p.split(p.relative(absolute, from: root)))] =
          absolute;

  // 片方だけがリンクを通っても、同じファイルとして扱う。
  root = _resolve(root);
  for (final path in paths.map(_resolve)) {
    if (path != root && !p.isWithin(root, path)) {
      throw RatchetException('$path はルート($root)の外にあります');
    }
    switch (FileSystemEntity.typeSync(path)) {
      case FileSystemEntityType.file when path.endsWith('.dart'):
        add(path);
      case FileSystemEntityType.directory:
        _walk(Directory(path), add);
      default:
        throw RatchetException('$path は Dart ファイルでもディレクトリでもありません');
    }
  }
  final relatives = found.keys.toList()..sort();
  return [for (final r in relatives) (found[r]!, r)];
}

/// 隠しディレクトリ、パッケージ直下の `build`、リンクの先は読まない。
void _walk(Directory directory, void Function(String) add) {
  final isPackage = File(p.join(directory.path, 'pubspec.yaml')).existsSync();
  for (final entity in directory.listSync(followLinks: false)) {
    final name = p.basename(entity.path);
    if (entity is File && name.endsWith('.dart')) {
      add(entity.path);
    } else if (entity is Directory &&
        !name.startsWith('.') &&
        !(isPackage && name == 'build')) {
      _walk(entity, add);
    }
  }
}
