/// The most characters of one string to show.
const _maxCodeLength = 300;

/// Turns [text], which comes from code, into a code span.
///
/// HTML, mentions, emphasis and issue references have no effect inside a code
/// span. Inside a table, also pass the result through [tableCell].
String code(String text) {
  final flat = _clip(
    text.replaceAll(RegExp(r'[\s\x00-\x1f\x7f]+'), ' ').trim(),
  );
  if (flat.isEmpty) return '` `';
  var fence = '`';
  while (flat.contains(fence)) {
    fence += '`';
  }
  final pad = flat.startsWith('`') || flat.endsWith('`') ? ' ' : '';
  return '$fence$pad$flat$pad$fence';
}

/// A table treats `|` as a column separator even inside a code span.
String tableCell(String markdown) => markdown.replaceAll('|', r'\|');

String _clip(String text) {
  final runes = text.runes;
  return runes.length <= _maxCodeLength
      ? text
      : '${String.fromCharCodes(runes.take(_maxCodeLength))}…';
}

/// Joins [lines] and [footer]. Drops whole lines from the end if the result
/// would exceed [limit].
String joinWithin(
  int limit, {
  required List<String> lines,
  required List<String> footer,
}) {
  final whole = _join([...lines, ...footer]);
  if (whole.length <= limit) return whole;

  final ending = _join(['', 'The rest was too long to show.', ...footer]);
  const closing = ['', '</details>'];
  final budget = limit - ending.length - _join(closing).length;
  final kept = <String>[];
  var length = 0;
  var isOpen = false;
  for (final line in lines) {
    length += line.length + 1;
    if (length > budget) break;
    kept.add(line);
    if (line.startsWith('<details>')) isOpen = true;
    if (line == '</details>') isOpen = false;
  }
  return '${_join([...kept, if (isOpen) ...closing])}$ending';
}

String _join(List<String> lines) => [for (final l in lines) '$l\n'].join();
