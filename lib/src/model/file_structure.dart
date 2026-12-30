/// A URI, and the names in its `show`. Null if it passes on every name.
typedef Export = ({String uri, Set<String>? shown});

/// What the dependencies between modules are computed from.
final class FileStructure {
  const FileStructure({
    required this.path,
    required this.imports,
    required this.exports,
    required this.parts,
    required this.isPart,
    required this.isReExportOnly,
    required this.declaredNames,
    required this.usedNames,
    required this.types,
    required this.abstractTypes,
  });

  /// Path relative to the root, separated by `/`.
  final String path;

  /// URIs as written, including every branch of a conditional one.
  final List<String> imports;
  final List<Export> exports;
  final List<String> parts;

  /// Whether it has a `part of` directive.
  final bool isPart;

  /// Whether it only passes on the declarations of other files.
  final bool isReExportOnly;

  /// Public names of the top-level declarations and of the members of
  /// extensions.
  final Set<String> declaredNames;

  /// Every identifier in the declarations, and the names in each `show`.
  final Set<String> usedNames;

  /// Number of classes, mixins, enums and extension types.
  final int types;

  /// How many of [types] are `abstract` or `sealed` classes.
  final int abstractTypes;

  FileStructure withDeclaredNames(Set<String> names) => FileStructure(
    path: path,
    imports: imports,
    exports: exports,
    parts: parts,
    isPart: isPart,
    isReExportOnly: isReExportOnly,
    declaredNames: {...declaredNames, ...names},
    usedNames: usedNames,
    types: types,
    abstractTypes: abstractTypes,
  );
}
