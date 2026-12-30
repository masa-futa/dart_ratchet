import 'package:analyzer/dart/ast/token.dart';

import '../model/failure.dart';
import '../model/measurement.dart';
import '../model/report.dart';
import 'source_file.dart';

/// 除外コメントと、それが効く行。
final class SuppressionComment {
  const SuppressionComment(this.suppression, this.targetLine);

  final Suppression suppression;

  /// 後ろにコードがなければ null。
  final int? targetLine;
}

/// 書き損じも見つけて、黙って無視しないようにする。
final _start = RegExp(r'(?:^|//|/\*)\s*quality\s*:\s*ignore');
final _format = RegExp(
  r'^//\s*quality:ignore\s+([\w-]+(?:\s*,\s*[\w-]+)*)\s+--\s+(\S.*)$',
);

/// `// quality:ignore <指標> -- <理由>` を出現順に集める。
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

/// 同じ行の前にコードがあればその行、なければ次のコード([next])の行。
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
      '$path:$line: 除外コメントは「// quality:ignore 指標 -- 理由」の形で書いてください',
    );
  }
  final metrics = match[1]!.split(',').map((m) => m.trim()).toList();
  for (final metric in metrics) {
    if (!known.contains(metric)) {
      throw RatchetException('$path:$line: 知らない指標です: $metric');
    }
  }
  return Suppression(
    file: path,
    line: line,
    metrics: metrics,
    reason: match[2]!,
  );
}

/// [lines] を対象とする除外を当て、残った計測値と外した件数を返す。
(Measurement?, int) applySuppressions(Measurement m, Set<int> lines) {
  if (m.occurrences.isEmpty) {
    final hit = lines.any((line) => m.startLine <= line && line <= m.line);
    return hit ? (null, 1) : (m, 0);
  }
  final rest = m.withoutOccurrences(lines);
  return (rest.value == 0 ? null : rest, m.value - rest.value);
}
