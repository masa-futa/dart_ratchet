/// The URI of an import or export, and the names it passes on.
final class Link {
  const Link(this.uri, {this.shown, this.hidden = const {}, this.prefix});

  final String uri;

  /// The names in its `show`. Null if it has none.
  final Set<String>? shown;

  /// The names in its `hide`.
  final Set<String> hidden;

  /// The prefix of an import.
  final String? prefix;
}

/// What the dependencies between modules are computed from.
final class FileStructure {
  const FileStructure({
    required this.path,
    required this.imports,
    required this.exports,
    required this.parts,
    required this.isPart,
    required this.isReExportOnly,
    required this.declarations,
    required this.usedNames,
    required this.qualifiedNames,
    required this.types,
    required this.abstractTypes,
  });

  /// Path relative to the root, separated by `/`.
  final String path;

  /// URIs as written, including every branch of a conditional one.
  final List<Link> imports;
  final List<Link> exports;
  final List<String> parts;

  /// Whether it has a `part of` directive.
  final bool isPart;

  /// Whether it only passes on the declarations of other files.
  final bool isReExportOnly;

  /// Public names of the top-level declarations, each with the names that show
  /// its use: its own and, for an extension, those of its members.
  final Map<String, Set<String>> declarations;

  /// Every identifier in the declarations.
  final Set<String> usedNames;

  /// Every `a.b` in the declarations.
  final Set<String> qualifiedNames;

  /// Number of classes, mixins, enums and extension types.
  final int types;

  /// How many of [types] are `abstract` or `sealed` classes.
  final int abstractTypes;

  FileStructure withDeclarations(Map<String, Set<String>> more) =>
      FileStructure(
        path: path,
        imports: imports,
        exports: exports,
        parts: parts,
        isPart: isPart,
        isReExportOnly: isReExportOnly,
        declarations: mergeDeclarations([declarations, more]),
        usedNames: usedNames,
        qualifiedNames: qualifiedNames,
        types: types,
        abstractTypes: abstractTypes,
      );
}

Map<String, Set<String>> mergeDeclarations(
  Iterable<Map<String, Set<String>>> all,
) {
  final merged = <String, Set<String>>{};
  for (final declarations in all) {
    declarations.forEach((name, uses) => (merged[name] ??= {}).addAll(uses));
  }
  return merged;
}
