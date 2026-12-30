import '../model/cycles.dart';
import 'plural.dart';
import 'printable.dart';

const _maxLoops = 5;
const _maxNames = 3;

/// Text for people to read.
String renderCycles(CyclesReport report) {
  final buffer = StringBuffer();
  for (final (index, cycle) in report.cycles.indexed) {
    if (index > 0) buffer.writeln();
    final shown = {for (final loop in cycle.loops) ...loop}.length;
    buffer.writeln(
      '${index + 1}. ${counted(cycle.files.length, 'file')}, '
      '${counted(cycle.loops.length, 'loop')}'
      '${shown < cycle.files.length ? ' through $shown of them' : ''}',
    );
    for (final (index, loop) in cycle.loops.take(_maxLoops).indexed) {
      if (index > 0) buffer.writeln();
      for (final (step, file) in loop.indexed) {
        final next = loop[(step + 1) % loop.length];
        buffer.writeln(
          '   ${step == 0 ? '' : '→ '}${printable(file)} uses '
          '${_names(cycle.uses[file]![next]!)}',
        );
      }
      buffer.writeln('   → ${printable(loop.first)}');
    }
    if (cycle.loops.length - _maxLoops case final rest when rest > 0) {
      buffer
        ..writeln()
        ..writeln('   and ${counted(rest, 'more loop')}');
    }
  }
  if (report.cycles.isEmpty) {
    buffer.writeln('No files depend on each other in a circle.');
  }
  buffer
    ..writeln()
    ..writeln(
      'Measured ${counted(report.files, 'file')} '
      '(${report.excludedFiles} excluded) / '
      '${counted(report.cycleCount, 'cycle')}',
    );
  return buffer.toString();
}

String _names(Set<String> names) {
  final sorted = names.toList()..sort();
  final rest = sorted.length - _maxNames;
  return '${sorted.take(_maxNames).map(printable).join(', ')}'
      '${rest > 0 ? ' and $rest more' : ''}';
}
