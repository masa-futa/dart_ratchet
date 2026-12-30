import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/line_info.dart';

import 'function_unit.dart';

/// 解析済みの1ファイル。
final class SourceFile {
  SourceFile({required this.path, required this.unit, required this.lineInfo});

  /// ルートからの相対パス。区切りは `/`。
  final String path;
  final CompilationUnit unit;
  final LineInfo lineInfo;

  /// 出現順の関数の単位。
  late final List<FunctionUnit> functions = collectFunctions(this);

  int lineOf(Token token) => lineAt(token.offset);

  int lineAt(int offset) => lineInfo.getLocation(offset).lineNumber;

  /// ドキュメントコメントを除く、宣言の最初の行。アノテーションは含む。
  int startLineOf(AnnotatedNode node) => lineOf(
    node.metadata.isEmpty
        ? node.firstTokenAfterCommentAndMetadata
        : node.metadata.first.beginToken,
  );
}
