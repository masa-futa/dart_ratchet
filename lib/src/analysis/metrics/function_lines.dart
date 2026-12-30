import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../../model/metric_descriptor.dart';
import '../function_unit.dart';
import '../source_file.dart';
import 'function_metric.dart';

/// Function length. Counts only lines that have a token.
final class FunctionLines extends FunctionMetric {
  const FunctionLines();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'function-lines',
    label: 'Function length',
    kind: MetricKind.threshold,
    severity: Severity.warning,
    threshold: 50,
  );

  @override
  int? valueOf(FunctionUnit unit, SourceFile file) {
    if (!unit.hasBody) return null;
    final lines = <int>{};
    for (final node in unit.nodes) {
      final annotations = _AnnotationFinder();
      node.accept(annotations);
      for (final token in _tokens(node, annotations.found)) {
        // A multi-line string counts every line it covers.
        for (
          var line = file.lineOf(token);
          line <= file.lineAt(token.end);
          line++
        ) {
          lines.add(line);
        }
      }
    }
    return lines.length;
  }
}

/// Yields the tokens of [node] in order, skipping annotations.
Iterable<Token> _tokens(AstNode node, Map<Token, Token> annotations) sync* {
  for (
    Token? token = node is AnnotatedNode
        ? node.firstTokenAfterCommentAndMetadata
        : node.beginToken;
    token != null && token.offset <= node.endToken.offset;
    token = token.next
  ) {
    if (annotations[token] case final last?) {
      token = last;
    } else {
      yield token;
    }
    if (token.next == token) return;
  }
}

/// Maps the first token of each annotation to its last.
final class _AnnotationFinder extends RecursiveAstVisitor<void> {
  final found = <Token, Token>{};

  @override
  void visitAnnotation(Annotation node) =>
      found[node.beginToken] = node.endToken;
}
