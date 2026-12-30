/// Makes [text] a single line that is safe in a terminal and in CI logs.
///
/// Without this, a file name with a line break could start a line with `::` and
/// so run a GitHub Actions command.
String printable(String text) => text.replaceAllMapped(
  RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]'),
  (match) => '\\u${match[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
);
