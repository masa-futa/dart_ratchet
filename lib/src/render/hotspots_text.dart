import '../model/hotspots.dart';
import 'plural.dart';
import 'printable.dart';

/// Text for people to read.
String renderHotspots(HotspotsReport report) {
  final buffer = StringBuffer();
  for (final (index, h) in report.hotspots.indexed) {
    buffer.writeln(
      '${index + 1}. ${printable(h.file)}: score ${h.score} '
      '(${counted(h.changes, 'change')} × total complexity ${h.complexity})',
    );
  }
  if (report.hotspots.isEmpty) {
    buffer.writeln('No changed files contain functions.');
  }
  buffer
    ..writeln()
    ..writeln(
      'Measured ${counted(report.files, 'file')} '
      '(${report.excludedFiles} excluded) / '
      'Period: ${report.since == null ? 'all history' : 'since ${report.since}'}',
    );
  return buffer.toString();
}
