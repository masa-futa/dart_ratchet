import 'package:analyzer/dart/ast/token.dart';

import '../model/failure.dart';
import '../model/measurement.dart';
import '../model/report.dart';
import 'source_file.dart';

/// A suppression comment and the line it applies to.
final class SuppressionComment {
  const SuppressionComment(this.suppression, this.targetLine);

  final Suppression suppression;

  /// Null if no code follows.
  final int? targetLine;
}

/// Also matches malformed comments, so that they are not silently ignored.
final _start = RegExp(r'(?:^|//|/\*)\s*quality\s*:\s*ignore');
final _format = RegExp(
  r'^//\s*quality:ignore\s+([\w-]+(?:\s*,\s*[\w-]+)*)\s+--\s+(\S.*)$',
);

/// Collects `// quality:ignore <metric> -- <reason>` in order of appearance.
List<SuppressionComment> parseSuppressions(
  SourceFile file,
  Set<String> knownMetrics,
) {
  final found = <SuppressionComment>[];
  for (Token? token = file.unit.beginToken; token != null;) {
    for (
      Token? comment = token.precedingComments;
      comment != null;
      comment = comment.next
    ) {
      final text = comment.lexeme.trimRight();
      final isDoc = text.startsWith('///') || text.startsWith('/**');
      if (isDoc || !_start.hasMatch(text)) continue;
      final line = file.lineOf(comment);
      found.add(
        SuppressionComment(
          _parse(text, file.path, line, knownMetrics),
          _targetLine(file, token, line),
        ),
      );
    }
    token = token.isEof ? null : token.next;
  }
  return found;
}

/// The line of the comment if there is code before it, otherwise the line of
/// the next code ([next]).
int? _targetLine(SourceFile file, Token next, int commentLine) {
  final previous = next.previous;
  if (previous != null &&
      previous.offset >= 0 &&
      file.lineAt(previous.end) == commentLine) {
    return commentLine;
  }
  return next.isEof ? null : file.lineOf(next);
}

Suppression _parse(String text, String path, int line, Set<String> known) {
  final match = _format.firstMatch(text);
  if (match == null) {
    throw RatchetException(
      '$path:$line: a suppression comment must have the form '
      '"// quality:ignore <metric> -- <reason>"',
    );
  }
  final metrics = match[1]!.split(',').map((m) => m.trim()).toList();
  for (final metric in metrics) {
    if (!known.contains(metric)) {
      throw RatchetException('$path:$line: unknown metric: $metric');
    }
  }
  return Suppression(
    file: path,
    line: line,
    metrics: metrics,
    reason: match[2]!,
  );
}

/// Applies the suppressions for [lines]. Returns what is left of the
/// measurement and how many were suppressed.
(Measurement?, int) applySuppressions(Measurement m, Set<int> lines) {
  if (m.occurrences.isEmpty) {
    final hit = lines.any((line) => m.startLine <= line && line <= m.line);
    return hit ? (null, 1) : (m, 0);
  }
  final rest = m.withoutOccurrences(lines);
  return (rest.value == 0 ? null : rest, m.value - rest.value);
}
