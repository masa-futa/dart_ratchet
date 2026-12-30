import 'dart:convert';
import 'dart:io';

import '../model/failure.dart';

/// 変更の履歴。
final class ChangeHistory {
  const ChangeHistory({required this.changes, required this.isShallow});

  /// ルートからの相対パス(区切りは `/`)ごとの、触れたコミットの数。
  final Map<String, int> changes;

  /// 浅い clone で、履歴の一部しかない。
  final bool isShallow;
}

/// [root] より下の変更を数える。[since] は `YYYY-MM-DD` で、UTC の0時から。
ChangeHistory readHistory(String root, {String? since}) {
  final shallow = _git(root, ['rev-parse', '--is-shallow-repository']);
  // パスで絞ると、枝の片方のコミットが省かれて数が変わる。絞らず --relative に任せる。
  final log = _git(root, [
    // 利用者の設定で出力が変わらないようにする。
    ...['-c', 'log.showRoot=true'],
    'log',
    '--no-show-signature',
    '--no-merges',
    '--no-renames',
    '--name-only',
    '-z',
    '--relative',
    '--format=',
    if (since != null) '--since=${since}T00:00:00Z',
  ]);
  final changes = <String, int>{};
  for (final path in log.split('\x00')) {
    if (path.isNotEmpty) changes[path] = (changes[path] ?? 0) + 1;
  }
  return ChangeHistory(changes: changes, isShallow: shallow.trim() == 'true');
}

/// [parent] から、対象のリポジトリを差し替える変数を除く。
///
/// Git のフックの中では `GIT_DIR` などが設定され、別のリポジトリを読んでしまう。
Map<String, String> gitEnvironment(Map<String, String> parent) => {
  for (final MapEntry(:key, :value) in parent.entries)
    if (!_repositoryVariables.contains(key.toUpperCase())) key: value,
};

/// `git rev-parse --local-env-vars` のうち、設定を渡すもの(`GIT_CONFIG_*`)以外。
const _repositoryVariables = {
  'GIT_ALTERNATE_OBJECT_DIRECTORIES',
  'GIT_COMMON_DIR',
  'GIT_DIR',
  'GIT_GRAFT_FILE',
  'GIT_IMPLICIT_WORK_TREE',
  'GIT_INDEX_FILE',
  'GIT_NO_REPLACE_OBJECTS',
  'GIT_OBJECT_DIRECTORY',
  'GIT_PREFIX',
  'GIT_REPLACE_REF_BASE',
  'GIT_SHALLOW_FILE',
  'GIT_WORK_TREE',
};

String _git(String root, List<String> arguments) {
  final ProcessResult result;
  try {
    result = Process.runSync(
      'git',
      arguments,
      workingDirectory: root,
      environment: gitEnvironment(Platform.environment),
      includeParentEnvironment: false,
      stdoutEncoding: null,
      stderrEncoding: null,
    );
  } on ProcessException catch (e) {
    throw RatchetException('git を実行できません(${e.message})');
  }
  if (result.exitCode != 0) {
    throw RatchetException('git の履歴を読めません: ${_decode(result.stderr).trim()}');
  }
  return _decode(result.stdout);
}

/// UTF-8 でない名前のファイルが履歴にあっても止めない。
String _decode(Object? bytes) =>
    utf8.decode(bytes! as List<int>, allowMalformed: true);
