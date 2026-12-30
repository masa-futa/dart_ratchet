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

  /// Paths of the measured files, relative to the root.
  final List<String> files;
  final int excludedFiles;
  final int suppressed;

  /// Measurements whose value changed because of a suppression comment.
  final Set<MeasurementKey> suppressedKeys;
  final List<Suppression> suppressions;
  final List<Measurement> measurements;
}

/// Measures the Dart files in [paths]. [root] and [paths] are absolute.
///
/// If [useSuppressions] is false, does not read suppression comments, and so
/// does not reject malformed ones either.
///
/// If [allowEmpty] is true, skips missing paths and accepts having no files.
///
/// [onSource] receives each parsed file, in the order of the paths.
AnalysisResult analyzeProject({
  required String root,
  required List<String> paths,
  required Config config,
  bool useSuppressions = true,
  bool allowEmpty = false,
  void Function(SourceFile)? onSource,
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
    final source = parseSource(
      path: relative,
      content: content,
      languageVersion: versions.forDirectory(p.dirname(absolute)),
    );
    onSource?.call(source);
    collector.add(source);
  }
  if (files.isEmpty && !allowEmpty) {
    throw RatchetException('no Dart files to measure ($excluded excluded)');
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

/// Collects the measurements of each file.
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
    throw RatchetException('$path does not exist');
  }
  return File(path).resolveSymbolicLinksSync();
}

String _read(String absolute, String relative) {
  try {
    return File(absolute).readAsStringSync();
  } on FileSystemException catch (e) {
    throw RatchetException('$relative: cannot be read (${e.message})');
  }
}

/// Returns the Dart files without duplicates, sorted by relative path.
List<(String absolute, String relative)> _dartFiles(
  String root,
  List<String> paths,
) {
  final found = <String, String>{};
  void add(String absolute) =>
      found[p.posix.joinAll(p.split(p.relative(absolute, from: root)))] =
          absolute;

  // Treat files as the same even if only one of the two paths goes through a
  // symlink.
  root = _resolve(root);
  for (final path in paths.map(_resolve)) {
    if (path != root && !p.isWithin(root, path)) {
      throw RatchetException('$path is outside the root ($root)');
    }
    switch (FileSystemEntity.typeSync(path)) {
      case FileSystemEntityType.file when path.endsWith('.dart'):
        add(path);
      case FileSystemEntityType.directory:
        _walk(Directory(path), add);
      default:
        throw RatchetException('$path is neither a Dart file nor a directory');
    }
  }
  final relatives = found.keys.toList()..sort();
  return [for (final r in relatives) (found[r]!, r)];
}

/// Skips hidden directories, `build` directly inside a package, and symlinks.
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
