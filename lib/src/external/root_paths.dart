import 'dart:io';

import 'package:path/path.dart' as p;

/// ほかのツールが出す絶対パスを、ルートからの相対パスに直す。
final class RootPaths {
  RootPaths(String root) : _roots = {_resolve(root), root};

  /// ツールによって、リンクを解決したパスと、しないパスのどちらも現れる。
  final Set<String> _roots;

  /// 区切りは `/`。ルートの外なら、環境で変わる部分を出さないようファイル名だけ。
  String relative(String path) {
    if (p.isRelative(path)) return _posix(p.normalize(path));
    for (final candidate in {_resolve(path), path}) {
      for (final root in _roots) {
        if (p.isWithin(root, candidate)) {
          return _posix(p.relative(candidate, from: root));
        }
      }
    }
    return p.basename(path);
  }

  /// エラー文などの [text] から、ルートの絶対パスを取り除く。
  String scrub(String text) {
    final forms = [
      for (final root in _roots)
        // ルートがファイルシステムの頂点なら、すべての `/` が当たってしまう。
        if (p.dirname(root) != root) ...['${p.toUri(root)}', root],
    ]..sort((a, b) => b.length.compareTo(a.length));
    return forms.fold(text, (text, form) {
      final pattern = RegExp(
        '(?<![\\w.-])${RegExp.escape(form)}(?:([/\\\\])|(?![\\w.-]))',
      );
      return text.replaceAllMapped(pattern, (m) => m[1] == null ? '.' : '');
    });
  }

  static String _posix(String path) => p.split(path).join('/');

  static String _resolve(String path) {
    try {
      return File(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return path;
    }
  }
}
