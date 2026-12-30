import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import 'source_file.dart';

/// The interface of every metric.
///
/// Derives values from the syntax tree only. The caller compares them with
/// thresholds and applies suppressions.
abstract interface class Metric {
  MetricDescriptor get descriptor;

  /// [options] contains every name in [MetricDescriptor.options].
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  );
}
