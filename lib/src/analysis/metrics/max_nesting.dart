import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../../model/metric_descriptor.dart';
import '../function_unit.dart';
import '../source_file.dart';
import 'function_metric.dart';

/// Nesting depth.
final class MaxNesting extends FunctionMetric {
  const MaxNesting();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'max-nesting',
    label: 'Nesting depth',
    kind: MetricKind.threshold,
    severity: Severity.error,
    threshold: 4,
  );

  @override
  int? valueOf(FunctionUnit unit, SourceFile file) {
    if (!unit.hasBody) return null;
    final visitor = _DepthFinder();
    for (final node in unit.nodes) {
      node.accept(visitor);
    }
    return visitor.deepest;
  }
}

final class _DepthFinder extends RecursiveAstVisitor<void> {
  int deepest = 0;
  int _depth = 0;

  void _nest(AstNode node) {
    _depth++;
    if (_depth > deepest) deepest = _depth;
    node.visitChildren(this);
    _depth--;
  }

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitIfStatement(IfStatement node) {
    // An `else if` looks as deep as the outer `if`, even with a label in
    // between.
    AstNode branch = node;
    while (branch.parent is LabeledStatement) {
      branch = branch.parent!;
    }
    final parent = branch.parent;
    final isElseIf = parent is IfStatement && parent.elseStatement == branch;
    isElseIf ? node.visitChildren(this) : _nest(node);
  }

  @override
  void visitIfElement(IfElement node) {
    final parent = node.parent;
    final isElseIf = parent is IfElement && parent.elseElement == node;
    isElseIf ? node.visitChildren(this) : _nest(node);
  }

  @override
  void visitForStatement(ForStatement node) => _nest(node);

  @override
  void visitForElement(ForElement node) => _nest(node);

  @override
  void visitWhileStatement(WhileStatement node) => _nest(node);

  @override
  void visitDoStatement(DoStatement node) => _nest(node);

  @override
  void visitSwitchStatement(SwitchStatement node) => _nest(node);

  @override
  void visitSwitchExpression(SwitchExpression node) => _nest(node);

  @override
  void visitTryStatement(TryStatement node) => _nest(node);
}
