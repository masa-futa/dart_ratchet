import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../external/analyze_output.dart';
import '../external/root_paths.dart';
import '../external/test_output.dart';
import '../model/failure.dart';
import '../model/report.dart';
import '../render/summary.dart';
import 'root.dart';
import 'runner.dart';

final class ReportCommand extends Command<int> {
  ReportCommand({required this.out, required this.cwd}) {
    argParser
      ..addOption('input', help: 'Output of check --format json. Required.')
      ..addOption('analyze', help: 'Output of dart analyze --format=json.')
      ..addOption(
        'tests',
        help: 'Output of dart test --file-reporter json:<file>.',
      )
      ..addOption(
        'arch-tests',
        help:
            'Output of the tests for the dependency rules, in the same format '
            'as --tests.',
      )
      ..addOption(
        'root',
        help:
            'Directory that paths are relative to. Defaults to the nearest '
            'ancestor with a config or baseline file.',
      )
      ..addOption(
        'id',
        help:
            'Tells apart several summaries on the same PR, for example by '
            'package path.',
      )
      ..addOption(
        'output',
        abbr: 'o',
        help: 'File to write the summary to. Defaults to stdout.',
      )
      ..addOption(
        'annotations',
        help: 'File to write the comments for lines in the diff to, as JSON.',
      );
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'report';

  @override
  String get description =>
      'Combine the results of all checks into one Markdown summary. '
      'Exits with code 1 if any check failed.';

  @override
  String get invocation =>
      'dart_ratchet report --input <JSON from check> [arguments]';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.option('input') == null) usageException('--input is required.');
    if (args.rest.isNotEmpty) {
      usageException('Unexpected arguments: ${args.rest.join(' ')}');
    }

    final paths = RootPaths(
      resolveRoot(cwd: cwd, explicit: args.option('root')),
    );
    final failures = <String>[];
    final checks = _checks(paths, failures);
    _write(checks);
    // Even if some input is unreadable, write the summary before exiting so
    // that the PR does not keep an outdated one.
    if (failures.isNotEmpty) throw RatchetException(failures.join(' / '));
    return checks.every((c) => c.passed)
        ? ExitCodes.passed
        : ExitCodes.violation;
  }

  List<SummaryCheck> _checks(RootPaths paths, List<String> failures) => [
    ?_read(
      'analyze',
      AnalyzeCheck.checkName,
      (source) => AnalyzeCheck(parseAnalyzeOutput(source, paths)),
      failures,
    ),
    ?_read(
      'tests',
      TestCheck.checkName,
      (source) => TestCheck(parseTestOutput(source, paths)),
      failures,
    ),
    ?_read(
      'arch-tests',
      ArchTestCheck.checkName,
      (source) => ArchTestCheck(parseTestOutput(source, paths)),
      failures,
    ),
    ?_read(
      'input',
      MetricsCheck.checkName,
      (source) => MetricsCheck(Report.parse(source, name: 'check result')),
      failures,
    ),
  ];

  /// Null if the option was not given. If the file cannot be read, adds the
  /// reason to [failures].
  SummaryCheck? _read(
    String option,
    String name,
    SummaryCheck Function(String source) parse,
    List<String> failures,
  ) {
    final path = argResults!.option(option);
    if (path == null) return null;
    try {
      return parse(File(p.join(cwd, path)).readAsStringSync());
    } on RatchetException catch (e) {
      failures.add('--$option $path: ${e.message}');
    } on FileSystemException catch (e) {
      failures.add('--$option $path: ${e.message}');
    }
    return UnreadableCheck(name);
  }

  void _write(List<SummaryCheck> checks) {
    final args = argResults!;
    final summary = renderSummary(checks, id: args.option('id') ?? '');
    if (args.option('output') case final output?) {
      File(p.join(cwd, output)).writeAsStringSync(summary);
    } else {
      out.write(summary);
    }
    if (args.option('annotations') case final annotations?) {
      final items = [
        for (final c in checks.whereType<MetricsCheck>())
          ...renderAnnotations(c.report, id: args.option('id') ?? ''),
      ];
      File(p.join(cwd, annotations)).writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(items)}\n',
      );
    }
  }
}
