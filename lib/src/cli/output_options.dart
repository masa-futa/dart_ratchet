import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

void addOutputOptions(ArgParser parser) => parser
  ..addOption(
    'format',
    allowed: ['text', 'json'],
    defaultsTo: 'text',
    help: 'Output format.',
  )
  ..addOption(
    'output',
    abbr: 'o',
    help: 'File to write the result to. Defaults to stdout.',
  );

void addTopOption(ArgParser parser, {required String things}) => parser
    .addOption('top', defaultsTo: '10', help: 'Number of $things to show.');

extension OutputOptions on Command<int> {
  /// Writes to `--output` if given, otherwise to [out].
  void writeResult({
    required String Function() text,
    required String Function() json,
    required StringSink out,
    required String cwd,
  }) {
    final result = argResults!.option('format') == 'json' ? json() : text();
    if (argResults!.option('output') case final output?) {
      File(p.join(cwd, output)).writeAsStringSync(result);
    } else {
      out.write(result);
    }
  }

  int parseTop() {
    final top = int.tryParse(argResults!.option('top')!);
    if (top == null || top < 1) {
      usageException('--top must be an integer of 1 or more.');
    }
    return top;
  }
}
