/// 1つの文字列に使う長さの上限。
const _maxCodeLength = 300;

/// コード由来の [text] をコードスパンにする。
///
/// コードスパンの中では、HTML、メンション、強調、issue への参照が働かない。
/// 表の中に置くときは、さらに [tableCell] を通す。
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

/// コードスパンの中の `|` も、表では列の区切りとして扱われる。
String tableCell(String markdown) => markdown.replaceAll('|', r'\|');

String _clip(String text) {
  final runes = text.runes;
  return runes.length <= _maxCodeLength
      ? text
      : '${String.fromCharCodes(runes.take(_maxCodeLength))}…';
}

/// [lines] に [footer] を付けてつなぐ。[limit] を超えるときは行の単位で切る。
String joinWithin(
  int limit, {
  required List<String> lines,
  required List<String> footer,
}) {
  final whole = _join([...lines, ...footer]);
  if (whole.length <= limit) return whole;

  final ending = _join(['', '長いため、続きを省きました。', ...footer]);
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
