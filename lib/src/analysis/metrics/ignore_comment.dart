import '../../model/measurement.dart';
import '../../model/metric_descriptor.dart';
import '../comments.dart';
import '../metric.dart';
import '../source_file.dart';

/// Number of diagnostics named in `// ignore:` and `// ignore_for_file:`.
final class IgnoreComment implements Metric {
  const IgnoreComment();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'ignore-comment',
    label: 'Silenced diagnostics (`// ignore:`)',
    kind: MetricKind.increase,
    severity: Severity.warning,
    enabledByDefault: false,
  );

  /// Occurrences are on the line of code the comment belongs to, because that
  /// is what a suppression comment can target.
  @override
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  ) sync* {
    final lines = <int>[];
    for (final (comment, next) in commentsOf(file)) {
      final count = countIgnored(comment.lexeme);
      if (count == 0) continue;
      final line = codeLineOf(file, comment, next) ?? file.lineOf(comment);
      lines.addAll(List.filled(count, line));
    }
    if (lines.isEmpty) return;
    lines.sort();
    yield Measurement(
      metric: descriptor.id,
      file: file.path,
      line: lines.first,
      value: lines.length,
      occurrences: lines,
    );
  }
}

/// The spacing and slashes that `dart analyze` accepts.
final _start = RegExp('^//(?:/* *ignore| *ignore_for_file):');
final _name = RegExp(
  r'\s*(?:type\s*=\s*)?[A-Za-z_]\w*(?:/[A-Za-z_]\w*)?(?=[\s,]|$)\s*',
  caseSensitive: false,
);

/// Number of diagnostics that [comment] names, 0 if it is no ignore comment.
///
/// The first name counts whatever text follows it. A later one counts only if
/// a comma or the end follows, so that the explanation in `a, from riverpod`
/// is not taken for a name.
int countIgnored(String comment) {
  final start = _start.firstMatch(comment);
  if (start == null) return 0;
  var count = 0;
  for (var at = start.end; ; at++) {
    final name = _name.matchAsPrefix(comment, at);
    if (name == null) return count;
    at = name.end;
    final isLast = at == comment.length;
    final hasComma = !isLast && comment[at] == ',';
    if (count == 0 || isLast || hasComma) count++;
    if (!hasComma) return count;
  }
}
