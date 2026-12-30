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
    final fields = _fields(
      (line: 1, node: root),
      '設定',
      const {'extends', 'paths', 'exclude', 'metrics'},
    );
    if (fields['extends'] case final field?
        when field.node.value != 'recommended') {
      _fail(field, 'extends に書けるのは recommended だけです');
    }
    return Config(
      paths: _maybe(fields['paths'], _paths),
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

  List<MetricSettings> _metrics(_Field field) {
    final ids = {for (final m in preset.metrics) m.descriptor.id};
    final fields = _fields(field, 'metrics', ids);
    return [
      for (final metric in preset.metrics)
        _maybe(fields[metric.descriptor.id], (f) => _metric(f, metric)) ??
            metric,
    ];
  }

  MetricSettings _metric(_Field field, MetricSettings base) {
    final descriptor = base.descriptor;
    if (field.node.value case final bool enabled) {
      return base.copyWith(enabled: enabled);
    }
    if (field.node is! YamlMap) {
      _fail(field, '${descriptor.id} には true、false、または設定を書いてください');
    }
    final hasThreshold = descriptor.kind == MetricKind.threshold;
    final fields = _fields(field, descriptor.id, {
      if (hasThreshold) 'threshold',
      'severity',
      ...descriptor.options.keys,
    });
    // 設定を書いた指標は、既定で無効でも測る。
    return base.copyWith(
      enabled: true,
      threshold: _maybe(fields['threshold'], _threshold),
      severity: _maybe(fields['severity'], _severity),
      options: {
        for (final MapEntry(:key, :value) in base.options.entries)
          key: _maybe(fields[key], (f) => _strings(f, key)) ?? value,
      },
    );
  }

  int _threshold(_Field field) => switch (field.node.value) {
    final int value when value >= 0 => value,
    _ => _fail(field, 'threshold は 0 以上の整数にしてください'),
  };

  Severity _severity(_Field field) =>
      Severity.values.asNameMap()[field.node.value] ??
      _fail(field, 'severity は error か warning にしてください');

  List<String> _paths(_Field field) {
    final paths = _strings(field, 'paths');
    if (paths.isEmpty || paths.any((path) => path.trim().isEmpty)) {
      _fail(field, 'paths には計測するパスを1つ以上書いてください');
    }
    return paths;
  }

  List<String> _globs(_Field field) {
    final patterns = _strings(field, 'exclude');
    for (final pattern in patterns) {
      if (_neverMatches.hasMatch(pattern)) {
        _fail(
          field,
          'exclude の "$pattern" はどのファイルにも当たりません。'
          'ルートからの相対パスで "lib/x/**" のように書いてください',
        );
      }
      try {
        // 照合して初めて分かる誤りもある。
        Glob(pattern, context: p.posix).matches('lib/a.dart');
      } on Object {
        _fail(field, 'exclude の "$pattern" は glob として読めません');
      }
    }
    return patterns;
  }

  List<String> _strings(_Field field, String key) {
    final node = field.node;
    if (node is YamlList && node.every((item) => item is String)) {
      return node.cast<String>().toList();
    }
    _fail(field, '$key には文字列のリストを書いてください');
  }

  /// キーを [allowed] と照らし、キーごとの値を返す。
  Map<String, _Field> _fields(
    _Field parent,
    String owner,
    Set<String> allowed,
  ) {
    final node = parent.node;
    if (node is! YamlMap) _fail(parent, '$owner は「キー: 値」の形で書いてください');
    final fields = <String, _Field>{};
    for (final MapEntry(:key, :value) in node.nodes.entries) {
      final keyNode = key as YamlNode;
      final field = (line: keyNode.span.start.line + 1, node: value);
      if (!allowed.contains(keyNode.value)) {
        _fail(
          field,
          '$owner に "${keyNode.value}" はありません'
          '(使えるもの: ${allowed.join(', ')})',
        );
      }
      fields['${keyNode.value}'] = field;
    }
    return fields;
  }

  Never _fail(_Field field, String message) =>
      throw RatchetException('$name:${field.line}: $message');
}

/// 値と、そのキーの行。エイリアスの値は、位置がアンカーの側になるため別に持つ。
typedef _Field = ({int line, YamlNode node});

/// 先頭の `./` と `/`、末尾の `/`、`\`。相対パスには現れない。
final _neverMatches = RegExp(r'^\.?/|/$|\\');

/// 書かれていないキーでは null。
T? _maybe<T>(_Field? field, T Function(_Field) read) =>
    field == null ? null : read(field);
