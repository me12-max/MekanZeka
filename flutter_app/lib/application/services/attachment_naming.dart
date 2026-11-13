/// `a.txt` → `a_<ts>.txt`, `Makefile` → `Makefile_<ts>` (çakışmada yeni ad).
String withTimestampSuffix(String name, int timestampMs) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return '${name}_$timestampMs';
  return '${name.substring(0, dot)}_$timestampMs${name.substring(dot)}';
}
