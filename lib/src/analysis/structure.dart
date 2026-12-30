import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

import '../model/file_structure.dart';
import 'source_file.dart';

FileStructure readStructure(SourceFile source) {
  final CompilationUnit(:directives, :declarations) = source.unit;
  final types = declarations.where(_isType);
  final exports = _uris(directives.whereType<ExportDirective>());
  return FileStructure(
    path: source.path,
    imports: _uris(directives.whereType<ImportDirective>()),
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
    declaredNames: {...declarations.expand(_declaredNames)},
    usedNames: _identifiers(source.unit),
    types: types.length,
    abstractTypes: types.where(_isAbstract).length,
  );
}

List<String> _uris(Iterable<NamespaceDirective> directives) => [
  for (final directive in directives) ...[
    ?directive.uri.stringValue,
    for (final configuration in directive.configurations)
      ?configuration.uri.stringValue,
  ],
];

/// Extensions are used through their members, so those count too.
Iterable<String> _declaredNames(CompilationUnitMember member) =>
    switch (member) {
      ClassDeclaration(:final namePart) ||
      EnumDeclaration(:final namePart) ||
      ExtensionTypeDeclaration(:final namePart) => [namePart.typeName.lexeme],
      TopLevelVariableDeclaration(:final variables) => [
        for (final variable in variables.variables) variable.name.lexeme,
      ],
      ExtensionDeclaration(:final name, :final body) => [
        ?name?.lexeme,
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

Set<String> _identifiers(CompilationUnit unit) {
  final names = <String>{};
  for (
    Token? token = unit.beginToken;
    token != null && !token.isEof;
    token = token.next
  ) {
    if (token.isIdentifier) names.add(token.lexeme);
  }
  return names;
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
