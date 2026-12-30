/// Escapes SQLite `LIKE` wildcards (`\`, `%`, `_`) so user searches match
/// literally when combined with `ESCAPE '\'`.
String escapeSqlLike(String raw) => raw
    .replaceAll(r'\', r'\\')
    .replaceAll('%', r'\%')
    .replaceAll('_', r'\_');
