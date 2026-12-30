import '../metric.dart';
import 'circular_dependency.dart';
import 'cyclomatic_complexity.dart';
import 'function_lines.dart';
import 'ignore_comment.dart';
import 'lcom4.dart';
import 'max_nesting.dart';
import 'parameter_count.dart';
import 'type_safety.dart';

/// Every metric, in output order.
const List<Metric> allMetrics = [
  CyclomaticComplexity(),
  MaxNesting(),
  FunctionLines(),
  ParameterCount(),
  NullAssertion(),
  TypeCast(),
  ExplicitDynamic(),
  IgnoreComment(),
  Lcom4(),
  CircularDependency(),
];
