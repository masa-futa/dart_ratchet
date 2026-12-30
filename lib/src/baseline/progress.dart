import '../model/measurement.dart';
import 'reference.dart';

/// 今回の計測のうち、基準と比べるのに要るもの。
final class CurrentState {
  const CurrentState({
    required this.metrics,
    required this.values,
    required this.suppressed,
    required this.isOutOfScope,
  });

  /// 有効な指標。
  final Set<String> metrics;
  final Map<MeasurementKey, int> values;

  /// 除外コメントが効いたもの。値が下がっても、直したとはみなさない。
  final Set<MeasurementKey> suppressed;

  /// ファイルがあるのに測っていない。
  final bool Function(String file) isOutOfScope;
}

/// 基準の項目の変化の件数。
typedef Progress = ({int loosened, int improved, int dropped});

/// [baseline] の各項目を今の値と比べる。
///
/// `dropped` は、値が下がったのではなく測る対象から外れた項目。
/// 新しい基準の [next] を渡すと、増えた項目と、しきい値を緩めて消えた項目も数える。
Progress compareProgress(
  Reference baseline,
  CurrentState current, {
  Reference? next,
}) {
  var loosened = 0;
  var improved = 0;
  var dropped = 0;
  for (final MapEntry(:key, :value) in baseline.values.entries) {
    final now = current.values[key] ?? 0;
    if (_isDropped(key, current)) {
      dropped++;
    } else if (now < value) {
      improved++;
    } else if (now > value) {
      loosened++;
    } else if (next != null && next[key] == null) {
      dropped++;
    }
  }
  if (next != null) {
    loosened += next.values.keys.where((k) => baseline[k] == null).length;
  }
  return (loosened: loosened, improved: improved, dropped: dropped);
}

bool _isDropped(MeasurementKey key, CurrentState current) {
  final (metric, file, _) = key;
  return !current.metrics.contains(metric) ||
      current.suppressed.contains(key) ||
      current.isOutOfScope(file);
}
