import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../../model/metric_descriptor.dart';
import '../function_unit.dart';
import '../source_file.dart';
import 'function_metric.dart';

/// Cyclomatic complexity.
final class CyclomaticComplexity extends FunctionMetric {
  const CyclomaticComplexity();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'cyclomatic-complexity',
    label: 'Cyclomatic complexity',
    kind: MetricKind.threshold,
    severity: Severity.error,
    threshold: 15,
  );

  @override
  int? valueOf(FunctionUnit unit, SourceFile file) {
    if (!unit.hasBody) return null;
    final visitor = _BranchCounter();
    for (final node in unit.nodes) {
      node.accept(visitor);
    }
    return 1 + visitor.branches;
  }
}

final class _BranchCounter extends RecursiveAstVisitor<void> {
  int branches = 0;

  void _branch(AstNode node) {
    branches++;
    node.visitChildren(this);
  }

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitIfStatement(IfStatement node) => _branch(node);

  @override
  void visitIfElement(IfElement node) => _branch(node);

  @override
  void visitForStatement(ForStatement node) => _branch(node);

  @override
  void visitForElement(ForElement node) => _branch(node);

  @override
  void visitWhileStatement(WhileStatement node) => _branch(node);

  @override
  void visitDoStatement(DoStatement node) => _branch(node);

  @override
  void visitCatchClause(CatchClause node) => _branch(node);

  @override
  void visitConditionalExpression(ConditionalExpression node) => _branch(node);

  /// A `case` in the Dart 2 grammar.
  @override
  void visitSwitchCase(SwitchCase node) => _branch(node);

  @override
  void visitSwitchPatternCase(SwitchPatternCase node) =>
      _case(node, node.guardedPattern);

  @override
  void visitSwitchExpressionCase(SwitchExpressionCase node) =>
      _case(node, node.guardedPattern);

  /// A `_` with neither a type nor `when` is the same as `default`.
  void _case(AstNode node, GuardedPattern guarded) {
    final pattern = guarded.pattern;
    final isDefault =
        pattern is WildcardPattern &&
        pattern.type == null &&
        guarded.whenClause == null;
    if (!isDefault) branches++;
    node.visitChildren(this);
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    const branching = {
      TokenType.AMPERSAND_AMPERSAND,
      TokenType.BAR_BAR,
      TokenType.QUESTION_QUESTION,
    };
    if (branching.contains(node.operator.type)) branches++;
    node.visitChildren(this);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (node.operator.type == TokenType.QUESTION_QUESTION_EQ) branches++;
    node.visitChildren(this);
  }
}
