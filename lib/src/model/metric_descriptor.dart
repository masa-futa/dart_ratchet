/// 違反の決め方。
enum MetricKind {
  /// しきい値を超えたら違反。
  threshold,

  /// 基準より増えたら違反。
  increase,
}

enum Severity { error, warning }

/// 指標の名前と既定値。設定の検証と出力に使う。
final class MetricDescriptor {
  const MetricDescriptor({
    required this.id,
    required this.label,
    required this.kind,
    required this.severity,
    this.threshold,
    this.enabledByDefault = true,
    this.options = const {},
  });

  final String id;
  final String label;
  final MetricKind kind;
  final Severity severity;

  /// [MetricKind.threshold] の指標だけが持つ。
  final int? threshold;

  /// false なら、設定に書くか `--only` で選んだときだけ測る。
  final bool enabledByDefault;

  /// 指標に固有の設定の名前と既定値。値はすべて文字列のリスト。
  final Map<String, List<String>> options;
}
