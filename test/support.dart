import 'dart:io';

import 'package:dart_ratchet/src/analysis/metric.dart';
import 'package:dart_ratchet/src/analysis/parser.dart';
import 'package:dart_ratchet/src/analysis/source_file.dart';
import 'package:dart_ratchet/src/cli/runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

SourceFile parse(String content, {String path = 'lib/a.dart'}) =>
    parseSource(path: path, content: content);

/// Value by symbol.
Map<String, int> measure(
  Metric metric,
  String content, {
  Map<String, List<String>> options = const {},
}) => {
  for (final m in metric.measure(parse(content), {
    ...metric.descriptor.options,
    ...options,
  }))
    m.symbol: m.value,
};

/// A project in a temporary directory.
final class TestProject {
  TestProject(Map<String, String> files)
    : root = Directory.systemTemp.createTempSync('dart_ratchet_test_') {
    addTearDown(() => root.deleteSync(recursive: true));
    files.forEach(write);
  }

  final Directory root;

  void write(String path, String content) => File(p.join(root.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(content);

  void delete(String path) => File(p.join(root.path, path)).deleteSync();

  String read(String path) => File(p.join(root.path, path)).readAsStringSync();

  Future<({int code, String out, String err})> run(
    List<String> arguments, {
    String from = '.',
  }) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runCli(
      arguments,
      out: out,
      err: err,
      workingDirectory: p.normalize(p.join(root.path, from)),
    );
    return (code: code, out: out.toString(), err: err.toString());
  }
}
