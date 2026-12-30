import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'source_file.dart';

/// 関数の1単位(仕様 2.1)。
final class FunctionUnit {
  const FunctionUnit({
    required this.symbol,
    required this.line,
    required this.startLine,
    required this.nodes,
    required this.hasBody,
    this.parameters,
  });

  final String symbol;
  final int line;
  final int startLine;

  /// 測る範囲。primary constructor は宣言と本体で2つになる。
  final List<AstNode> nodes;

  /// 抽象と external では false。
  final bool hasBody;

  /// 引数。getter と変数では null。
  final FormalParameterList? parameters;
}

List<FunctionUnit> collectFunctions(SourceFile file) {
  final collector = _Collector(file);
  file.unit.declarations.forEach(collector.addDeclaration);
  return collector.units;
}

final class _Collector {
  _Collector(this.file);

  final SourceFile file;
  final units = <FunctionUnit>[];
  final _counts = <String, int>{};

  void addDeclaration(CompilationUnitMember node) {
    switch (node) {
      case FunctionDeclaration():
        _add(
          node,
          symbol: node.isSetter ? '${node.name.lexeme}=' : node.name.lexeme,
          name: node.name,
          body: node.functionExpression.body,
          parameters: node.functionExpression.parameters,
        );
      case TopLevelVariableDeclaration():
        _addVariables(node, node.variables, owner: null);
      case ClassDeclaration():
        _addType(node, node.namePart, node.body.members);
      case EnumDeclaration():
        _addType(node, node.namePart, node.body.members);
      case ExtensionTypeDeclaration():
        _addType(node, node.namePart, node.body.members);
      case MixinDeclaration():
        _addMembers(node.body.members, node.name.lexeme);
      case ExtensionDeclaration():
        _addMembers(
          node.body.members,
          node.name?.lexeme ??
              'extension${node.typeParameters?.toSource() ?? ''}'
                  ' on ${node.onClause?.extendedType.toSource() ?? '?'}',
        );
      default:
        break;
    }
  }

  void _addType(
    AnnotatedNode node,
    ClassNamePart namePart,
    List<ClassMember> members,
  ) {
    final owner = namePart.typeName.lexeme;
    if (namePart is PrimaryConstructorDeclaration) {
      final body = members.whereType<PrimaryConstructorBody>().firstOrNull;
      _push(
        symbol: '$owner.${namePart.constructorName?.name.lexeme ?? 'new'}',
        line: file.lineOf(namePart.typeName),
        startLine: file.startLineOf(node),
        nodes: [namePart, ?body],
        hasBody: true,
        parameters: namePart.formalParameters,
      );
    }
    _addMembers(members, owner);
  }

  void _addMembers(List<ClassMember> members, String owner) {
    for (final member in members) {
      switch (member) {
        case MethodDeclaration():
          _add(
            member,
            symbol: '$owner.${_methodName(member)}',
            name: member.name,
            body: member.body,
            parameters: member.parameters,
          );
        case ConstructorDeclaration():
          _add(
            member,
            symbol: '$owner.${member.name?.lexeme ?? 'new'}',
            name: member.name ?? member.firstTokenAfterCommentAndMetadata,
            body: member.body,
            parameters: member.parameters,
            hasBody: member.externalKeyword == null,
          );
        case FieldDeclaration():
          _addVariables(member, member.fields, owner: owner);
        default:
          break;
      }
    }
  }

  String _methodName(MethodDeclaration node) {
    final name = node.name.lexeme;
    if (node.isSetter) return '$name=';
    final isUnary = node.parameters?.parameters.isEmpty ?? false;
    return node.isOperator && name == '-' && isUnary ? 'unary-' : name;
  }

  void _addVariables(
    AnnotatedNode node,
    VariableDeclarationList variables, {
    required String? owner,
  }) {
    for (final variable in variables.variables) {
      final initializer = variable.initializer;
      if (initializer == null || !_containsFunction(initializer)) continue;
      final name = variable.name.lexeme;
      _push(
        symbol: owner == null ? name : '$owner.$name',
        line: file.lineOf(variable.name),
        startLine: variable == variables.variables.first
            ? file.startLineOf(node)
            : file.lineOf(variable.name),
        // 1つだけの宣言では、名前より前の型や修飾子も測る。
        nodes: [variables.variables.length == 1 ? node : variable],
        hasBody: true,
      );
    }
  }

  void _add(
    AnnotatedNode node, {
    required String symbol,
    required Token name,
    required FunctionBody body,
    required FormalParameterList? parameters,
    bool? hasBody,
  }) => _push(
    symbol: symbol,
    line: file.lineOf(name),
    startLine: file.startLineOf(node),
    nodes: [node],
    hasBody: hasBody ?? body is! EmptyFunctionBody,
    parameters: parameters,
  );

  void _push({
    required String symbol,
    required int line,
    required int startLine,
    required List<AstNode> nodes,
    required bool hasBody,
    FormalParameterList? parameters,
  }) {
    final count = _counts.update(symbol, (n) => n + 1, ifAbsent: () => 1);
    units.add(
      FunctionUnit(
        symbol: count == 1 ? symbol : '$symbol#$count',
        line: line,
        startLine: startLine,
        nodes: nodes,
        hasBody: hasBody,
        parameters: parameters,
      ),
    );
  }
}

bool _containsFunction(Expression node) {
  final finder = _FunctionFinder();
  node.accept(finder);
  return finder.found;
}

final class _FunctionFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitFunctionExpression(FunctionExpression node) => found = true;
}
