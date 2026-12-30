import '../model/metric_descriptor.dart';
import '../model/report.dart';
import 'printable.dart';

/// 人が読むテキスト。
String renderText(Report report) {
  final labels = {for (final m in report.metrics) m.id: m.label};
  final buffer = StringBuffer();
  for (final finding in report.findings.where((f) => !f.isExisting)) {
    final m = finding.measurement;
    final mark = finding.severity == Severity.error ? 'エラー' : '警告';
    final symbol = m.symbol.isEmpty ? '' : ' ${m.symbol}';
    final base = finding.baseline == null ? '' : '、基準 ${finding.baseline}';
    final limit = finding.threshold == null ? '' : '、上限 ${finding.threshold}';
    buffer.writeln(
      printable(
        '$mark ${m.file}:${m.line}$symbol: '
        '${labels[m.metric]} ${m.value}$limit$base [${m.metric}]',
      ),
    );
    for (final detail in m.details) {
      buffer.writeln('    $detail');
    }
  }
  if (buffer.isNotEmpty) buffer.writeln();

  final disabled = [
    for (final m in report.metrics)
      if (!m.enabled) m.id,
  ];
  buffer
    ..writeln(
      '${report.passed ? '合格' : '不合格'}: '
      'エラー ${report.errors}件、警告 ${report.warnings}件、'
      '既存の違反 ${report.existing}件',
    )
    ..writeln(
      '計測 ${report.files}ファイル(対象外 ${report.excludedFiles}ファイル)/ '
      '無効な指標: ${disabled.isEmpty ? 'なし' : disabled.join(', ')} / '
      '除外コメント: ${report.suppressions.length}件'
      '(外した計測 ${report.suppressed}件)',
    );
  if (report.improved > 0) {
    buffer.writeln(
      '基準より良くなった項目が ${report.improved}件あります。`dart_ratchet baseline` で基準を更新できます',
    );
  }
  return buffer.toString();
}
