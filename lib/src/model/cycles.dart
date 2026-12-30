import 'dart:collection';
import 'dart:convert';

import '../version.dart';
import 'file_graph.dart';
import 'file_structure.dart';

/// The names each file uses from each other file.
typedef Uses = Map<String, Map<String, Set<String>>>;

/// Files that all reach each other.
final class Cycle {
  const Cycle({required this.files, required this.uses, required this.loops});

  /// Sorted by path.
  final List<String> files;

  /// The dependencies among [files].
  final Uses uses;

  /// Ways around inside the cycle. Each starts at its first file by path and
  /// ends with the one that leads back to it.
  final List<List<String>> loops;
}

/// The names each library uses from the others.
Uses collectUses(
  List<FileStructure> files, {
  required PackageLookup findPackage,
}) {
  final graph = FileGraph(files, findPackage);
  return {
    for (final file in files)
      if (graph.libraryOf(file.path) == file.path)
        file.path: graph.usesOf(file),
  };
}

/// The cycles in [uses], those with the most files first, then by path.
List<Cycle> findCycles(Uses uses) {
  // The order of the input must not matter.
  final next = {
    for (final file in uses.keys.toList()..sort())
      file: uses[file]!.keys.toList()..sort(),
  };
  final cycles = <Cycle>[];
  for (final group in connectedFiles(next)) {
    if (group.length < 2) continue;
    final files = group.toList()..sort();
    cycles.add(
      Cycle(
        files: files,
        uses: {
          for (final file in files)
            file: {
              for (final target in next[file]!)
                if (group.contains(target)) target: uses[file]![target]!,
            },
        },
        loops: _loops({
          for (final file in files)
            file: next[file]!.where(group.contains).toSet(),
        }),
      ),
    );
  }
  return cycles..sort((a, b) {
    final order = b.files.length.compareTo(a.files.length);
    return order != 0 ? order : a.files.first.compareTo(b.files.first);
  });
}

/// The strongly connected components (Kosaraju's algorithm). Does not recurse,
/// because a chain of files can be longer than the stack is deep.
Iterable<Set<String>> connectedFiles(Map<String, List<String>> next) sync* {
  final previous = <String, List<String>>{};
  next.forEach((file, targets) {
    for (final target in targets) {
      (previous[target] ??= []).add(file);
    }
  });
  final finished = <String>[];
  final seen = <String>{};
  for (final start in next.keys) {
    if (!seen.add(start)) continue;
    final stack = [(start, next[start]!.iterator)];
    while (stack.isNotEmpty) {
      final (file, targets) = stack.last;
      if (!targets.moveNext()) {
        finished.add(file);
        stack.removeLast();
      } else if (seen.add(targets.current)) {
        final target = targets.current;
        stack.add((target, (next[target] ?? const []).iterator));
      }
    }
  }
  final grouped = <String>{};
  for (final start in finished.reversed) {
    if (!grouped.add(start)) continue;
    final group = {start};
    final pending = [start];
    while (pending.isNotEmpty) {
      for (final file in previous[pending.removeLast()] ?? const <String>[]) {
        if (grouped.add(file)) {
          group.add(file);
          pending.add(file);
        }
      }
    }
    yield group;
  }
}

/// Takes the shortest loop, removes its dependencies from [next], and repeats
/// until none is left. Of several shortest ones, takes the one whose list of
/// paths comes first.
///
/// Removing dependencies never makes a loop shorter, so the last known length
/// for a file stays a lower bound. That saves most of the searches.
List<List<String>> _loops(Map<String, Set<String>> next) {
  final queue = SplayTreeSet<(int, String)>((a, b) {
    final order = a.$1.compareTo(b.$1);
    return order != 0 ? order : a.$2.compareTo(b.$2);
  })..addAll([for (final file in next.keys) (0, file)]);
  final loops = <List<String>>[];
  while (queue.isNotEmpty) {
    final (bound, file) = queue.first;
    queue.remove((bound, file));
    final loop = _shortestLoop(file, next);
    if (loop == null) continue;
    queue.add((loop.length, file));
    if (loop.length > bound) continue;
    loops.add(loop);
    for (final (index, from) in loop.indexed) {
      next[from]!.remove(loop[(index + 1) % loop.length]);
    }
  }
  return loops;
}

/// The shortest loop through [start], or null if there is none. The targets in
/// [next] are sorted, so it is also the first one by path.
List<String>? _shortestLoop(String start, Map<String, Set<String>> next) {
  final from = <String, String>{};
  final pending = Queue.of([start]);
  while (pending.isNotEmpty) {
    final file = pending.removeFirst();
    for (final target in next[file]!) {
      if (target == start) {
        final loop = [file];
        while (loop.last != start) {
          loop.add(from[loop.last]!);
        }
        return loop.reversed.toList();
      }
      if (from.containsKey(target)) continue;
      from[target] = file;
      pending.add(target);
    }
  }
  return null;
}

/// The result of `cycles`. doc/json-schema.md describes the JSON.
final class CyclesReport {
  const CyclesReport({
    required this.files,
    required this.excludedFiles,
    required this.cycleCount,
    required this.cycles,
  });

  static const schemaVersion = 1;

  final int files;
  final int excludedFiles;

  /// Number of cycles before `--top`.
  final int cycleCount;
  final List<Cycle> cycles;

  /// JSON with a trailing newline.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(_toJson())}\n';

  Map<String, Object?> _toJson() => {
    'schemaVersion': schemaVersion,
    'tool': {'name': 'dart_ratchet', 'version': packageVersion},
    'files': files,
    'excludedFiles': excludedFiles,
    'cycleCount': cycleCount,
    'cycles': [
      for (final cycle in cycles)
        {
          'files': cycle.files,
          'dependencies': [
            for (final MapEntry(key: file, value: targets)
                in cycle.uses.entries)
              for (final MapEntry(key: next, value: names) in targets.entries)
                {'file': file, 'next': next, 'uses': names.toList()..sort()},
          ],
          'loops': cycle.loops,
        },
    ],
  };
}
