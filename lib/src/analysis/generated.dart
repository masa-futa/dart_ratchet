import 'dart:convert';

/// Whether the leading comments say that the file is generated and must not be
/// edited.
///
/// The two phrases count as a pair only on the same line or on adjacent lines.
/// Hand-written descriptions use these words too, so phrases further apart do
/// not count, nor do phrases on two different lines of a `///` description.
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

/// The comment lines before the first code.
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
