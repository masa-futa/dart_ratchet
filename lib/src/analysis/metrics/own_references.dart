import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// Names in [method] that may refer to members of its own class.
///
/// Collects only the forms `x` and `this.x`, and leaves out an `x` that is
/// hidden by a parameter or a local variable. The result can include names that
/// are not in the class, such as top-level functions and types. The caller
/// filters them.
Set<String> ownReferences(MethodDeclaration method) {
  final collector = _Collector();
  collector.visitFunction(method.parameters, method.body);
  return collector.names;
}

/// Using a name before its declaration is a compile error, so names can be
/// hidden in the order they appear.
final class _Collector extends RecursiveAstVisitor<void> {
  final names = <String>{};
  final _scopes = <Set<String>>[];

  /// Default values are constants and cannot use instance members, so only the
  /// names of parameters matter.
  void visitFunction(FormalParameterList? parameters, FunctionBody body) =>
      _inScope(() {
        parameters?.parameters.map((p) => p.name).nonNulls.forEach(_hide);
        body.accept(this);
      });

  void _inScope(void Function() visit) {
    _scopes.add({});
    visit();
    _scopes.removeLast();
  }

  void _hide(Token name) => _scopes.last.add(name.lexeme);

  void _use(String name) {
    if (!_scopes.any((scope) => scope.contains(name))) names.add(name);
  }

  // Uses

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) => _use(node.name);

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) =>
      node.prefix.accept(this);

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.realTarget is ThisExpression) names.add(node.propertyName.name);
    node.target?.accept(this);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    switch (node.realTarget) {
      case null:
        _use(node.methodName.name);
      case ThisExpression():
        names.add(node.methodName.name);
      default:
        break;
    }
    node.target?.accept(this);
    node.argumentList.accept(this);
  }

  // Names that do not refer to the class's own members

  @override
  void visitDotShorthandInvocation(DotShorthandInvocation node) =>
      node.argumentList.accept(this);

  @override
  void visitDotShorthandPropertyAccess(DotShorthandPropertyAccess node) {}

  @override
  void visitDotShorthandConstructorInvocation(
    DotShorthandConstructorInvocation node,
  ) => node.argumentList.accept(this);

  @override
  void visitConstructorName(ConstructorName node) {}

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitComment(Comment node) {}

  // Declarations that hide names

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    _hide(node.name);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    _hide(node.name);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) =>
      _hide(node.name);

  @override
  void visitDeclaredIdentifier(DeclaredIdentifier node) => _hide(node.name);

  @override
  void visitCatchClauseParameter(CatchClauseParameter node) => _hide(node.name);

  // Scopes

  @override
  void visitFunctionExpression(FunctionExpression node) =>
      visitFunction(node.parameters, node.body);

  @override
  void visitBlock(Block node) => _inScope(() => super.visitBlock(node));

  @override
  void visitCatchClause(CatchClause node) =>
      _inScope(() => super.visitCatchClause(node));

  @override
  void visitForStatement(ForStatement node) =>
      _inScope(() => super.visitForStatement(node));

  @override
  void visitForElement(ForElement node) =>
      _inScope(() => super.visitForElement(node));

  /// In `for (final x in x)`, the `x` on the right is not hidden yet.
  @override
  void visitForEachPartsWithDeclaration(ForEachPartsWithDeclaration node) {
    node.iterable.accept(this);
    node.loopVariable.accept(this);
  }

  @override
  void visitForEachPartsWithPattern(ForEachPartsWithPattern node) {
    node.iterable.accept(this);
    node.pattern.accept(this);
  }

  @override
  void visitIfStatement(IfStatement node) => _visitIf(
    node.expression,
    node.caseClause,
    node.thenStatement,
    node.elseStatement,
  );

  @override
  void visitIfElement(IfElement node) => _visitIf(
    node.expression,
    node.caseClause,
    node.thenElement,
    node.elseElement,
  );

  /// Pattern variables are visible only in `when` and in the true branch.
  void _visitIf(
    Expression expression,
    CaseClause? caseClause,
    AstNode then,
    AstNode? otherwise,
  ) {
    expression.accept(this);
    _inScope(() {
      caseClause?.accept(this);
      then.accept(this);
    });
    otherwise?.accept(this);
  }

  @override
  void visitSwitchCase(SwitchCase node) =>
      _inScope(() => super.visitSwitchCase(node));

  @override
  void visitSwitchDefault(SwitchDefault node) =>
      _inScope(() => super.visitSwitchDefault(node));

  @override
  void visitSwitchPatternCase(SwitchPatternCase node) =>
      _inScope(() => super.visitSwitchPatternCase(node));

  @override
  void visitSwitchExpressionCase(SwitchExpressionCase node) =>
      _inScope(() => super.visitSwitchExpressionCase(node));
}
