import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// [method] の中で、自分のメンバーを指しうる名前。
///
/// `x` と `this.x` の形だけを集める。引数やローカル変数に隠れた `x` は含めない。
/// クラスにない名前(トップレベル関数や型)も混ざるので、呼び出し側で絞る。
Set<String> ownReferences(MethodDeclaration method) {
  final collector = _Collector();
  collector.visitFunction(method.parameters, method.body);
  return collector.names;
}

/// 宣言より前での使用はコンパイルエラーなので、名前は出てきた順に隠せばよい。
final class _Collector extends RecursiveAstVisitor<void> {
  final names = <String>{};
  final _scopes = <Set<String>>[];

  /// 既定値は定数で、インスタンスのメンバーを使えない。引数は名前だけを見る。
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

  // 使用

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) => _use(node.name);

  /// 分割代入 `(x, y) = ...` の `x`。
  @override
  void visitAssignedVariablePattern(AssignedVariablePattern node) =>
      _use(node.name.lexeme);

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

  // 自分のメンバーを指さない名前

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

  // 名前を隠す宣言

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

  // 名前の範囲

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

  /// `for (final x in x)` の右の `x` は、まだ隠れていない。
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

  /// パターン変数が見えるのは、`when` と真の側だけ。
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
