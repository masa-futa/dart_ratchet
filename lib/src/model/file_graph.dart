import 'package:path/path.dart' as p;

import 'file_structure.dart';

/// Finds the directory of the package named [name], as seen from [file].
typedef PackageLookup = String? Function(String name, {required String file});

/// The files, and how they lead to each other.
final class FileGraph {
  FileGraph(List<FileStructure> files, this._findPackage)
    : _files = {for (final file in files) file.path: file} {
    for (final file in files) {
      for (final part in targets(file, file.parts)) {
        if (_files[part]!.isPart) _libraries.putIfAbsent(part, () => file.path);
      }
    }
    for (final file in files) {
      final library = libraryOf(file.path);
      _declarations[library] = mergeDeclarations([
        ?_declarations[library],
        file.declarations,
      ]);
      (_usedNames[library] ??= {}).addAll(file.usedNames);
      (_qualifiedNames[library] ??= {}).addAll(file.qualifiedNames);
    }
    _declarations.forEach(
      (library, declarations) => _declaredNames[library] = {
        for (final uses in declarations.values) ...uses,
      },
    );
  }

  final PackageLookup _findPackage;
  final Map<String, FileStructure> _files;

  /// The file that names each part.
  final _libraries = <String, String>{};

  /// What each library declares and uses, including its parts.
  final _declarations = <String, Map<String, Set<String>>>{};
  final _declaredNames = <String, Set<String>>{};
  final _usedNames = <String, Set<String>>{};
  final _qualifiedNames = <String, Set<String>>{};

  /// The files behind each one that only re-exports.
  final _behind = <String, Set<String>>{};

  /// A part belongs to the module of its library, wherever the part is.
  String moduleOf(String path) => p.posix.dirname(libraryOf(path));

  String libraryOf(String path) {
    final seen = <String>{};
    var library = path;
    while (seen.add(library)) {
      library = _libraries[library] ?? library;
    }
    return library;
  }

  /// The measured files other than [file] that [uris] name.
  Set<String> targets(FileStructure file, List<String> uris) => {
    for (final uri in uris)
      if (_resolve(file.path, uri) case final path?
          when path != file.path && _files.containsKey(path))
        path,
  };

  /// The files that [file] imports or exports, each with the files it depends
  /// on through it. Unlike [usesOf], counts every import and export.
  Map<String, Set<String>> dependenciesOf(FileStructure file) {
    final dependencies = <String, Set<String>>{};
    void add(String uri, Set<String>? names) {
      for (final target in targets(file, [uri])) {
        (dependencies[target] ??= {}).addAll(_follow(target, names));
      }
    }

    final used = {
      ...?_usedNames[libraryOf(file.path)],
      for (final link in [...file.imports, ...file.exports]) ...?link.shown,
    };
    for (final Link(:uri) in file.imports) {
      add(uri, used);
    }
    for (final Link(:uri, :shown) in file.exports) {
      add(uri, shown);
    }
    return dependencies;
  }

  /// The libraries that declare a name used in [library], each with the names.
  ///
  /// An import has to make the name visible, directly or through exports.
  Map<String, Set<String>> usesOf(FileStructure library) {
    final path = library.path;
    final uses = <String, Set<String>>{};
    for (final link in library.imports) {
      bool isUsed(String name) => _declarations[path]!.containsKey(name)
          ? _qualifiedNames[path]!.contains('${link.prefix}.$name')
          : _usedNames[path]!.contains(name);

      for (final target in targets(library, [link.uri])) {
        for (final (declaring, filter) in _visibleThrough(target, link)) {
          final names = {
            for (final MapEntry(key: name, value: signs)
                in (_declarations[declaring] ?? const {}).entries)
              if (filter.passes(name)) ...signs.where(isUsed),
          };
          if (declaring != path && names.isNotEmpty) {
            (uses[declaring] ??= {}).addAll(names);
          }
        }
      }
    }
    return uses;
  }

  /// The files whose declarations [link] to [target] can make visible, each
  /// with what the combinators on the way let through.
  Iterable<(String, _Filter)> _visibleThrough(String target, Link link) sync* {
    final first = (target, _Filter.none.through(link));
    final seen = {'${first.$1} ${first.$2.key}'};
    final pending = [first];
    while (pending.isNotEmpty) {
      final (path, filter) = pending.removeLast();
      yield (path, filter);
      final file = _files[path]!;
      for (final export in file.exports) {
        final next = filter.through(export);
        for (final target in targets(file, [export.uri])) {
          if (seen.add('$target ${next.key}')) pending.add((target, next));
        }
      }
    }
  }

  /// [path] itself or, if it only re-exports, the files behind it that declare
  /// one of [names]. All of them if [names] is null.
  Iterable<String> _follow(String path, Set<String>? names) {
    if (!_files[path]!.isReExportOnly) return [path];
    final behind = _behind[path] ??= _filesBehind(path);
    if (names == null) return behind;
    return behind.where(
      (file) => _declaredNames[file]?.any(names.contains) ?? false,
    );
  }

  /// The files with declarations that [path] exports, through any number of
  /// other files.
  Set<String> _filesBehind(String path) {
    final seen = {path};
    final pending = [path];
    while (pending.isNotEmpty) {
      final file = _files[pending.removeLast()]!;
      pending.addAll(
        targets(file, [for (final e in file.exports) e.uri]).where(seen.add),
      );
    }
    return seen..removeWhere((path) => _files[path]!.isReExportOnly);
  }

  String? _resolve(String from, String text) {
    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    final List<String> segments;
    try {
      segments = uri.pathSegments;
    } on FormatException {
      return null;
    }
    if (segments.isEmpty || uri.path.startsWith('/')) return null;
    final directory = switch (uri.scheme) {
      '' => p.posix.dirname(from),
      'package' => switch (_findPackage(segments.first, file: from)) {
        final package? => p.posix.join(package, 'lib'),
        null => null,
      },
      _ => null,
    };
    if (directory == null) return null;
    return p.posix.normalize(
      p.posix.joinAll([
        directory,
        ...segments.skip(uri.scheme == 'package' ? 1 : 0),
      ]),
    );
  }
}

/// The names that a chain of imports and exports lets through.
final class _Filter {
  const _Filter(this.shown, this.hidden);

  static const none = _Filter(null, {});

  /// Null if every name except [hidden] passes. Otherwise [hidden] is empty.
  final Set<String>? shown;
  final Set<String> hidden;

  bool passes(String name) => shown?.contains(name) ?? !hidden.contains(name);

  _Filter through(Link link) => link.shown == null && shown == null
      ? _Filter(null, {...hidden, ...link.hidden})
      : _Filter({
          for (final name in link.shown ?? shown!)
            if (passes(name) && !link.hidden.contains(name)) name,
        }, const {});

  /// Equal for filters that let the same names through.
  String get key =>
      '${shown == null ? 'hide' : 'show'} '
      '${((shown ?? hidden).toList()..sort()).join(',')}';
}
