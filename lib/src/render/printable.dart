/// 端末と CI のログに書ける1行にする。
///
/// ファイル名の改行などから、GitHub Actions のコマンド(行頭の `::`)を作れないようにする。
String printable(String text) => text.replaceAllMapped(
  RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]'),
  (match) => '\\u${match[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
);

// 行をずらす。

/// Action の動作を確かめるための、わざと複雑な関数。マージしない。
int demo(int a) {
  if (a == 1) return 1;
  if (a == 2) return 2;
  if (a == 3) return 3;
  if (a == 4) return 4;
  if (a == 5) return 5;
  if (a == 6) return 6;
  if (a == 7) return 7;
  if (a == 8) return 8;
  if (a == 9) return 9;
  if (a == 10) return 10;
  if (a == 11) return 11;
  if (a == 12) return 12;
  if (a == 13) return 13;
  if (a == 14) return 14;
  if (a == 15) return 15;
  if (a == 16) return 16;
  if (a == 17) return 17;
  return 0;
}
