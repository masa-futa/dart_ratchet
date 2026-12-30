import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../../model/metric_descriptor.dart';
import '../function_unit.dart';
import '../source_file.dart';
import 'function_metric.dart';

/// 関数の行数。トークンのある行だけを数える。
final class FunctionLines extends FunctionMetric {
  const FunctionLines();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'function-lines',
    label: '関数の行数',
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
        // 複数行の文字列は、占める行をすべて数える。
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

/// アノテーションを飛ばしながら [node] のトークンを順に返す。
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

/// アノテーションの最初のトークンから最後のトークンへの対応。
final class _AnnotationFinder extends RecursiveAstVisitor<void> {
  final found = <Token, Token>{};

  @override
  void visitAnnotation(Annotation node) =>
      found[node.beginToken] = node.endToken;
}
