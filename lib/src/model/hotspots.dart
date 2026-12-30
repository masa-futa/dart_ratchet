import 'dart:convert';

import '../version.dart';

/// よく変わり、複雑なファイル。
final class Hotspot {
  const Hotspot({
    required this.file,
    required this.changes,
    required this.complexity,
  });

  final String file;
  final int changes;

  /// ファイル内の循環的複雑度の合計。
  final int complexity;

  int get score => changes * complexity;

  /// 得点の高い順。同点はパスの順。
  static int compare(Hotspot a, Hotspot b) {
    final order = b.score.compareTo(a.score);
    return order != 0 ? order : a.file.compareTo(b.file);
  }
}

/// 得点のある上位 [top] 件。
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

/// `hotspots` の結果。JSON の形式は docs/json-schema.md。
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

  /// 数え始めた日。null なら履歴の全部。
  final String? since;
  final List<Hotspot> hotspots;

  /// 末尾に改行を付けた JSON。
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
