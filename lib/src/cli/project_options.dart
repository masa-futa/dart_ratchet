import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/metrics/registry.dart';
import '../analysis/project_analyzer.dart';
import '../baseline/progress.dart';
import '../config/config.dart';
import '../config/config_loader.dart';
import '../model/failure.dart';
import 'root.dart';

void addProjectOptions(ArgParser parser) => parser
  ..addOption(
    'root',
    help:
        'Directory that paths are relative to. Defaults to the nearest '
        'ancestor with a config or baseline file.',
  )
  ..addOption(
    'config',
    help: 'Config file. Defaults to $configFileName in the root.',
  );

void addMetricOptions(ArgParser parser) => parser
  ..addMultiOption(
    'only',
    help: 'Measure only these metrics (comma-separated).',
  )
  ..addMultiOption(
    'disable',
    help: 'Do not measure these metrics (comma-separated).',
  );

/// What to measure, and the config to use.
final class Project {
  const Project({required this.root, required this.config});

  factory Project.load(ArgResults args, {required String cwd}) {
    final root = resolveRoot(cwd: cwd, explicit: args.option('root'));
    return Project(
      root: root,
      config: _loadConfig(root, cwd, args.option('config')),
    );
  }

  final String root;
  final Config config;

  /// `paths` from the config, or else whichever of `lib` and `bin` exist.
  List<String> defaultPaths({bool allowEmpty = false}) {
    if (config.paths case final paths?) {
      return [for (final path in paths) p.normalize(p.join(root, path))];
    }
    final found = [
      for (final name in ['lib', 'bin'])
        if (Directory(p.join(root, name)).existsSync()) p.join(root, name),
    ];
    if (found.isEmpty && !allowEmpty) {
      throw const RatchetException(
        'there is no lib or bin directory. Specify the paths to measure',
      );
    }
    return found;
  }
}

Config _loadConfig(String root, String cwd, String? explicit) {
  final path = explicit == null
      ? p.join(root, configFileName)
      : p.join(cwd, explicit);
  final file = File(path);
  final descriptors = [for (final metric in allMetrics) metric.descriptor];
  if (!file.existsSync()) {
    if (explicit != null) {
      throw RatchetException('config file $explicit does not exist');
    }
    return Config.recommended(descriptors);
  }
  return parseConfig(
    file.readAsStringSync(),
    name: explicit ?? configFileName,
    descriptors: descriptors,
  );
}

/// The state of this run, for comparing with the baseline.
CurrentState currentState(String root, Config config, AnalysisResult result) {
  final measured = result.files.toSet();
  return CurrentState(
    metrics: {
      for (final m in config.metrics)
        if (m.enabled) m.descriptor.id,
    },
    values: {for (final m in result.measurements) m.key: m.value},
    suppressed: result.suppressedKeys,
    isOutOfScope: (file) =>
        !measured.contains(file) && File(p.join(root, file)).existsSync(),
  );
}

/// Applies `--only` and `--disable` on top of [config].
Config selectMetrics(Config config, ArgResults args) {
  final only = args.multiOption('only').toSet();
  final disable = args.multiOption('disable').toSet();
  if (only.isNotEmpty && disable.isNotEmpty) {
    throw UsageException('--only and --disable cannot be used together.', '');
  }
  final known = {for (final m in config.metrics) m.descriptor.id};
  final unknown = {...only, ...disable}.difference(known);
  if (unknown.isNotEmpty) {
    throw RatchetException(
      'unknown metric: ${unknown.join(', ')} (available: ${known.join(', ')})',
    );
  }
  if (only.isNotEmpty) {
    return config.withEnabled((m) => only.contains(m.descriptor.id));
  }
  return config.withEnabled(
    (m) => m.enabled && !disable.contains(m.descriptor.id),
  );
}
