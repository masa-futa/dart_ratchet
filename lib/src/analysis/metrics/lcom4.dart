import 'package:analyzer/dart/ast/ast.dart';

import '../../model/measurement.dart';
import '../../model/metric_descriptor.dart';
import '../metric.dart';
import '../source_file.dart';
import 'own_references.dart';

/// Cohesion (section 2.3 of the spec).
final class Lcom4 implements Metric {
  const Lcom4();

  static const _ignoreExtends = 'ignore-extends';
  static const _sharedFields = 'shared-fields';

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'lcom4',
    label: 'Cohesion (LCOM4)',
    kind: MetricKind.threshold,
    severity: Severity.warning,
    threshold: 1,
    // Produced many false alarms on real code (docs/calibration.md).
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

/// Methods that any class may have and that tend to use every field, so they do
/// not count.
const _dataMethods = {
  '==',
  'hashCode',
  'toString',
  'copyWith',
  'toJson',
  'props',
};

/// The members of one class.
///
/// Told apart by name only. A getter and setter with the same name are one
/// member, and so are a field and its setter.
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

  /// In declaration order. `shared-fields` that are not declared come last.
  final _order = <String>{};
  final _fields = <String>{};
  final _shared = <String>{};
  final _statics = <String>{};
  final _references = <String, Set<String>>{};

  /// Methods other than getters and setters.
  final _behaviors = <String>{};

  /// A parameter with `final` or `var` declares a field.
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

  /// Unary and binary `-` are different methods.
  String _nameOf(MethodDeclaration node) {
    final name = node.name.lexeme;
    final isUnary = node.parameters?.parameters.isEmpty ?? false;
    return name == '-' && isUnary ? 'unary-' : name;
  }

  /// Only a group with both data and behavior counts as a responsibility.
  ///
  /// A getter that returns a constant or just reads a field is nothing to split
  /// off.
  bool _isResponsibility(Set<String> group) =>
      group.any(_behaviors.contains) &&
      group.any((name) => _fields.contains(name) || _shared.contains(name));

  /// The names in each group, in declaration order. Empty for excluded classes.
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

/// Merges sets that share a name until none overlap.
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
