import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../model/failure.dart';
import '../model/metric_descriptor.dart';
import 'config.dart';

/// `quality.yaml` の内容を `recommended` に重ねる(仕様 3)。
///
/// [name] は誤りの表示に使うファイル名。
Config parseConfig(
  String source, {
  required String name,
  required Iterable<MetricDescriptor> descriptors,
}) => _ConfigParser(name, Config.recommended(descriptors)).parse(source);

final class _ConfigParser {
  _ConfigParser(this.name, this.preset);

  final String name;
  final Config preset;

  Config parse(String source) {
    final root = _load(source);
    if (root.value == null) return preset;
    final fields = _fields(root, '設定', const {
      'extends',
      'paths',
      'exclude',
      'metrics',
    });
    if (fields['extends'] case final node? when node.value != 'recommended') {
      _fail(node, 'extends に書けるのは recommended だけです');
    }
    return Config(
      paths: _maybe(fields['paths'], (n) => _strings(n, 'paths')),
      exclude: [...preset.exclude, ...?_maybe(fields['exclude'], _globs)],
      metrics: _maybe(fields['metrics'], _metrics) ?? preset.metrics,
    );
  }

  YamlNode _load(String source) {
    try {
      return loadYamlNode(source);
    } on YamlException catch (e) {
      final line = e.span == null ? '' : ':${e.span!.start.line + 1}';
      throw RatchetException('$name$line: YAML として読めません: ${e.message}');
    }
  }

  List<MetricSettings> _metrics(YamlNode node) {
    final ids = {for (final m in preset.metrics) m.descriptor.id};
    final fields = _fields(node, 'metrics', ids);
    return [
      for (final metric in preset.metrics)
        _maybe(fields[metric.descriptor.id], (n) => _metric(n, metric)) ??
            metric,
    ];
  }

  MetricSettings _metric(YamlNode node, MetricSettings base) {
    final descriptor = base.descriptor;
    if (node.value case final bool enabled) {
      return base.copyWith(enabled: enabled);
    }
    if (node is! YamlMap) {
      _fail(node, '${descriptor.id} には true、false、または設定を書いてください');
    }
    final hasThreshold = descriptor.kind == MetricKind.threshold;
    final fields = _fields(node, descriptor.id, {
      if (hasThreshold) 'threshold',
      'severity',
      ...descriptor.options.keys,
    });
    return base.copyWith(
      threshold: _maybe(fields['threshold'], _threshold),
      severity: _maybe(fields['severity'], _severity),
      options: {
        for (final MapEntry(:key, :value) in base.options.entries)
          key: _maybe(fields[key], (n) => _strings(n, key)) ?? value,
      },
    );
  }

  int _threshold(YamlNode node) => switch (node.value) {
    final int value when value >= 0 => value,
    _ => _fail(node, 'threshold は 0 以上の整数にしてください'),
  };

  Severity _severity(YamlNode node) =>
      Severity.values.asNameMap()[node.value] ??
      _fail(node, 'severity は error か warning にしてください');

  List<String> _globs(YamlNode node) {
    final patterns = _strings(node, 'exclude');
    for (final pattern in patterns) {
      try {
        Glob(pattern, context: p.posix);
      } on FormatException catch (e) {
        _fail(node, 'exclude の "$pattern" は glob として読めません: ${e.message}');
      }
    }
    return patterns;
  }

  List<String> _strings(YamlNode node, String key) {
    if (node is! YamlList) _fail(node, '$key には文字列のリストを書いてください');
    return [
      for (final item in node.nodes)
        if (item.value case final String value)
          value
        else
          _fail(item, '$key には文字列のリストを書いてください'),
    ];
  }

  /// キーを [allowed] と照らし、キーごとの値を返す。
  Map<String, YamlNode> _fields(
    YamlNode node,
    String owner,
    Set<String> allowed,
  ) {
    if (node is! YamlMap) _fail(node, '$owner は「キー: 値」の形で書いてください');
    final fields = <String, YamlNode>{};
    for (final MapEntry(:key, :value) in node.nodes.entries) {
      final keyNode = key as YamlNode;
      if (!allowed.contains(keyNode.value)) {
        _fail(
          keyNode,
          '$owner に "${keyNode.value}" はありません'
          '(使えるもの: ${allowed.join(', ')})',
        );
      }
      fields['${keyNode.value}'] = value;
    }
    return fields;
  }

  Never _fail(YamlNode node, String message) =>
      throw RatchetException('$name:${node.span.start.line + 1}: $message');
}

/// 書かれていないキーでは null。
T? _maybe<T>(YamlNode? node, T Function(YamlNode) read) =>
    node == null ? null : read(node);
