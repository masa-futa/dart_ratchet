import 'package:analyzer/dart/ast/token.dart';

import 'source_file.dart';

/// Every comment of [file] in order of appearance, with the token after it.
Iterable<(Token comment, Token next)> commentsOf(SourceFile file) sync* {
  for (Token? token = file.unit.beginToken; token != null;) {
    for (
      Token? comment = token.precedingComments;
      comment != null;
      comment = comment.next
    ) {
      yield (comment, token);
    }
    token = token.isEof ? null : token.next;
  }
}

/// The line of code that [comment] belongs to: its own line if there is code
/// before it, otherwise the line of the next code ([next]). Null if no code
/// follows.
int? codeLineOf(SourceFile file, Token comment, Token next) {
  final line = file.lineOf(comment);
  final previous = next.previous;
  if (previous != null &&
      previous.offset >= 0 &&
      file.lineAt(previous.end) == line) {
    return line;
  }
  return next.isEof ? null : file.lineOf(next);
}
