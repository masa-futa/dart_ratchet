import 'dart:io';

import 'package:path/path.dart' as p;

import 'absolute_paths.dart';

/// Converts absolute paths from other tools to paths relative to the root.
final class RootPaths {
  RootPaths(String root) : _roots = {_resolve(root), root};

  /// Both with and without symlinks resolved, because tools differ in which one
  /// they print.
  final Set<String> _roots;

  /// Separated by `/`. Outside the root, only the file name, to leave out the
  /// parts that depend on the environment.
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

  /// Rewrites absolute paths in [text], such as an error message: relative
  /// inside the root, only the file name outside it.
  String scrub(String text) {
    final forms = [
      for (final root in _roots)
        // If the root is the top of the file system, every `/` would match.
        if (p.dirname(root) != root) ...['${p.toUri(root)}', root],
    ]..sort((a, b) => b.length.compareTo(a.length));
    return hideAbsolutePaths(forms.fold(text, _removeRoot));
  }

  /// Leaves the root alone in the middle of another path (`/x/work/app`) and
  /// where it is only a prefix (`/work/app2`).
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
