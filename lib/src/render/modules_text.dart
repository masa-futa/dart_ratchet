import '../model/modules.dart';
import 'plural.dart';
import 'printable.dart';

/// Text for people to read.
String renderModules(ModulesReport report) {
  final buffer = StringBuffer();
  for (final (index, m) in report.modules.indexed) {
    buffer.writeln(
      '${index + 1}. ${printable(m.path)}: ${counted(m.users, 'user')} × '
      '${counted(m.dependencies, 'dependency', plural: 'dependencies')} '
      '(instability ${_ratio(m.instability)}, '
      'abstractness ${_ratio(m.abstractness)}, '
      'distance ${_ratio(m.distance)})',
    );
  }
  if (report.modules.isEmpty) buffer.writeln('Every module only re-exports.');
  buffer
    ..writeln()
    ..writeln(
      'Measured ${counted(report.files, 'file')} '
      '(${report.excludedFiles} excluded) / '
      '${counted(report.moduleCount, 'module')} '
      '(${report.reExportOnly} more only re-export)',
    );
  return buffer.toString();
}

String _ratio(double? value) => value?.toStringAsFixed(2) ?? 'n/a';
