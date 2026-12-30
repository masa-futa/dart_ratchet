import '../model/failure.dart';

/// ほかのツールが見つけた失敗の1件。
final class Problem {
  const Problem({
    required this.title,
    required this.message,
    this.file = '',
    this.line,
  });

  /// 診断の名前、またはテストの名前。
  final String title;

  final String message;

  /// ルートからの相対パス。分からなければ空。
  final String file;

  final int? line;

  /// 出力の並び。テストは並列に動き、終わる順が毎回変わる。
  static int compare(Problem a, Problem b) {
    for (final order in [
      a.file.compareTo(b.file),
      (a.line ?? 0).compareTo(b.line ?? 0),
      a.title.compareTo(b.title),
      a.message.compareTo(b.message),
    ]) {
      if (order != 0) return order;
    }
    return 0;
  }
}

/// [read] の形式の違いによる失敗を [RatchetException] にそろえる。
T readFormat<T>(T Function() read) {
  try {
    return read();
  } on FormatException catch (e) {
    throw RatchetException('JSON として読めません(${e.message})');
  } on TypeError {
    // 型の違いはキャストの失敗として現れる。
    throw const RatchetException('想定した形式ではありません');
  } on UnsupportedError {
    // `file://host/x` のような、パスに直せない URL。
    throw const RatchetException('パスに直せない URL が含まれています');
  } on ArgumentError {
    throw const RatchetException('知らない値が含まれています');
  }
}
