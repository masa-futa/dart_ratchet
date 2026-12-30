import 'dart:collection';
import 'dart:math';

import 'cycles.dart';
import 'file_structure.dart';

/// The files that each measured file uses. Has an entry for every one.
typedef Dependencies = Map<String, List<String>>;

/// [uses], with entries for [files] that are parts too. Sorted.
Dependencies dependenciesOf(Uses uses, List<FileStructure> files) => {
  for (final path in [for (final file in files) file.path]..sort())
    path: [...?uses[path]?.keys]..sort(),
};

/// A cycle that is new or larger than before, and worth a warning.
final class CycleGrowth {
  const CycleGrowth({
    required this.files,
    required this.before,
    required this.way,
    required this.otherCauses,
  });

  /// Sorted by path.
  final List<String> files;

  /// How many of [files] were already in one cycle. 0 instead of 1, because
  /// one file is no cycle.
  final int before;

  /// The shortest way around through the first dependency that caused this.
  /// Starts with the file that has it, and ends with the one that leads back.
  final List<String> way;

  /// Number of other new dependencies that helped to cause this.
  final int otherCauses;
}

/// The cycles in [now] that are new or larger than in [base], sorted by the
/// first file of their [CycleGrowth.way].
///
/// Leaves out those that are rarely worth a look: a cycle that new files
/// joined, and a new cycle of two files if one of them is new. See
/// doc/calibration.md.
List<CycleGrowth> findGrowth({
  required Dependencies base,
  required Dependencies now,
}) {
  final before = _Base(base, now.keys);
  return [
    for (final group in connectedFiles(now))
      if (group.length > 1) ?_growthOf(group.toList()..sort(), now, before),
  ]..sort((a, b) => a.way.first.compareTo(b.way.first));
}

/// Null if the cycle of [files] is not worth a warning.
CycleGrowth? _growthOf(List<String> files, Dependencies now, _Base base) {
  final kept = <int, int>{};
  for (final file in files) {
    if (base.cycleOf(file) case final cycle?) {
      kept[cycle] = (kept[cycle] ?? 0) + 1;
    }
  }
  final most = kept.values.fold(0, max);
  if (most == files.length) return null;
  final isNewCycle = kept.isEmpty && files.length > 2;
  if (!isNewCycle && files.any(base.isMissing)) return null;

  final causes = [
    for (final file in files)
      for (final target in now[file]!)
        if (files.contains(target) && !base.connects(file, target))
          (file, target),
  ];
  final (file, target) = causes.first;
  return CycleGrowth(
    files: files,
    before: most < 2 ? 0 : most,
    way: [file, ..._shortestWay(target, file, now)],
    otherCauses: causes.length - 1,
  );
}

/// The base commit, looked up by the paths that files have now.
final class _Base {
  _Base(this._dependencies, Iterable<String> now)
    : _oldNames = _matchMoved(gone: _dependencies.keys, now: now) {
    for (final (index, group) in connectedFiles(_dependencies).indexed) {
      if (group.length < 2) continue;
      for (final file in group) {
        _cycles[file] = index;
      }
    }
  }

  final Dependencies _dependencies;
  final Map<String, String> _oldNames;
  final _cycles = <String, int>{};

  String _oldName(String file) => _oldNames[file] ?? file;

  bool isMissing(String file) => !_dependencies.containsKey(_oldName(file));

  /// A number for the cycle that [file] was in, or null.
  int? cycleOf(String file) => _cycles[_oldName(file)];

  /// Whether [file] already used [target], or both were in the same cycle.
  bool connects(String file, String target) {
    final uses = _dependencies[_oldName(file)] ?? const [];
    final cycle = cycleOf(file);
    return uses.contains(_oldName(target)) ||
        cycle != null && cycle == cycleOf(target);
  }
}

/// The files on the shortest way from [start] to [end], without [end].
List<String> _shortestWay(String start, String end, Dependencies next) {
  final from = <String, String>{};
  final pending = Queue.of([start]);
  while (!from.containsKey(end)) {
    final file = pending.removeFirst();
    for (final target in next[file]!) {
      if (target == start || from.containsKey(target)) continue;
      from[target] = file;
      pending.add(target);
    }
  }
  final way = <String>[];
  for (var file = end; file != start;) {
    file = from[file]!;
    way.add(file);
  }
  return way.reversed.toList();
}

/// The old path of each file that was probably moved.
///
/// Matches the files that are only in one of the two by the longest ending of
/// their paths that exactly one file on each side has.
Map<String, String> _matchMoved({
  required Iterable<String> gone,
  required Iterable<String> now,
}) {
  final oldFiles = gone.toSet().difference(now.toSet());
  final newFiles = now.toSet().difference(gone.toSet());
  final oldNames = <String, String>{};
  final longest = [for (final file in newFiles) file.split('/').length]
      .fold(0, (a, b) => a > b ? a : b);
  for (var length = longest; length > 0; length--) {
    final olds = _byEnding(oldFiles, length);
    _byEnding(newFiles, length).forEach((ending, files) {
      if (olds[ending] case [final old] when files.length == 1) {
        oldNames[files.single] = old;
        oldFiles.remove(old);
        newFiles.remove(files.single);
      }
    });
  }
  return oldNames;
}

/// [files] by the last [length] segments of their paths. Leaves out those that
/// have fewer.
Map<String, List<String>> _byEnding(Iterable<String> files, int length) {
  final byEnding = <String, List<String>>{};
  for (final file in files) {
    final segments = file.split('/');
    if (segments.length < length) continue;
    final ending = segments.skip(segments.length - length).join('/');
    (byEnding[ending] ??= []).add(file);
  }
  return byEnding;
}
