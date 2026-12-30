import 'package:dart_ratchet/src/config/config.dart';
import 'package:dart_ratchet/src/config/config_loader.dart';
import 'package:dart_ratchet/src/model/failure.dart';
import 'package:dart_ratchet/src/model/metric_descriptor.dart';
import 'package:test/test.dart';

const _descriptors = [
  MetricDescriptor(
    id: 'cyclomatic-complexity',
    label: '複雑度',
    kind: MetricKind.threshold,
    severity: Severity.error,
    threshold: 15,
  ),
  MetricDescriptor(
    id: 'max-nesting',
    label: 'ネスト',
    kind: MetricKind.threshold,
    severity: Severity.error,
    threshold: 4,
  ),
  MetricDescriptor(
    id: 'lcom4',
    label: 'LCOM4',
    kind: MetricKind.threshold,
    severity: Severity.warning,
    threshold: 1,
    enabledByDefault: false,
    options: {
      'ignore-extends': ['StatelessWidget'],
      'shared-fields': ['state'],
    },
  ),
  MetricDescriptor(
    id: 'null-assertion',
    label: '!',
    kind: MetricKind.increase,
    severity: Severity.warning,
  ),
];

Config _parse(String source) =>
    parseConfig(source, name: 'quality.yaml', descriptors: _descriptors);

void main() {
  test('差分だけを recommended に重ねる', () {
    final config = _parse('''
extends: recommended
paths: [lib, tool]
exclude:
  - "lib/legacy/**"
metrics:
  cyclomatic-complexity:
    threshold: 20
  max-nesting: false
  lcom4:
    severity: error
    shared-fields: [state, ref]
''');
    final [complexity, nesting, lcom4, assertion] = config.metrics;
    expect(complexity.threshold, 20);
    expect(complexity.severity, Severity.error);
    expect(nesting.enabled, isFalse);
    expect(lcom4.enabled, isTrue);
    expect(lcom4.threshold, 1);
    expect(lcom4.severity, Severity.error);
    expect(lcom4.options, {
      'ignore-extends': ['StatelessWidget'],
      'shared-fields': ['state', 'ref'],
    });
    expect(assertion.enabled, isTrue);
    expect(config.paths, ['lib', 'tool']);
    expect(config.exclude, ['**.g.dart', '**.freezed.dart', 'lib/legacy/**']);
  });

  test('既定で無効な指標は、書いたときだけ測る', () {
    bool enabled(String source) => _parse(source).metrics[2].enabled;
    expect(enabled(''), isFalse);
    expect(enabled('metrics: {lcom4: true}'), isTrue);
    expect(enabled('metrics: {lcom4: {threshold: 2}}'), isTrue);
    expect(enabled('metrics: {lcom4: false}'), isFalse);
  });

  test('空なら recommended のまま', () {
    expect(_parse('# コメントだけ').metrics.first.threshold, 15);
  });

  for (final (source, message) in [
    ('extends: strict', 'quality.yaml:1: extends'),
    ('\nmetric: {}', 'quality.yaml:2: 設定 に "metric" はありません'),
    ('metrics:\n  foo: false', 'quality.yaml:2: metrics に "foo" はありません'),
    ('metrics:\n  lcom4: 3', 'quality.yaml:2: lcom4 には'),
    ('metrics:\n  lcom4:\n    limit: 3', 'quality.yaml:3: lcom4 に "limit"'),
    ('metrics:\n  lcom4:\n    threshold: "3"', 'quality.yaml:3: threshold'),
    ('metrics:\n  lcom4:\n    threshold: -1', 'quality.yaml:3: threshold'),
    ('metrics:\n  lcom4:\n    severity: info', 'quality.yaml:3: severity'),
    (
      'metrics:\n  lcom4:\n    shared-fields: a',
      'quality.yaml:3: shared-fields',
    ),
    ('metrics:\n  null-assertion:\n    threshold: 1', 'に "threshold" はありません'),
    ('exclude: ["["]', 'glob として読めません'),
    ("exclude: ['{,lib/}a.dart']", 'glob として読めません'),
    ("exclude: ['./lib/**']", 'どのファイルにも当たりません'),
    ("exclude: ['/lib/**']", 'どのファイルにも当たりません'),
    ("exclude: ['lib/x/']", 'どのファイルにも当たりません'),
    (r"exclude: ['lib\**']", 'どのファイルにも当たりません'),
    ('paths: []', 'quality.yaml:1: paths'),
    ("paths: ['']", 'quality.yaml:1: paths'),
    ('exclude: &a [x]\nmetrics: *a', 'quality.yaml:2: metrics'),
    ('exclude: [1]', 'quality.yaml:1: exclude'),
    ('- a', 'quality.yaml:1: 設定 は'),
    ('a: [', 'YAML として読めません'),
  ]) {
    test('誤りを断る: ${source.replaceAll('\n', r'\n')}', () {
      expect(
        () => _parse(source),
        throwsA(
          isA<RatchetException>().having(
            (e) => e.message,
            'message',
            contains(message),
          ),
        ),
      );
    });
  }
}
