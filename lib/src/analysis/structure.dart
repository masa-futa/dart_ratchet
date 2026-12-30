import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

import 'package:path/path.dart' as p;

import '../model/failure.dart';
import '../model/file_structure.dart';
import 'parser.dart';
import 'source_file.dart';

FileStructure readStructure(SourceFile source) {
  final CompilationUnit(:directives, :declarations) = source.unit;
  final types = declarations.where(_isType);
  final exports = [
    for (final directive in directives.whereType<ExportDirective>())
      for (final uri in _uris(directive)) (uri: uri, shown: _shown(directive)),
  ];
  return FileStructure(
    path: source.path,
    imports: [
      for (final directive in directives.whereType<ImportDirective>())
        ..._uris(directive),
    ],
    exports: exports,
    parts: [
      for (final part in directives.whereType<PartDirective>())
        ?part.uri.stringValue,
    ],
    isPart: directives.any((d) => d is PartOfDirective),
    isReExportOnly:
        declarations.isEmpty &&
        exports.isNotEmpty &&
        directives.every(
          (d) => d is LibraryDirective || d is NamespaceDirective,
        ),
    declaredNames: _publicNames(declarations),
    usedNames: {
      for (final directive in directives.whereType<NamespaceDirective>())
        ...?_shown(directive),
      ...declarations.expand(_identifiers),
    },
    types: types.length,
    abstractTypes: types.where(_isAbstract).length,
  );
}

/// Adds the names declared in parts that are not in [measured], such as
/// generated ones, because code that uses only those names uses the library.
FileStructure addUnmeasuredParts(
  FileStructure file, {
  required String root,
  required Set<String> measured,
  required LanguageVersions versions,
}) {
  final names = <String>{};
  for (final part in file.parts) {
    final path = p.posix.normalize(
      p.posix.join(p.posix.dirname(file.path), part),
    );
    final absolute = p.join(root, path);
    if (measured.contains(path) || !File(absolute).existsSync()) continue;
    try {
      final source = parseSource(
        path: path,
        content: File(absolute).readAsStringSync(),
        languageVersion: versions.forDirectory(p.dirname(absolute)),
      );
      names.addAll(_publicNames(source.unit.declarations));
    } on RatchetException {
      // Files that are not measured may have syntax errors.
    } on FileSystemException {
      // Nor do they have to be readable.
    }
  }
  return names.isEmpty ? file : file.withDeclaredNames(names);
}

List<String> _uris(NamespaceDirective directive) => [
  ?directive.uri.stringValue,
  for (final configuration in directive.configurations)
    ?configuration.uri.stringValue,
];

Set<String>? _shown(NamespaceDirective directive) {
  final shows = directive.combinators.whereType<ShowCombinator>();
  if (shows.isEmpty) return null;
  return {
    for (final show in shows)
      for (final name in show.shownNames) name.name,
  };
}

Set<String> _publicNames(Iterable<CompilationUnitMember> declarations) => {
  for (final name in declarations.expand(_declaredNames))
    if (!name.startsWith('_')) name,
};

/// Extensions are used through their members, so those count too, unless the
/// extension cannot be imported.
Iterable<String> _declaredNames(CompilationUnitMember member) =>
    switch (member) {
      ClassDeclaration(:final namePart) ||
      EnumDeclaration(:final namePart) ||
      ExtensionTypeDeclaration(:final namePart) => [namePart.typeName.lexeme],
      TopLevelVariableDeclaration(:final variables) => [
        for (final variable in variables.variables) variable.name.lexeme,
      ],
      ExtensionDeclaration(:final name?, :final body)
          when !name.lexeme.startsWith('_') =>
        [
          name.lexeme,
          for (final member in body.members)
            if (member is MethodDeclaration) member.name.lexeme,
        ],
      ClassTypeAlias(:final name) ||
      MixinDeclaration(:final name) ||
      FunctionDeclaration(:final name) ||
      FunctionTypeAlias(:final name) ||
      GenericTypeAlias(:final name) => [name.lexeme],
      _ => const [],
    };

Iterable<String> _identifiers(CompilationUnitMember member) sync* {
  // With a doc comment, member.beginToken is the comment.
  Token? token = member.metadata.isEmpty
      ? member.firstTokenAfterCommentAndMetadata
      : member.metadata.first.beginToken;
  while (token != null) {
    if (token.isIdentifier) yield token.lexeme;
    if (token == member.endToken) return;
    token = token.next;
  }
}

bool _isType(CompilationUnitMember member) => switch (member) {
  ClassDeclaration() ||
  ClassTypeAlias() ||
  MixinDeclaration() ||
  EnumDeclaration() ||
  ExtensionTypeDeclaration() => true,
  _ => false,
};

bool _isAbstract(CompilationUnitMember member) => switch (member) {
  ClassDeclaration(:final abstractKeyword, :final sealedKeyword) ||
  ClassTypeAlias(
    :final abstractKeyword,
    :final sealedKeyword,
  ) => (abstractKeyword ?? sealedKeyword) != null,
  _ => false,
};
