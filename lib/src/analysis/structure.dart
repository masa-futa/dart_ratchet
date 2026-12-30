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
      ..._links(directive),
  ];
  final used = <String>{};
  final qualified = <String>{};
  for (final declaration in declarations) {
    _collectNames(declaration, used, qualified);
  }
  return FileStructure(
    path: source.path,
    imports: [
      for (final directive in directives.whereType<ImportDirective>())
        ..._links(directive, prefix: directive.prefix?.name),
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
    declarations: _publicDeclarations(declarations),
    usedNames: used,
    qualifiedNames: qualified,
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
  final found = <Map<String, Set<String>>>[];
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
      found.add(_publicDeclarations(source.unit.declarations));
    } on RatchetException {
      // Files that are not measured may have syntax errors.
    } on FileSystemException {
      // Nor do they have to be readable.
    }
  }
  return found.isEmpty ? file : file.withDeclarations(mergeDeclarations(found));
}

/// One for each branch of a conditional import or export.
Iterable<Link> _links(NamespaceDirective directive, {String? prefix}) =>
    [
      ?directive.uri.stringValue,
      for (final configuration in directive.configurations)
        ?configuration.uri.stringValue,
    ].map(
      (uri) => Link(
        uri,
        shown: _shown(directive),
        hidden: {
          for (final hide in directive.combinators.whereType<HideCombinator>())
            for (final name in hide.hiddenNames) name.name,
        },
        prefix: prefix,
      ),
    );

Set<String>? _shown(NamespaceDirective directive) {
  final shows = directive.combinators.whereType<ShowCombinator>();
  if (shows.isEmpty) return null;
  return {
    for (final show in shows)
      for (final name in show.shownNames) name.name,
  };
}

Map<String, Set<String>> _publicDeclarations(
  Iterable<CompilationUnitMember> declarations,
) => mergeDeclarations([
  for (final declaration in declarations)
    for (final name in _declaredNames(declaration))
      if (!name.startsWith('_'))
        {
          name: {name, ..._extensionMembers(declaration)},
        },
]);

Iterable<String> _declaredNames(CompilationUnitMember member) =>
    switch (member) {
      ClassDeclaration(:final namePart) ||
      EnumDeclaration(:final namePart) ||
      ExtensionTypeDeclaration(:final namePart) => [namePart.typeName.lexeme],
      TopLevelVariableDeclaration(:final variables) => [
        for (final variable in variables.variables) variable.name.lexeme,
      ],
      ExtensionDeclaration(:final name) => [?name?.lexeme],
      ClassTypeAlias(:final name) ||
      MixinDeclaration(:final name) ||
      FunctionDeclaration(:final name) ||
      FunctionTypeAlias(:final name) ||
      GenericTypeAlias(:final name) => [name.lexeme],
      _ => const [],
    };

/// Extensions are used through their members, so those count too.
Iterable<String> _extensionMembers(CompilationUnitMember member) => [
  if (member case ExtensionDeclaration(:final body))
    for (final member in body.members)
      if (member is MethodDeclaration && !member.name.lexeme.startsWith('_'))
        member.name.lexeme,
];

void _collectNames(
  CompilationUnitMember member,
  Set<String> used,
  Set<String> qualified,
) {
  // With a doc comment, member.beginToken is the comment.
  Token? token = member.metadata.isEmpty
      ? member.firstTokenAfterCommentAndMetadata
      : member.metadata.first.beginToken;
  while (token != null) {
    if (token.isIdentifier) {
      used.add(token.lexeme);
      if (token.next?.type == TokenType.PERIOD) {
        if (token.next?.next case final name? when name.isIdentifier) {
          qualified.add('${token.lexeme}.${name.lexeme}');
        }
      }
    }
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
