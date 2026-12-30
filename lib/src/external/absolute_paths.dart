/// Matches a character that can be part of one path segment.
///
/// The escapes here and in [_tail] are CJK punctuation: corner brackets
/// (U+300C to U+300F), the ideographic comma (U+3001) and full stop (U+3002).
const _segment =
    r'''[^\s/'"`<>()|,;:*?\u300C\u300D\u300E\u300F()\u3001\u3002]''';

/// The rest of a file URI or a Windows path.
const _tail = r'''[^\s'"`<>()|,;*?\u300C\u300D\u300E\u300F()\u3001\u3002]+''';

/// Right after an option, as in `-I/opt/x`.
const _afterFlag = r'(?<=(?<![\w-])-[A-Za-z])';

/// The start of an absolute path. Does not match in the middle of `a/b`,
/// `./a/b` or `$HOME/a/b`.
///
/// Japanese and Chinese put no space before a path, so right after a non-ASCII
/// character a path looks the same as words separated by slashes. There, only
/// well-known directory names count.
const _pathStart =
    r'(?:(?<![\p{L}\p{N}\p{M}_./\\~%+*?#&@$)\]}\-])'
    '|$_afterFlag'
    r'|(?<=[^\x00-\x7F])(?=/(?:Users|home|private|tmp|var|root|opt)/))';

final _pattern = RegExp(
  [
    // Keep URLs other than file: as they are, even if they contain a path.
    r'''(?<url>(?<![\w+.\-])(?!file:)[A-Za-z][\w+.\-]*://[^\s'"`<>]*)''',
    // Inside quotes, a path may contain spaces.
    r'''(?<=(?<quote>['"`]))(?:file:/|[A-Za-z]:[/\\]|/)'''
        r'(?:(?!\s+(?:/|file:|[A-Za-z]:[/\\]))[^\n])*?(?=\k<quote>)',
    '(?<!\\w)file:/$_tail',
    '(?:(?<!\\w)|$_afterFlag)[A-Za-z]:[/\\\\]$_tail',
    '$_pathStart/$_segment+(?:/+$_segment+)+/*',
  ].join('|'),
  unicode: true,
);

/// Reduces absolute paths and file URIs in [text] to the file name.
///
/// Leaves paths with a single segment such as `/login`. They cannot be told
/// apart from prose, and reveal nothing about the environment.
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
