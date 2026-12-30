import 'dart:convert';

import '../version.dart';

/// A file that is complex and changes often.
final class Hotspot {
  const Hotspot({
    required this.file,
    required this.changes,
    required this.complexity,
  });

  final String file;
  final int changes;

  /// Total cyclomatic complexity of the file.
  final int complexity;

  int get score => changes * complexity;

  /// Highest score first, then by path.
  static int compare(Hotspot a, Hotspot b) {
    final order = b.score.compareTo(a.score);
    return order != 0 ? order : a.file.compareTo(b.file);
  }
}

/// The [top] files with the highest scores.
List<Hotspot> rankHotspots({
  required Map<String, int> complexities,
  required Map<String, int> changes,
  required int top,
}) {
  final hotspots = [
    for (final MapEntry(key: file, value: complexity) in complexities.entries)
      if (changes[file] case final count?)
        Hotspot(file: file, changes: count, complexity: complexity),
  ]..sort(Hotspot.compare);
  return hotspots.take(top).toList();
}

/// The result of `hotspots`. docs/json-schema.md describes the JSON.
final class HotspotsReport {
  const HotspotsReport({
    required this.files,
    required this.excludedFiles,
    required this.isShallow,
    required this.since,
    required this.hotspots,
  });

  static const schemaVersion = 1;

  final int files;
  final int excludedFiles;
  final bool isShallow;

  /// The day counting starts. Null means all history.
  final String? since;
  final List<Hotspot> hotspots;

  /// JSON with a trailing newline.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(_toJson())}\n';

  Map<String, Object?> _toJson() => {
    'schemaVersion': schemaVersion,
    'tool': {'name': 'dart_ratchet', 'version': packageVersion},
    'files': files,
    'excludedFiles': excludedFiles,
    'shallow': isShallow,
    'since': since,
    'hotspots': [
      for (final h in hotspots)
        {
          'file': h.file,
          'changes': h.changes,
          'complexity': h.complexity,
          'score': h.score,
        },
    ],
  };
}
