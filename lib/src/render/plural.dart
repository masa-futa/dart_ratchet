/// `1 error`, `2 errors`. Pass [plural] for nouns that take more than an `s`.
String counted(int count, String noun, {String? plural}) =>
    '$count ${count == 1 ? noun : plural ?? '${noun}s'}';
