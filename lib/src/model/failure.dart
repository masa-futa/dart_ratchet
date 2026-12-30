/// 設定や実行の誤り。終了コード 2 で終わる。
final class RatchetException implements Exception {
  const RatchetException(this.message);

  final String message;

  @override
  String toString() => message;
}
