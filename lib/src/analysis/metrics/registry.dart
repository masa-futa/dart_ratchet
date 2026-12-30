import '../metric.dart';
import 'lcom4.dart';
import 'parameter_count.dart';

/// すべての指標。この順で出力する。
const List<Metric> allMetrics = [ParameterCount(), Lcom4()];
