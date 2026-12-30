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

  /// Every declared top-level name.
  late final Set<String> _allDeclared = {
    for (final declarations in _declarations.values) ...declarations.keys,
  };

  /// The names of the extensions that have a member with each name.
  late final Map<String, Set<String>> _extensionsWith = _indexMembers();
  final _exports = <String, List<(Link, String)>>{};

  Map<String, Set<String>> _indexMembers() {
    final index = <String, Set<String>>{};
    for (final declarations in _declarations.values) {
      declarations.forEach((name, signs) {
        for (final sign in signs) {
          if (sign != name) (index[sign] ??= {}).add(name);
        }
      });
    }
    return index;
  }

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
    final uses = <String, Set<String>>{};
    for (final link in library.imports) {
      final names = _through(link, _namesUsed(library.path, link.prefix));
      for (final target in targets(library, [link.uri])) {
        _declaring(target, names).forEach((declaring, found) {
          if (declaring == library.path) return;
          final signs = _signs(library.path, link.prefix, declaring, found);
          // Another declaration can share its name with a used extension.
          if (signs.isEmpty) return;
          (uses[declaring] ??= {}).addAll(signs);
        });
      }
    }
    return uses;
  }

  /// The top-level names, declared anywhere, that the code of [library] uses if
  /// an import with [prefix] makes them visible.
  Set<String> _namesUsed(String library, String? prefix) => {
    for (final name in _usedNames[library] ?? const <String>{}) ...[
      if (_allDeclared.contains(name) && _isUsed(name, library, prefix)) name,
      ...?_extensionsWith[name],
    ],
  };

  /// Whether [library] uses the top-level [name] of another file. Without a
  /// prefix, its own declaration would be meant.
  bool _isUsed(String name, String library, String? prefix) => prefix == null
      ? _usedNames[library]!.contains(name) &&
            !_declarations[library]!.containsKey(name)
      : _qualifiedNames[library]!.contains('$prefix.$name');

  /// What shows that [library] uses [names] of [declaring]. The members of an
  /// extension are used without a prefix, and top-level names do not hide them.
  Set<String> _signs(
    String library,
    String? prefix,
    String declaring,
    Set<String> names,
  ) => {
    for (final name in names) ...[
      if (_isUsed(name, library, prefix)) name,
      for (final sign in _declarations[declaring]![name]!)
        if (sign != name && _usedNames[library]!.contains(sign)) sign,
    ],
  };

  /// The files that declare one of [names] and are [path] itself or behind its
  /// exports. Looks for each name in each file only once.
  Map<String, Set<String>> _declaring(String path, Set<String> names) {
    final found = <String, Set<String>>{};
    final seen = <String, Set<String>>{};
    final pending = [(path, names)];
    while (pending.isNotEmpty) {
      final (path, names) = pending.removeLast();
      final before = seen[path] ??= {};
      final wanted = names.where(before.add).toSet();
      if (wanted.isEmpty) continue;
      final here = wanted.where((_declarations[path] ?? const {}).containsKey);
      if (here.isNotEmpty) (found[path] ??= {}).addAll(here);
      for (final (link, target) in _exportsOf(path)) {
        pending.add((target, _through(link, wanted)));
      }
    }
    return found;
  }

  List<(Link, String)> _exportsOf(String path) => _exports[path] ??= [
    for (final link in _files[path]!.exports)
      for (final target in targets(_files[path]!, [link.uri])) (link, target),
  ];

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

/// Those of [names] that [link] passes on.
Set<String> _through(Link link, Set<String> names) =>
    link.shown == null && link.hidden.isEmpty
    ? names
    : {
        for (final name in names)
          if (link.shown?.contains(name) ?? true)
            if (!link.hidden.contains(name)) name,
      };
