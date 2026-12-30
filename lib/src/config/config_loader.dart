import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../model/failure.dart';
import '../model/metric_descriptor.dart';
import 'config.dart';

/// Applies the contents of `quality.yaml` on top of `recommended` (section 3 of
/// the spec).
///
/// [name] is the file name to show in errors.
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
      'the config',
      const {'extends', 'paths', 'exclude', 'metrics'},
    );
    if (fields['extends'] case final field?
        when field.node.value != 'recommended') {
      _fail(field, 'extends must be recommended');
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
      throw RatchetException('$name$line: not valid YAML: ${e.message}');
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
      _fail(field, '${descriptor.id} must be true, false or a map of settings');
    }
    final hasThreshold = descriptor.kind == MetricKind.threshold;
    final fields = _fields(field, descriptor.id, {
      if (hasThreshold) 'threshold',
      'severity',
      ...descriptor.options.keys,
    });
    // Writing settings for a metric enables it, even if it is off by default.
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
    _ => _fail(field, 'threshold must be an integer of 0 or more'),
  };

  Severity _severity(_Field field) =>
      Severity.values.asNameMap()[field.node.value] ??
      _fail(field, 'severity must be error or warning');

  List<String> _paths(_Field field) {
    final paths = _strings(field, 'paths');
    if (paths.isEmpty || paths.any((path) => path.trim().isEmpty)) {
      _fail(field, 'paths must list at least one path to measure');
    }
    return paths;
  }

  List<String> _globs(_Field field) {
    final patterns = _strings(field, 'exclude');
    for (final pattern in patterns) {
      if (_neverMatches.hasMatch(pattern)) {
        _fail(
          field,
          'exclude pattern "$pattern" can never match a file. '
          'Write it relative to the root, like "lib/x/**"',
        );
      }
      try {
        // Some mistakes only show up when matching.
        Glob(pattern, context: p.posix).matches('lib/a.dart');
      } on Object {
        _fail(field, 'exclude pattern "$pattern" is not a valid glob');
      }
    }
    return patterns;
  }

  List<String> _strings(_Field field, String key) {
    final node = field.node;
    if (node is YamlList && node.every((item) => item is String)) {
      return node.cast<String>().toList();
    }
    _fail(field, '$key must be a list of strings');
  }

  /// Checks the keys against [allowed] and returns the value for each key.
  Map<String, _Field> _fields(
    _Field parent,
    String owner,
    Set<String> allowed,
  ) {
    final node = parent.node;
    if (node is! YamlMap) {
      _fail(parent, '$owner must be a map of keys to values');
    }
    final fields = <String, _Field>{};
    for (final MapEntry(:key, :value) in node.nodes.entries) {
      final keyNode = key as YamlNode;
      final field = (line: keyNode.span.start.line + 1, node: value);
      if (!allowed.contains(keyNode.value)) {
        _fail(
          field,
          'unknown key "${keyNode.value}" in $owner '
          '(available: ${allowed.join(', ')})',
        );
      }
      fields['${keyNode.value}'] = field;
    }
    return fields;
  }

  Never _fail(_Field field, String message) =>
      throw RatchetException('$name:${field.line}: $message');
}

/// A value and the line of its key. The line is kept separately because the
/// position of an aliased value is that of its anchor.
typedef _Field = ({int line, YamlNode node});

/// A leading `./` or `/`, a trailing `/`, or a `\`. None of these appear in
/// relative paths.
final _neverMatches = RegExp(r'^\.?/|/$|\\');

/// Null if the key is not present.
T? _maybe<T>(_Field? field, T Function(_Field) read) =>
    field == null ? null : read(field);
