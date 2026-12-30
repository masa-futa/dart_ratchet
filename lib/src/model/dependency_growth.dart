import 'dart:collection';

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
  final oldNames = _matchMoved(gone: base.keys, now: now.keys);
  String before(String file) => oldNames[file] ?? file;

  final baseCycles = <String, int>{};
  for (final (index, group) in connectedFiles(base).indexed) {
    if (group.length < 2) continue;
    for (final file in group) {
      baseCycles[file] = index;
    }
  }

  final found = <CycleGrowth>[];
  for (final group in connectedFiles(now)) {
    if (group.length < 2) continue;
    final kept = <int, int>{};
    for (final file in group) {
      if (baseCycles[before(file)] case final cycle?) {
        kept[cycle] = (kept[cycle] ?? 0) + 1;
      }
    }
    final most = kept.values.fold(0, (a, b) => a > b ? a : b);
    if (most == group.length) continue;
    final hasNewFile = group.any((file) => !base.containsKey(before(file)));
    if (hasNewFile && (kept.isNotEmpty || group.length < 3)) continue;

    final files = group.toList()..sort();
    final causes = [
      for (final file in files)
        for (final target in now[file]!)
          if (group.contains(target) &&
              !(base[before(file)]?.contains(before(target)) ?? false) &&
              (baseCycles[before(file)] == null ||
                  baseCycles[before(file)] != baseCycles[before(target)]))
            (file, target),
    ];
    final (file, target) = causes.first;
    found.add(
      CycleGrowth(
        files: files,
        before: most < 2 ? 0 : most,
        way: [file, ..._shortestWay(target, file, now)],
        otherCauses: causes.length - 1,
      ),
    );
  }
  return found..sort((a, b) => a.way.first.compareTo(b.way.first));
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
