import 'package:analyzer/dart/ast/ast.dart';

import '../../model/measurement.dart';
import '../../model/metric_descriptor.dart';
import '../metric.dart';
import '../source_file.dart';
import 'own_references.dart';

/// 凝集度(仕様 2.3)。
final class Lcom4 implements Metric {
  const Lcom4();

  static const _ignoreExtends = 'ignore-extends';
  static const _sharedFields = 'shared-fields';

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'lcom4',
    label: '凝集度(LCOM4)',
    kind: MetricKind.threshold,
    severity: Severity.warning,
    threshold: 1,
    // 実測で的外れな警告が多かった(docs/calibration.md)。
    enabledByDefault: false,
    options: {
      _ignoreExtends: ['StatelessWidget'],
      _sharedFields: ['state'],
    },
  );

  @override
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  ) sync* {
    final ignored = options[_ignoreExtends] ?? const [];
    final shared = options[_sharedFields] ?? const [];
    for (final node in file.unit.declarations) {
      final (name, members) = switch (node) {
        ClassDeclaration(:final namePart, :final body, :final extendsClause)
            when !ignored.contains(extendsClause?.superclass.name.lexeme) =>
          (
            namePart.typeName,
            _Members(body.members, shared, primary: namePart),
          ),
        MixinDeclaration(:final name, :final body) => (
          name,
          _Members(body.members, shared),
        ),
        _ => (null, null),
      };
      if (name == null || members == null) continue;
      final groups = members.groups();
      if (groups.isEmpty) continue;
      yield Measurement(
        metric: descriptor.id,
        file: file.path,
        symbol: name.lexeme,
        line: file.lineOf(name),
        startLine: file.startLineOf(node),
        value: groups.length,
        details: groups.length > 1 ? groups : const [],
      );
    }
  }
}

/// どのクラスにもあり、全フィールドを使いがちなので数えないメソッド。
const _dataMethods = {
  '==',
  'hashCode',
  'toString',
  'copyWith',
  'toJson',
  'props',
};

/// 1つのクラスのメンバー。
///
/// 名前だけで区別する。同名の getter と setter、フィールドとその setter は1つになる。
final class _Members {
  _Members(
    List<ClassMember> members,
    List<String> shared, {
    ClassNamePart? primary,
  }) {
    if (primary is PrimaryConstructorDeclaration) _addParameters(primary);
    members.forEach(_add);
    _shared.addAll(
      shared.where((n) => !_order.contains(n) && !_statics.contains(n)),
    );
    _order.addAll(_shared);
  }

  /// 宣言の順。宣言のない shared-fields は最後。
  final _order = <String>{};
  final _fields = <String>{};
  final _shared = <String>{};
  final _statics = <String>{};
  final _references = <String, Set<String>>{};

  /// getter と setter を除くメソッド。
  final _behaviors = <String>{};

  /// `final` か `var` の付いた引数はフィールドの宣言になる。
  void _addParameters(PrimaryConstructorDeclaration node) {
    for (final parameter in node.formalParameters.parameters) {
      if (parameter is! RegularFormalParameter) continue;
      if (parameter.finalKeyword == null && parameter.varKeyword == null) {
        continue;
      }
      if (parameter.name case final name?) _addField(name.lexeme);
    }
  }

  void _add(ClassMember member) {
    switch (member) {
      case FieldDeclaration(:final fields, :final isStatic):
        fields.variables
            .map((variable) => variable.name.lexeme)
            .forEach(isStatic ? _statics.add : _addField);
      case MethodDeclaration(isStatic: true, :final name):
        _statics.add(name.lexeme);
      case MethodDeclaration():
        _addMethod(member);
      default:
        break;
    }
  }

  void _addField(String name) {
    _order.add(name);
    _fields.add(name);
  }

  void _addMethod(MethodDeclaration node) {
    final name = _nameOf(node);
    if (node.body is EmptyFunctionBody || _dataMethods.contains(name)) return;
    _order.add(name);
    if (!node.isGetter && !node.isSetter) _behaviors.add(name);
    _references.putIfAbsent(name, () => {}).addAll(ownReferences(node));
  }

  /// 単項と二項の `-` は別のメソッド。
  String _nameOf(MethodDeclaration node) {
    final name = node.name.lexeme;
    final isUnary = node.parameters?.parameters.isEmpty ?? false;
    return name == '-' && isUnary ? 'unary-' : name;
  }

  /// データと振る舞いの両方を持つ塊だけを、1つの役割とみなす。
  ///
  /// 定数を返す getter や、フィールドを読むだけの getter は、分ける相手にならない。
  bool _isResponsibility(Set<String> group) =>
      group.any(_behaviors.contains) &&
      group.any((name) => _fields.contains(name) || _shared.contains(name));

  /// 塊ごとの名前を宣言の順に並べたもの。対象外のクラスでは空。
  List<String> groups() {
    final groups = _connect([
      for (final MapEntry(:key, :value) in _references.entries)
        {key, ...value.where(_order.contains)},
    ]).where(_isResponsibility).toList();
    int first(Set<String> group) => _order.toList().indexWhere(group.contains);
    groups.sort((a, b) => first(a).compareTo(first(b)));
    return [
      for (final group in groups) _order.where(group.contains).join(', '),
    ];
  }
}

/// 同じ名前を含む集合を、重なりがなくなるまでまとめる。
List<Set<String>> _connect(List<Set<String>> sets) {
  var groups = <Set<String>>[];
  for (final set in sets) {
    final merged = {...set};
    final apart = <Set<String>>[];
    for (final group in groups) {
      group.any(set.contains) ? merged.addAll(group) : apart.add(group);
    }
    groups = [...apart, merged];
  }
  return groups;
}
