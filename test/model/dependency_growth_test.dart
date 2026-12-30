import 'package:dart_ratchet/src/model/dependency_growth.dart';
import 'package:test/test.dart';

/// `'a>bc b>a'` means that a uses b and c, and b uses a. Every file named gets
/// an entry.
Dependencies _parse(String text) {
  final next = <String, List<String>>{};
  for (final part in text.split(' ').where((part) => part.isNotEmpty)) {
    final [file, targets] = part.split('>');
    next[file] = targets.split('');
    for (final target in next[file]!) {
      next.putIfAbsent(target, () => []);
    }
  }
  return next;
}

/// `before>value way +others` of each finding.
List<String> _growth(Dependencies base, Dependencies now) => [
  for (final g in findGrowth(base: base, now: now))
    '${g.before}>${g.files.length} ${g.way.join(' ')} +${g.otherCauses}',
];

void main() {
  for (final (name, base, now, expected)
      in <(String, String, String, List<String>)>[
        ('nothing changed', 'a>b b>a', 'a>b b>a', []),
        ('two new files', 'x>', 'x> a>b b>a', []),
        ('a new and an old file', 'a>', 'a>b b>a', []),
        ('two files that were there', 'a>b', 'a>b b>a', ['0>2 b a +0']),
        ('three new files', 'x>', 'x> a>b b>c c>a', ['0>3 a b c +2']),
        ('two old files and a new one', 'a>b', 'a>b b>c c>a', ['0>3 b c a +1']),
        ('growth by a new file', 'a>b b>a', 'a>b b>ac c>a', []),
        (
          'growth by an old file',
          'a>b b>a c>a',
          'a>b b>ac c>a',
          ['2>3 b c a +0'],
        ),
        (
          'two cycles that merge',
          'a>b b>a c>d d>ca',
          'a>bc b>a c>d d>ca',
          ['2>4 a c d +0'],
        ),
        (
          'a merge through a new file',
          'a>b b>a c>d d>ca',
          'a>be b>a c>d d>ca e>c',
          [],
        ),
        ('a cycle that shrinks', 'a>b b>c c>a', 'a>b b>a c>', []),
        ('a cycle that splits', 'a>b b>ac c>d d>ca', 'a>b b>a c>d d>c', []),
        (
          'a split with a new connection',
          'a>b b>c c>a z>',
          'a>z b>c c> z>a',
          ['0>2 a z +1'],
        ),
        ('a dependency inside a cycle', 'a>b b>c c>a', 'a>bc b>ac c>a', []),
        ('a cycle that is gone', 'a>b b>a', 'a>b', []),
        ('nothing at the base', '', 'a>b b>a c>d d>e e>c', ['0>3 c d e +2']),
        (
          'two at once',
          'a>b c>d',
          'a>b b>a c>d d>c',
          ['0>2 b a +0', '0>2 d c +0'],
        ),
      ]) {
    test('$name: $expected', () {
      expect(_growth(_parse(base), _parse(now)), expected);
    });
  }

  test('takes the shortest way, then the first by path', () {
    expect(
      _growth(
        _parse('a>bc b>d c>d d>e e>f f>'),
        _parse('a>bc b>d c>d d>e e>f f>a'),
      ),
      ['0>6 f a b d e +0'],
    );
  });

  group('files that moved', () {
    Dependencies cycle(List<String> files) => {
      for (final (index, file) in files.indexed)
        file: [files[(index + 1) % files.length]],
    };

    test('are the same files, also if names repeat', () {
      const names = ['home/view.dart', 'home/model.dart', 'home/index.dart'];
      const others = ['set/view.dart', 'set/model.dart', 'set/index.dart'];
      Dependencies at(String directory) => {
        ...cycle([for (final name in names) '$directory/$name']),
        ...cycle([for (final name in others) '$directory/$name']),
      };
      expect(_growth(at('lib'), at('lib/src/features')), isEmpty);
    });

    test('are new files if it is not clear which one moved', () {
      expect(
        _growth(
          cycle(['x/a.dart', 'x/b.dart', 'x/c.dart'])..['y/a.dart'] = [],
          cycle(['z/a.dart', 'z/b.dart', 'z/c.dart']),
        ),
        isEmpty,
        reason: 'b and c are known, so a joined as a new file',
      );
    });

    test('are matched by the longest ending first', () {
      // Without that, x/b/v.dart could be any of the two.
      expect(
        _growth(
          cycle(['x/b/v.dart', 'x/b/w.dart'])..['x/c/v.dart'] = [],
          cycle(['y/b/v.dart', 'y/b/w.dart', 'y/v.dart']),
        ),
        ['2>3 y/b/w.dart y/v.dart y/b/v.dart +1'],
      );
    });

    test('are new files if they are now in two places', () {
      expect(
        _growth(cycle(['x/a.dart', 'x/b.dart']), {
          ...cycle(['y/a.dart', 'y/b.dart']),
          ...cycle(['z/a.dart', 'z/b.dart']),
        }),
        isEmpty,
      );
    });

    test('keep their dependencies', () {
      expect(
        _growth({
          'x/a.dart': ['x/b.dart'],
          'x/b.dart': [],
        }, cycle(['y/a.dart', 'y/b.dart'])),
        ['0>2 y/b.dart y/a.dart +0'],
      );
    });
  });
}
