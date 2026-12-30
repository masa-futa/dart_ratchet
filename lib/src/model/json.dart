import 'dart:convert';

import 'failure.dart';

/// Reads JSON written by this CLI. Rejects anything else with an error that
/// starts with [name].
T readJson<T>(
  String source, {
  required String name,
  required int schemaVersion,
  required T Function(Map<String, Object?>) read,
}) {
  try {
    final json = jsonDecode(source) as Map<String, Object?>;
    if (json['schemaVersion'] case final version
        when version != schemaVersion) {
      throw RatchetException(
        '$name: cannot read schemaVersion $version (supported: $schemaVersion)',
      );
    }
    return read(json);
  } on FormatException catch (e) {
    throw RatchetException('$name: not valid JSON (${e.message})');
  } on TypeError {
    // A value of the wrong type shows up as a failed cast.
    throw RatchetException('$name: not JSON from dart_ratchet');
  } on ArgumentError {
    throw RatchetException('$name: contains an unknown value');
  }
}

List<T> jsonList<T>(Object? json) => [
  for (final item in json! as List<Object?>) item as T,
];

List<Map<String, Object?>> jsonMaps(Object? json) =>
    jsonList<Map<String, Object?>>(json);
