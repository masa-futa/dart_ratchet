import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/line_info.dart';

import 'function_unit.dart';

/// A parsed file.
final class SourceFile {
  SourceFile({required this.path, required this.unit, required this.lineInfo});

  /// Path relative to the root, separated by `/`.
  final String path;
  final CompilationUnit unit;
  final LineInfo lineInfo;

  /// Functions in order of appearance.
  late final List<FunctionUnit> functions = collectFunctions(this);

  int lineOf(Token token) => lineAt(token.offset);

  int lineAt(int offset) => lineInfo.getLocation(offset).lineNumber;

  /// First line of the declaration, including annotations but not doc comments.
  int startLineOf(AnnotatedNode node) => lineOf(
    node.metadata.isEmpty
        ? node.firstTokenAfterCommentAndMetadata
        : node.metadata.first.beginToken,
  );
}
