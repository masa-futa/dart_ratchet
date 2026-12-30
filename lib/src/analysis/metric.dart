import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import 'source_file.dart';

/// すべての指標が従うインターフェース。
///
/// 構文木だけから値を返す。しきい値との比較と除外は呼び出し側が行う。
abstract interface class Metric {
  MetricDescriptor get descriptor;

  /// [options] は [MetricDescriptor.options] のすべての名前を含む。
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  );
}
