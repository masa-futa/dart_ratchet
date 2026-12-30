import 'dart:io';

import 'package:path/path.dart' as p;

import '../model/failure.dart';

const configFileName = 'quality.yaml';
const baselineFileName = 'quality_baseline.json';

/// 相対パスの起点を決める(仕様 4)。
String resolveRoot({required String cwd, String? explicit}) {
  final start = p.normalize(p.absolute(cwd));
  if (explicit != null) {
    final root = p.normalize(p.join(start, explicit));
    if (!Directory(root).existsSync()) {
      throw RatchetException('ルート $root がありません');
    }
    return root;
  }
  for (var directory = start; ; directory = p.dirname(directory)) {
    for (final name in [configFileName, baselineFileName]) {
      if (File(p.join(directory, name)).existsSync()) return directory;
    }
    if (p.dirname(directory) == directory) return start;
  }
}
