import '../model/hotspots.dart';
import 'printable.dart';

/// 人が読むテキスト。
String renderHotspots(HotspotsReport report) {
  final buffer = StringBuffer();
  for (final (index, h) in report.hotspots.indexed) {
    buffer.writeln(
      '${index + 1}. ${printable(h.file)}: 得点 ${h.score}'
      '(変更 ${h.changes}回 × 複雑度の合計 ${h.complexity})',
    );
  }
  if (report.hotspots.isEmpty) buffer.writeln('変更された、関数のあるファイルはありません');
  buffer
    ..writeln()
    ..writeln(
      '計測 ${report.files}ファイル(対象外 ${report.excludedFiles}ファイル)/ '
      '期間: ${report.since == null ? '全履歴' : '${report.since} 以降'}',
    );
  return buffer.toString();
}
