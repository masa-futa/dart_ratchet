import 'dart:convert';

import 'failure.dart';

/// この CLI が書いた JSON を読む。違う内容なら、[name] を付けて断る。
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
        '$name: schemaVersion $version は読めません(対応: $schemaVersion)',
      );
    }
    return read(json);
  } on FormatException catch (e) {
    throw RatchetException('$name: JSON として読めません(${e.message})');
  } on TypeError {
    // 型の違いはキャストの失敗として現れる。
    throw RatchetException('$name: dart_ratchet の JSON ではありません');
  } on ArgumentError {
    throw RatchetException('$name: 知らない値が含まれています');
  }
}

List<T> jsonList<T>(Object? json) => [
  for (final item in json! as List<Object?>) item as T,
];

List<Map<String, Object?>> jsonMaps(Object? json) =>
    jsonList<Map<String, Object?>>(json);
