import '../model/measurement.dart';
import 'reference.dart';

/// The parts of this run that are needed to compare it with the baseline.
final class CurrentState {
  const CurrentState({
    required this.metrics,
    required this.values,
    required this.suppressed,
    required this.isOutOfScope,
  });

  /// Metrics that are enabled.
  final Set<String> metrics;
  final Map<MeasurementKey, int> values;

  /// Affected by a suppression comment. A lower value here does not count as a
  /// fix.
  final Set<MeasurementKey> suppressed;

  /// Whether the file exists but was not measured.
  final bool Function(String file) isOutOfScope;
}

/// How many baseline entries changed, by kind.
typedef Progress = ({int loosened, int improved, int dropped});

/// Compares each entry in [baseline] with its current value.
///
/// `dropped` counts entries that are no longer measured, as opposed to entries
/// whose value went down. Pass the new baseline as [next] to also count entries
/// that were added, and entries that disappeared because a threshold was
/// loosened.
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
