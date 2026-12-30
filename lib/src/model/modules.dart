import 'dart:convert';

import '../version.dart';
import 'file_graph.dart';
import 'file_structure.dart';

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
  final graph = FileGraph(files, findPackage);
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
