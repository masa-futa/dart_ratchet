import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../model/failure.dart';

/// 変更の履歴。
final class ChangeHistory {
  const ChangeHistory({
    required this.changes,
    required this.tracked,
    required this.isShallow,
  });

  /// ルートからの相対パス(区切りは `/`)ごとの、触れたコミットの数。
  final Map<String, int> changes;

  /// 今 Git が管理しているファイル。
  final Set<String> tracked;

  /// 浅い clone で、履歴の一部しかない。
  final bool isShallow;
}

/// [root] より下の変更を数える。[since] は `YYYY-MM-DD` で、UTC の0時から。
ChangeHistory readHistory(String root, {String? since}) {
  final shallow = _git(root, ['rev-parse', '--is-shallow-repository']);
  // パスで絞ると、枝の片方のコミットが省かれて数が変わる。絞らず --relative に任せる。
  final log = _git(root, [
    'log',
    '--no-show-signature',
    '--no-merges',
    '--no-renames',
    '--name-only',
    '-z',
    '--relative',
    '--format=',
    // --since は、古い日時のコミットに当たると、その先をたどらない。
    if (since != null) '--since-as-filter=${since}T00:00:00Z',
  ]);
  final changes = <String, int>{};
  for (final path in log.split('\x00')) {
    if (path.isNotEmpty) changes[path] = (changes[path] ?? 0) + 1;
  }
  return ChangeHistory(
    changes: changes,
    tracked: _git(root, ['ls-files', '-z']).split('\x00').toSet(),
    isShallow: shallow.trim() == 'true',
  );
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

/// 利用者の設定で、出力が変わったり、別のプログラムが動いたりしないようにする。
const _fixedSettings = [
  ...['-c', 'log.showRoot=true'],
  ...['-c', 'diff.orderFile=/dev/null'],
  ...['-c', 'core.fsmonitor=false'],
  // 計測するファイルに紛れた bare リポジトリの設定を読まない。
  ...['-c', 'safe.bareRepository=explicit'],
];

/// Windows は PATH より先に今のディレクトリを探すので、計測するプロジェクトの
/// `git.exe` を実行しないよう、PATH の絶対パスから選ぶ。
String _executable() => Platform.isWindows
    ? findOnPath('git.exe', Platform.environment['PATH'] ?? '', p.windows) ??
          (throw const RatchetException('git が見つかりません'))
    : 'git';

/// [path] のうち絶対パスのディレクトリだけから [name] を探す。
String? findOnPath(String name, String path, p.Context context) {
  final separator = context.style == p.Style.windows ? ';' : ':';
  for (final directory in path.split(separator)) {
    if (!context.isAbsolute(directory)) continue;
    final file = context.join(directory, name);
    if (File(file).existsSync()) return file;
  }
  return null;
}

String _git(String root, List<String> arguments) {
  final ProcessResult result;
  try {
    result = Process.runSync(
      _executable(),
      [..._fixedSettings, ...arguments],
      workingDirectory: root,
      environment: {
        ...gitEnvironment(Platform.environment),
        // 履歴を読むだけで、リモートに接続しない。
        'GIT_NO_LAZY_FETCH': '1',
      },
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
