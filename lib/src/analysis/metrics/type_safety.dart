import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../../model/measurement.dart';
import '../../model/metric_descriptor.dart';
import '../metric.dart';
import '../source_file.dart';

/// Number of tokens of one kind in a file. Yields no measurement if there are
/// none.
abstract base class _OccurrenceMetric implements Metric {
  const _OccurrenceMetric();

  void collect(CompilationUnit unit, void Function(Token) add);

  @override
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  ) sync* {
    final lines = <int>[];
    collect(file.unit, (token) => lines.add(file.lineOf(token)));
    if (lines.isEmpty) return;
    lines.sort();
    yield Measurement(
      metric: descriptor.id,
      file: file.path,
      line: lines.first,
      value: lines.length,
      occurrences: lines,
    );
  }
}

/// Number of `!`.
final class NullAssertion extends _OccurrenceMetric {
  const NullAssertion();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'null-assertion',
    label: 'Null assertions (`!`)',
    kind: MetricKind.increase,
    severity: Severity.warning,
  );

  @override
  void collect(CompilationUnit unit, void Function(Token) add) =>
      unit.accept(_NullAssertionVisitor(add));
}

final class _NullAssertionVisitor extends RecursiveAstVisitor<void> {
  _NullAssertionVisitor(this.add);

  final void Function(Token) add;

  @override
  void visitPostfixExpression(PostfixExpression node) {
    if (node.operator.type == TokenType.BANG) add(node.operator);
    super.visitPostfixExpression(node);
  }

  @override
  void visitNullAssertPattern(NullAssertPattern node) {
    add(node.operator);
    super.visitNullAssertPattern(node);
  }
}

/// Number of `as`.
final class TypeCast extends _OccurrenceMetric {
  const TypeCast();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'type-cast',
    label: 'Casts (`as`)',
    kind: MetricKind.increase,
    severity: Severity.warning,
  );

  @override
  void collect(CompilationUnit unit, void Function(Token) add) =>
      unit.accept(_TypeCastVisitor(add));
}

final class _TypeCastVisitor extends RecursiveAstVisitor<void> {
  _TypeCastVisitor(this.add);

  final void Function(Token) add;

  @override
  void visitAsExpression(AsExpression node) {
    add(node.asOperator);
    super.visitAsExpression(node);
  }

  @override
  void visitCastPattern(CastPattern node) {
    add(node.asToken);
    super.visitCastPattern(node);
  }
}

/// Number of explicitly written `dynamic`.
final class ExplicitDynamic extends _OccurrenceMetric {
  const ExplicitDynamic();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'explicit-dynamic',
    label: 'Explicit `dynamic`',
    kind: MetricKind.increase,
    severity: Severity.warning,
  );

  @override
  void collect(CompilationUnit unit, void Function(Token) add) =>
      unit.accept(_ExplicitDynamicVisitor(add));
}

final class _ExplicitDynamicVisitor extends RecursiveAstVisitor<void> {
  _ExplicitDynamicVisitor(this.add);

  final void Function(Token) add;

  @override
  void visitNamedType(NamedType node) {
    if (node.name.lexeme == 'dynamic') add(node.name);
    super.visitNamedType(node);
  }
}
