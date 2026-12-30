import 'dart:convert';

import '../model/failure.dart';
import '../model/json.dart';
import 'problem.dart';
import 'root_paths.dart';

/// The result of `dart analyze --format=json`.
final class AnalyzeResult {
  const AnalyzeResult({
    required this.errors,
    required this.warnings,
    required this.infos,
  });

  final List<Problem> errors;
  final List<Problem> warnings;

  /// Not a failure, as in `dart analyze` by default.
  final int infos;

  bool get passed => errors.isEmpty && warnings.isEmpty;
}

AnalyzeResult parseAnalyzeOutput(String source, RootPaths paths) =>
    readFormat(() => _parse(source, paths));

AnalyzeResult _parse(String source, RootPaths paths) {
  final json = jsonDecode(source) as Map<String, Object?>;
  if (json['version'] != 1) {
    throw RatchetException(
      'cannot read version ${json['version']} (supported: 1)',
    );
  }
  final bySeverity = <String, List<Problem>>{
    'ERROR': [],
    'WARNING': [],
    'INFO': [],
  };
  for (final diagnostic in jsonMaps(json['diagnostics'])) {
    final severity = diagnostic['severity']! as String;
    final problems = bySeverity[severity];
    if (problems == null) {
      throw RatchetException('unknown severity: $severity');
    }
    problems.add(_problem(diagnostic, paths));
  }
  return AnalyzeResult(
    errors: bySeverity['ERROR']!..sort(Problem.compare),
    warnings: bySeverity['WARNING']!..sort(Problem.compare),
    infos: bySeverity['INFO']!.length,
  );
}

Problem _problem(Map<String, Object?> json, RootPaths paths) {
  final location = json['location']! as Map<String, Object?>;
  final range = location['range']! as Map<String, Object?>;
  final start = range['start']! as Map<String, Object?>;
  return Problem(
    title: json['code']! as String,
    message: paths.scrub(json['problemMessage']! as String),
    file: paths.relative(location['file']! as String),
    line: start['line']! as int,
  );
}
