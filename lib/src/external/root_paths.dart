import 'dart:io';

import 'package:path/path.dart' as p;

import 'absolute_paths.dart';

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

  /// エラー文などの [text] の絶対パスを、ルートの中は相対パスに、外はファイル名だけにする。
  String scrub(String text) {
    final forms = [
      for (final root in _roots)
        // ルートがファイルシステムの頂点なら、すべての `/` が当たってしまう。
        if (p.dirname(root) != root) ...['${p.toUri(root)}', root],
    ]..sort((a, b) => b.length.compareTo(a.length));
    return hideAbsolutePaths(forms.fold(text, _removeRoot));
  }

  /// 別のパスの途中(`/x/work/app`)や、前方一致(`/work/app2`)では取り除かない。
  static String _removeRoot(String text, String form) {
    final root = RegExp.escape(form);
    final pattern = RegExp(
      '$root(?<!/[^\\s\'"()<>:,;=]*$root)'
      r'''(?:([/\\])(?=[^\s'"`<>()])|[/\\]?(?![\w-]|\.+[\w-]))''',
    );
    return text.replaceAllMapped(pattern, (m) => m[1] == null ? '.' : '');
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
