import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Finds the directories of the packages between the measured files and the
/// root. Paths are relative to the root and separated by `/`.
final class Packages {
  Packages(this.root, Iterable<String> files) {
    for (final file in files) {
      _nearest(p.posix.dirname(file));
    }
  }

  final String root;
  final _cache = <String, ({String name, String directory})?>{};

  /// The package named [name], as seen from [file]. Null if there is none, or
  /// if several share the name and none of them contains [file].
  String? find(String name, {required String file}) {
    final own = _nearest(p.posix.dirname(file));
    if (own?.name == name) return own!.directory;
    final directories = {
      for (final package in _cache.values)
        if (package?.name == name) package!.directory,
    };
    return directories.length == 1 ? directories.single : null;
  }

  ({String name, String directory})? _nearest(String directory) {
    if (_cache.containsKey(directory)) return _cache[directory];
    final name = _readName(directory);
    final parent = p.posix.dirname(directory);
    return _cache[directory] = name != null
        ? (name: name, directory: directory)
        : parent == directory
        ? null
        : _nearest(parent);
  }

  String? _readName(String directory) {
    final pubspec = File(p.join(root, directory, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    try {
      if (loadYaml(pubspec.readAsStringSync()) case {
        'name': final String name,
      }) {
        return name;
      }
    } on FormatException {
      // Reporting a broken pubspec is pub's job.
    } on FileSystemException {
      // Nor does it have to be valid UTF-8.
    }
    return null;
  }
}
