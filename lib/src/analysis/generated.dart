import 'dart:convert';

/// 先頭のコメントで、生成したと名乗り、編集を禁じているか。
///
/// 2つの言葉は、同じ行か次の行にあるものだけを組とみなす。手で書いた説明にも出る
/// 言葉なので、離れた行や、`///` の説明の2行にまたがるものは当てはめない。
bool isGenerated(String content) {
  var previous = '';
  for (final line in _leadingComments(content)) {
    final text = line.toUpperCase();
    if (_isHeader(text) || _isHeader('$previous $text')) return true;
    previous = text.startsWith('///') ? '' : text;
  }
  return false;
}

bool _isHeader(String text) =>
    text.contains('GENERATED') &&
    !text.contains('NOT GENERATED') &&
    (text.contains('DO NOT MODIFY') || text.contains('DO NOT EDIT'));

/// 最初のコードより前の、コメントの行。
Iterable<String> _leadingComments(String content) sync* {
  var isInBlock = false;
  for (final line in LineSplitter.split(content)) {
    final text = line.trim();
    if (isInBlock || text.startsWith('/*')) {
      yield text;
      isInBlock = !text.contains('*/');
    } else if (text.startsWith('//')) {
      yield text;
    } else if (text.isNotEmpty && !text.startsWith('#!')) {
      return;
    }
  }
}
