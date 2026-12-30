import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../model/failure.dart';

/// The history of changes.
final class ChangeHistory {
  const ChangeHistory({
    required this.changes,
    required this.tracked,
    required this.isShallow,
  });

  /// Number of commits that touched each file, by path relative to the root and
  /// separated by `/`.
  final Map<String, int> changes;

  /// Files that Git tracks now.
  final Set<String> tracked;

  /// Whether this is a shallow clone, with only part of the history.
  final bool isShallow;
}

/// Counts the changes below [root]. [since] is `YYYY-MM-DD` and starts at 00:00
/// UTC.
ChangeHistory readHistory(String root, {String? since}) {
  final shallow = _git(root, ['rev-parse', '--is-shallow-repository']);
  // Filtering by path would simplify the history: commits on one side of a
  // merge can be left out, which changes the counts. Use --relative instead.
  final log = _git(root, [
    'log',
    '--no-show-signature',
    '--no-merges',
    '--no-renames',
    '--name-only',
    '-z',
    '--relative',
    '--format=',
    // --since stops walking at the first commit that is too old.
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

/// Removes the variables that redirect Git to another repository from [parent].
///
/// Git hooks run with `GIT_DIR` and others set, which would make us read the
/// wrong repository.
Map<String, String> gitEnvironment(Map<String, String> parent) => {
  for (final MapEntry(:key, :value) in parent.entries)
    if (!_repositoryVariables.contains(key.toUpperCase())) key: value,
};

/// `git rev-parse --local-env-vars`, minus those that pass settings
/// (`GIT_CONFIG_*`).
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

/// Keeps the user's settings from changing the output or running other
/// programs.
const _fixedSettings = [
  ...['-c', 'log.showRoot=true'],
  ...['-c', 'diff.orderFile=/dev/null'],
  ...['-c', 'core.fsmonitor=false'],
  // Do not read the config of a bare repository hidden among the measured
  // files.
  ...['-c', 'safe.bareRepository=explicit'],
];

/// Windows searches the current directory before PATH. Pick Git from the
/// absolute paths in PATH, so that we never run a `git.exe` that belongs to the
/// project being measured.
String _executable() => Platform.isWindows
    ? findOnPath('git.exe', Platform.environment['PATH'] ?? '', p.windows) ??
          (throw const RatchetException('git was not found'))
    : 'git';

/// Looks for [name] only in those directories of [path] that are absolute.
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
        // Only read the history. Never connect to a remote.
        'GIT_NO_LAZY_FETCH': '1',
      },
      includeParentEnvironment: false,
      stdoutEncoding: null,
      stderrEncoding: null,
    );
  } on ProcessException catch (e) {
    throw RatchetException('cannot run git (${e.message})');
  }
  if (result.exitCode != 0) {
    throw RatchetException(
      'cannot read the git history: ${_decode(result.stderr).trim()}',
    );
  }
  return _decode(result.stdout);
}

/// Tolerates files in the history whose names are not valid UTF-8.
String _decode(Object? bytes) =>
    utf8.decode(bytes! as List<int>, allowMalformed: true);
