import 'dart:math';

import 'package:dart_ratchet/src/model/cycles.dart';
import 'package:test/test.dart';

/// `{'a': 'bc'}` means that a depends on b and c.
Uses _uses(Map<String, String> next) => {
  for (final MapEntry(key: file, value: targets) in next.entries)
    file: {
      for (final target in targets.split('')) target: {'x'},
    },
};

List<List<String>> _files(Uses uses) => [
  for (final cycle in findCycles(uses)) [cycle.files.join()],
];

List<String> _loops(Uses uses) => [
  for (final loop in findCycles(uses).single.loops) loop.join(),
];

/// All shortest loops by trying every path. Slow, but simple.
List<String>? _firstShortestLoop(Map<String, Set<String>> next) {
  List<String>? best;
  void visit(List<String> path) {
    if (best != null && path.length > best!.length) return;
    for (final target in next[path.last]!.toList()..sort()) {
      if (target == path.first) {
        final isBetter =
            best == null ||
            path.length < best!.length ||
            path.length == best!.length &&
                path.join().compareTo(best!.join()) < 0;
        if (isBetter) best = path;
      } else if (!path.contains(target)) {
        visit([...path, target]);
      }
    }
  }

  for (final start in next.keys.toList()..sort()) {
    visit([start]);
  }
  return best;
}

void main() {
  test('groups the files that reach each other', () {
    // a > b > c > a, d > e > d. c also leads to d, and f leads into a.
    final uses = _uses({
      'f': 'a',
      'e': 'd',
      'd': 'e',
      'c': 'ad',
      'b': 'c',
      'a': 'b',
    });
    expect(_files(uses), [
      ['abc'],
      ['de'],
    ]);
  });

  test('sorts by the number of files, then by path', () {
    expect(
      _files(
        _uses({
          'a': 'b',
          'b': 'a',
          'x': 'y',
          'y': 'z',
          'z': 'x',
          'm': 'n',
          'n': 'm',
        }),
      ),
      [
        ['xyz'],
        ['ab'],
        ['mn'],
      ],
    );
  });

  test('takes the shortest loops first, then those that come first', () {
    // a > c > a is shorter than a > b > d > a.
    expect(_loops(_uses({'a': 'bc', 'b': 'd', 'c': 'a', 'd': 'a'})), [
      'ac',
      'abd',
    ]);
    // Differ in the second and in the third file. Only one can pass a > b.
    expect(
      _loops(_uses({'a': 'cb', 'b': 'ed', 'c': 'e', 'd': 'a', 'e': 'a'})),
      ['abd', 'ace'],
    );
  });

  test('does not depend on the order of the files', () {
    final next = {'a': 'bc', 'b': 'ac', 'c': 'ab'};
    final expected = _loops(_uses(next));
    expect(expected, ['ab', 'ac', 'bc']);
    expect(
      _loops(
        _uses({
          for (final file in ['c', 'a', 'b'])
            file: next[file]!.split('').reversed.join(),
        }),
      ),
      expected,
    );
  });

  test('finds the same loops as trying every path', () {
    final random = Random(34);
    var checked = 0;
    for (var i = 0; i < 300; i++) {
      final names = 'abcdefg'.substring(0, 2 + random.nextInt(6)).split('');
      final uses = {
        for (final file in names)
          file: {
            for (final target in names)
              if (target != file && random.nextInt(3) == 0) target: {'x'},
          },
      };
      for (final cycle in findCycles(uses)) {
        final left = {
          for (final file in cycle.files) file: cycle.uses[file]!.keys.toSet(),
        };
        for (final loop in [...cycle.loops, null]) {
          expect(loop, _firstShortestLoop(left));
          for (final (index, file) in (loop ?? const <String>[]).indexed) {
            left[file]!.remove(loop![(index + 1) % loop.length]);
          }
        }
        checked++;
      }
    }
    expect(checked, greaterThan(100));
  });

  group('large projects', () {
    String name(int i) => i.toString().padLeft(5, '0');

    test('a chain does not overflow the stack', () {
      expect(
        findCycles({
          for (var i = 0; i < 10000; i++)
            name(i): {
              name(i + 1): {'x'},
            },
          name(10000): {},
        }),
        isEmpty,
      );
    });

    test('a ring and a dense cycle finish in time', () {
      const size = 2000;
      final ring = {
        for (var i = 0; i < size; i++)
          name(i): {
            name((i + 1) % size): {'x'},
          },
      };
      expect(findCycles(ring).single.loops.single, hasLength(size));
      final random = Random(1);
      for (final targets in ring.values) {
        for (var i = 0; i < 4; i++) {
          targets[name(random.nextInt(size))] = {'x'};
        }
      }
      ring.forEach((file, targets) => targets.remove(file));
      expect(findCycles(ring).single.files, hasLength(size));
    }, timeout: const Timeout(Duration(seconds: 20)));
  });
}
