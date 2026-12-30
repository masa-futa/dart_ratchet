import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/metrics/cyclomatic_complexity.dart';
import '../analysis/project_analyzer.dart';
import '../git/history.dart';
import '../model/hotspots.dart';
import '../model/measurement.dart';
import '../render/hotspots_text.dart';
import '../render/printable.dart';
import 'project_options.dart';
import 'runner.dart';

/// Only shows information, so it exits with the passed code whatever it finds.
final class HotspotsCommand extends Command<int> {
  HotspotsCommand({required this.out, required this.err, required this.cwd}) {
    addProjectOptions(argParser);
    argParser
      ..addOption('top', defaultsTo: '10', help: 'Number of files to show.')
      ..addOption(
        'since',
        valueHelp: 'YYYY-MM-DD',
        help:
            'Count only commits made on or after this date (UTC). '
            'Defaults to all history.',
      )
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
  }

  final StringSink out;
  final StringSink err;
  final String cwd;

  @override
  String get name => 'hotspots';

  @override
  String get description => 'Show the complex files that change most often.';

  @override
  String get invocation => 'dart_ratchet hotspots';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.rest.isNotEmpty) {
      usageException(
        'hotspots takes no paths. Set the scope with "paths" in the config.',
      );
    }
    final top = _parseTop(args.option('top')!);
    final since = _parseSince(args.option('since'));
    final project = Project.load(args, cwd: cwd);
    final history = readHistory(project.root, since: since);
    if (history.isShallow) {
      err.writeln(
        'Note: this is a shallow clone, so only part of the history was read. '
        'Run `git fetch --unshallow` to get all of it.',
      );
    }
    final result = _measure(project);
    _noteUntracked(result.files, history.tracked);
    final report = HotspotsReport(
      files: result.files.length,
      excludedFiles: result.excludedFiles,
      isShallow: history.isShallow,
      since: since,
      hotspots: rankHotspots(
        complexities: _sumByFile(result.measurements),
        changes: history.changes,
        top: top,
      ),
    );
    _write(
      args.option('format') == 'json'
          ? report.encode()
          : renderHotspots(report),
    );
    return ExitCodes.passed;
  }

  /// Also reports files whose name differs from the one in Git (in Unicode
  /// normalization or letter case), rather than dropping them silently.
  void _noteUntracked(List<String> files, Set<String> tracked) {
    final missing = files.where((file) => !tracked.contains(file)).toList();
    if (missing.isEmpty) return;
    final rest = missing.length > 3 ? ' and ${missing.length - 3} more' : '';
    err.writeln(
      'Note: some files were not counted because Git has no file with the same '
      'name: '
      '${missing.take(3).map(printable).join(', ')}$rest',
    );
  }

  int _parseTop(String value) {
    final top = int.tryParse(value);
    if (top == null || top < 1) {
      usageException('--top must be an integer of 1 or more.');
    }
    return top;
  }

  /// Git does not reject dates it cannot read or years outside 1970-2099. It
  /// silently fills them in from the current time.
  String? _parseSince(String? value) {
    if (value == null) return null;
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)
        ? DateTime.tryParse('${value}T00:00:00Z')
        : null;
    // DateTime rolls dates such as February 30 over into the next month.
    if (date == null || !date.toIso8601String().startsWith(value)) {
      usageException('--since must be a valid date in the form YYYY-MM-DD.');
    }
    if (date.year < 1970 || date.year > 2099) {
      usageException('--since must be between the years 1970 and 2099.');
    }
    return value;
  }

  void _write(String text) {
    if (argResults!.option('output') case final output?) {
      File(p.join(cwd, output)).writeAsStringSync(text);
    } else {
      out.write(text);
    }
  }
}

/// Measures complexity only, even if the config disables it or a comment
/// suppresses it.
AnalysisResult _measure(Project project) => analyzeProject(
  root: project.root,
  paths: project.defaultPaths(),
  config: project.config.withEnabled(
    (m) => m.descriptor.id == const CyclomaticComplexity().descriptor.id,
  ),
  useSuppressions: false,
);

Map<String, int> _sumByFile(List<Measurement> measurements) {
  final sums = <String, int>{};
  for (final m in measurements) {
    sums[m.file] = (sums[m.file] ?? 0) + m.value;
  }
  return sums;
}
