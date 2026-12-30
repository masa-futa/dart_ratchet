/// 1つのパスの区切りとみなさない文字。
const _segment = r'''[^\s/'"`<>()|,;:*?「」『』()、。]''';

/// ファイル URI と Windows のパスの続き。
const _tail = r'''[^\s'"`<>()|,;*?「」『』()、。]+''';

/// `-I/opt/x` のような、オプションの直後。
const _afterFlag = r'(?<=(?<![\w-])-[A-Za-z])';

/// 絶対パスの始まり。`a/b`、`./a/b`、`$HOME/a/b` の途中では始まらない。
///
/// 日本語の直後は `入力/出力/確認` と区別できないので、よくある名前だけを見る。
const _pathStart =
    r'(?:(?<![\p{L}\p{N}\p{M}_./\\~%+*?#&@$)\]}\-])'
    '|$_afterFlag'
    r'|(?<=[^\x00-\x7F])(?=/(?:Users|home|private|tmp|var|root|opt)/))';

final _pattern = RegExp(
  [
    // file 以外の URL は、パスを含んでいてもそのまま残す。
    r'''(?<url>(?<![\w+.\-])(?!file:)[A-Za-z][\w+.\-]*://[^\s'"`<>]*)''',
    // 引用符の中では、空白を含むパスも1つとみなす。
    r'''(?<=(?<quote>['"`]))(?:file:/|[A-Za-z]:[/\\]|/)'''
        r'(?:(?!\s+(?:/|file:|[A-Za-z]:[/\\]))[^\n])*?(?=\k<quote>)',
    '(?<!\\w)file:/$_tail',
    '(?:(?<!\\w)|$_afterFlag)[A-Za-z]:[/\\\\]$_tail',
    '$_pathStart/$_segment+(?:/+$_segment+)+/*',
  ].join('|'),
  unicode: true,
);

/// [text] の中の絶対パスと file URI を、ファイル名だけにする。
///
/// `/login` のような1段だけのものは、文章と区別できず、環境の情報も含まないので残す。
String hideAbsolutePaths(String text) =>
    text.replaceAllMapped(_pattern, (match) {
      final path = match[0]!;
      final isUrl = (match as RegExpMatch).namedGroup('url') != null;
      return isUrl ? path : _fileName(path);
    });

String _fileName(String path) {
  final isPosix = path.startsWith('/');
  final segments = [
    for (final s in path.split(RegExp(isPosix ? '/' : r'[/\\]')))
      if (s.isNotEmpty) s,
  ];
  return isPosix && segments.length < 2 ? path : segments.last;
}
