import 'dart:io';

import 'package:path/path.dart' as p;

import '../model/failure.dart';

const configFileName = 'quality.yaml';
const baselineFileName = 'quality_baseline.json';

/// Finds the directory that paths are relative to (section 4 of the spec).
String resolveRoot({required String cwd, String? explicit}) {
  final start = p.normalize(p.absolute(cwd));
  if (explicit != null) {
    final root = p.normalize(p.join(start, explicit));
    if (!Directory(root).existsSync()) {
      throw RatchetException('root $root does not exist');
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
