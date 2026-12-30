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
  ..addOption('root', help: '相対パスの起点。省くと設定ファイルのある祖先を使う。')
  ..addOption('config', help: '設定ファイル。省くとルートの $configFileName。');

void addMetricOptions(ArgParser parser) => parser
  ..addMultiOption('only', help: 'この指標だけを測る(カンマ区切り)。')
  ..addMultiOption('disable', help: 'この指標を測らない(カンマ区切り)。');

/// 計測する対象と設定。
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

  /// 設定の `paths`、なければある方の `lib` と `bin`。
  List<String> defaultPaths({bool allowEmpty = false}) {
    if (config.paths case final paths?) {
      return [for (final path in paths) p.normalize(p.join(root, path))];
    }
    final found = [
      for (final name in ['lib', 'bin'])
        if (Directory(p.join(root, name)).existsSync()) p.join(root, name),
    ];
    if (found.isEmpty && !allowEmpty) {
      throw const RatchetException('lib と bin がありません。計測するパスを指定してください');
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
    if (explicit != null) throw RatchetException('設定ファイル $explicit がありません');
    return Config.recommended(descriptors);
  }
  return parseConfig(
    file.readAsStringSync(),
    name: explicit ?? configFileName,
    descriptors: descriptors,
  );
}

/// 基準と比べるための、今回の計測の状態。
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

/// `--only` と `--disable` を重ねる。
Config selectMetrics(Config config, ArgResults args) {
  final only = args.multiOption('only').toSet();
  final disable = args.multiOption('disable').toSet();
  if (only.isNotEmpty && disable.isNotEmpty) {
    throw UsageException('--only と --disable は同時に使えません', '');
  }
  final known = {for (final m in config.metrics) m.descriptor.id};
  final unknown = {...only, ...disable}.difference(known);
  if (unknown.isNotEmpty) {
    throw RatchetException(
      '知らない指標です: ${unknown.join(', ')}(使えるもの: ${known.join(', ')})',
    );
  }
  if (only.isNotEmpty) {
    return config.withEnabled((m) => only.contains(m.descriptor.id));
  }
  return config.withEnabled(
    (m) => m.enabled && !disable.contains(m.descriptor.id),
  );
}
