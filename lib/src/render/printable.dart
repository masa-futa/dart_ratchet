/// 端末と CI のログに書ける1行にする。
///
/// ファイル名の改行などから、GitHub Actions のコマンド(行頭の `::`)を作れないようにする。
String printable(String text) => text.replaceAllMapped(
  RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]'),
  (match) => '\\u${match[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
);
