import 'dart:convert';

import 'package:path/path.dart' as p;

import '../version.dart';
import 'file_structure.dart';

/// Finds the directory of the package named [name], as seen from [file].
typedef PackageLookup = String? Function(String name, {required String file});

/// A directory, and how it is connected to the others.
final class Module {
  const Module({
    required this.path,
    required this.files,
    required this.users,
    required this.dependencies,
    required this.types,
    required this.abstractTypes,
  });

  /// `.` for the root.
  final String path;
  final int files;

  /// Number of files outside the module that depend on it (Ca).
  final int users;

  /// Number of files outside the module that it depends on (Ce).
  final int dependencies;
  final int types;
  final int abstractTypes;

  double? get instability => _ratio(dependencies, users + dependencies);

  double? get abstractness => _ratio(abstractTypes, types);

  /// Distance from the main sequence.
  double? get distance => switch ((abstractness, instability)) {
    (final a?, final i?) => (a + i - 1).abs(),
    _ => null,
  };

  static double? _ratio(int part, int whole) =>
      whole == 0 ? null : part / whole;

  /// The most users × dependencies first, then the most users, then by path.
  static int compare(Module a, Module b) {
    final score = (b.users * b.dependencies).compareTo(
      a.users * a.dependencies,
    );
    if (score != 0) return score;
    final users = b.users.compareTo(a.users);
    return users != 0 ? users : a.path.compareTo(b.path);
  }
}

/// Groups [files] into modules, in the order of [Module.compare].
///
/// Modules that only re-export are not in the list, only in the count.
({List<Module> modules, int reExportOnly}) collectModules(
  List<FileStructure> files, {
  required PackageLookup findPackage,
}) {
  final graph = _Graph(files, findPackage);
  final members = <String, List<FileStructure>>{};
  final users = <String, Set<String>>{};
  final dependencies = <String, Set<String>>{};
  for (final file in files) {
    final module = graph.moduleOf(file.path);
    (members[module] ??= []).add(file);
    if (file.isReExportOnly) continue;
    for (final MapEntry(key: target, value: reachedFiles)
        in graph.dependenciesOf(file).entries) {
      final reached = reachedFiles.map(graph.moduleOf).toSet()..remove(module);
      if (reached.isEmpty) continue;
      (dependencies[module] ??= {}).add(target);
      for (final other in reached) {
        (users[other] ??= {}).add(file.path);
      }
    }
  }
  final modules = [
    for (final MapEntry(key: path, value: files) in members.entries)
      if (!files.every((file) => file.isReExportOnly))
        Module(
          path: path,
          files: files.length,
          users: users[path]?.length ?? 0,
          dependencies: dependencies[path]?.length ?? 0,
          types: files.fold(0, (sum, file) => sum + file.types),
          abstractTypes: files.fold(0, (sum, file) => sum + file.abstractTypes),
        ),
  ]..sort(Module.compare);
  return (modules: modules, reExportOnly: members.length - modules.length);
}

final class _Graph {
  _Graph(List<FileStructure> files, this._findPackage)
    : _files = {for (final file in files) file.path: file} {
    for (final file in files) {
      for (final part in targets(file, file.parts)) {
        if (_files[part]!.isPart) _libraries.putIfAbsent(part, () => file.path);
      }
    }
    for (final file in files) {
      final library = _libraryOf(file.path);
      (_declaredNames[library] ??= {}).addAll(file.declaredNames);
      (_usedNames[library] ??= {}).addAll(file.usedNames);
    }
  }

  final PackageLookup _findPackage;
  final Map<String, FileStructure> _files;

  /// The file that names each part.
  final _libraries = <String, String>{};

  /// The names that each library declares and uses, including its parts.
  final _declaredNames = <String, Set<String>>{};
  final _usedNames = <String, Set<String>>{};

  /// The files behind each one that only re-exports.
  final _behind = <String, Set<String>>{};

  /// A part belongs to the module of its library, wherever the part is.
  String moduleOf(String path) => p.posix.dirname(_libraryOf(path));

  String _libraryOf(String path) {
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
  /// on through it.
  Map<String, Set<String>> dependenciesOf(FileStructure file) {
    final dependencies = <String, Set<String>>{};
    void add(String uri, Set<String>? names) {
      for (final target in targets(file, [uri])) {
        (dependencies[target] ??= {}).addAll(_follow(target, names));
      }
    }

    final used = _usedNames[_libraryOf(file.path)];
    for (final uri in file.imports) {
      add(uri, used);
    }
    for (final (:uri, :shown) in file.exports) {
      add(uri, shown);
    }
    return dependencies;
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

/// The result of `modules`. doc/json-schema.md describes the JSON.
final class ModulesReport {
  const ModulesReport({
    required this.files,
    required this.excludedFiles,
    required this.moduleCount,
    required this.reExportOnly,
    required this.modules,
  });

  static const schemaVersion = 1;

  final int files;
  final int excludedFiles;

  /// Number of modules before `--top`, without the [reExportOnly] ones.
  final int moduleCount;

  /// Number of modules left out because they only re-export.
  final int reExportOnly;
  final List<Module> modules;

  /// JSON with a trailing newline.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(_toJson())}\n';

  Map<String, Object?> _toJson() => {
    'schemaVersion': schemaVersion,
    'tool': {'name': 'dart_ratchet', 'version': packageVersion},
    'files': files,
    'excludedFiles': excludedFiles,
    'moduleCount': moduleCount,
    'reExportOnly': reExportOnly,
    'modules': [
      for (final m in modules)
        {
          'module': m.path,
          'files': m.files,
          'users': m.users,
          'dependencies': m.dependencies,
          'types': m.types,
          'abstractTypes': m.abstractTypes,
          'instability': _round(m.instability),
          'abstractness': _round(m.abstractness),
          'distance': _round(m.distance),
        },
    ],
  };

  static double? _round(double? value) =>
      value == null ? null : double.parse(value.toStringAsFixed(4));
}
