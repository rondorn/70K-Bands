import 'package:promoter_admin/src/services/csv_util.dart';

/// Normalizes stored YouTube URLs so currently installed iOS apps can open them.
///
/// Those apps append `&hl=<locale>` to every YouTube link. Channel URLs such as
/// `/user/`, `/@`, and `/channel/` have no `?`, so the locale is glued onto the
/// path and YouTube returns 404. Search URLs already contain `?` and are left
/// unchanged. Adding `?hl=en` makes the old append a real query parameter.
String normalizeYoutubeUrlForInstalledIos(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return raw;

  final lower = value.toLowerCase();
  final isYoutube = lower.contains('youtube.com') || lower.contains('youtu.be');
  if (!isYoutube || value.contains('?')) return raw;
  return '$value?hl=en';
}

/// Rewrites only affected YouTube cells in an artists CSV. Other columns and
/// unaffected YouTube URLs stay as they are.
String normalizeYoutubeUrlsInLineupCsv(String csv) {
  final rows = parseCsvMaps(csv);
  if (rows.isEmpty) return csv;

  final headerLine = csv
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trimRight())
      .firstWhere((line) => line.trim().isNotEmpty, orElse: () => '');
  if (headerLine.isEmpty) return csv;
  final headers = parseCsvLine(headerLine);
  if (!headers.contains('youtube')) return csv;

  var changed = false;
  for (final row in rows) {
    final youtube = row['youtube'];
    if (youtube == null) continue;
    final fixed = normalizeYoutubeUrlForInstalledIos(youtube);
    if (fixed != youtube) {
      row['youtube'] = fixed;
      changed = true;
    }
  }
  if (!changed) return csv;
  return mapsToCsv(headers, rows);
}
