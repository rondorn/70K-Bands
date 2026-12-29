import 'package:promoter_admin/src/services/schedule_validation.dart';

/// Ordered Days/Dates alignment for schedule entry auto-fill.
///
/// Days and Dates are parallel by **line order** (names are labels only):
/// - Day[i] → Date[i] when start is on/after [dateRolloverTime]
/// - Day[i] → Date[i+1] when start is from midnight until rollover
/// - Dates must have exactly one more entry than Days (last date = final overnight)
class DayDateAlignment {
  DayDateAlignment._();

  static const defaultRolloverTime = '8:00';

  /// Hourly Date rollover choices from midnight through 11:00.
  static const rolloverHourChoices = [
    '00:00',
    '01:00',
    '02:00',
    '03:00',
    '04:00',
    '05:00',
    '06:00',
    '07:00',
    '08:00',
    '09:00',
    '10:00',
    '11:00',
  ];

  /// Snap a stored rollover onto the hourly picklist, 00:00 through 11:00.
  static String normalizeRolloverChoice(String? raw) {
    final (hour, _) = parseRolloverTime(raw);
    final clamped = hour < 0 ? 0 : (hour > 11 ? 11 : hour);
    return '${clamped.toString().padLeft(2, '0')}:00';
  }

  /// Non-blank vocabulary lines (ignores empty / single-space placeholders).
  static List<String> meaningful(Iterable<String> raw) {
    final out = <String>[];
    for (final s in raw) {
      final t = s.trim();
      if (t.isEmpty) continue;
      out.add(t);
    }
    return out;
  }

  /// Parse M/D/Y or Y/M/D festival date strings.
  static DateTime? parseDate(String raw) {
    final parts = raw.trim().split(RegExp(r'[/-]'));
    if (parts.length != 3) return null;
    final a = int.tryParse(parts[0].trim());
    final b = int.tryParse(parts[1].trim());
    final c = int.tryParse(parts[2].trim());
    if (a == null || b == null || c == null) return null;
    late final int year;
    late final int month;
    late final int day;
    if (a >= 1000) {
      year = a;
      month = b;
      day = c;
    } else {
      month = a;
      day = b;
      year = c;
    }
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    try {
      return DateTime(year, month, day);
    } catch (_) {
      return null;
    }
  }

  /// Format as M/D/YYYY with no leading zeros on month/day.
  static String formatDate(DateTime dt) => '${dt.month}/${dt.day}/${dt.year}';

  /// Single schedule CSV date: M/D/YYYY without leading zeros.
  ///
  /// Blank / whitespace-only values are returned unchanged. Unparseable
  /// strings are trimmed but otherwise preserved.
  static String normalizeDate(String raw) {
    if (raw.trim().isEmpty) return raw;
    final dt = parseDate(raw);
    if (dt == null) return raw.trim();
    return formatDate(dt);
  }

  /// Dedupe 01/13 vs 1/13, keep short form, sort chronologically.
  /// Unparseable lines are dropped (they cannot participate in alignment).
  static List<String> normalizeDates(Iterable<String> raw) {
    final byKey = <String, DateTime>{};
    for (final s in meaningful(raw)) {
      final dt = parseDate(s);
      if (dt == null) continue;
      final key =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';
      byKey.putIfAbsent(key, () => dt);
    }
    final sorted = byKey.values.toList()..sort((a, b) => a.compareTo(b));
    return sorted.map(formatDate).toList();
  }

  /// Preserve day label order; trim blanks only.
  static List<String> normalizeDays(Iterable<String> raw) => meaningful(raw);

  /// Split artist Day on `;`, trim, drop empties (`Day 1;Day 2;` → `[Day 1, Day 2]`).
  static List<String> parseDayTokens(String raw) {
    if (raw.trim().isEmpty) return const [];
    return [
      for (final part in raw.split(';'))
        if (part.trim().isNotEmpty) part.trim(),
    ];
  }

  /// Sort Day tokens to match Settings → Days order ([preferredOrder]).
  /// Labels missing from [preferredOrder] keep relative order at the end.
  static List<String> orderDayTokens(
    Iterable<String> tokens, {
    List<String>? preferredOrder,
  }) {
    final meaningfulTokens = meaningful(tokens);
    if (meaningfulTokens.isEmpty) return const [];
    if (preferredOrder == null || preferredOrder.isEmpty) {
      return meaningfulTokens;
    }
    final rank = <String, int>{
      for (var i = 0; i < preferredOrder.length; i++) preferredOrder[i]: i,
    };
    final ordered = [...meaningfulTokens]
      ..sort((a, b) {
        final ai = rank[a];
        final bi = rank[b];
        if (ai != null && bi != null) return ai.compareTo(bi);
        if (ai != null) return -1;
        if (bi != null) return 1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    return ordered;
  }

  /// Join non-empty Day tokens with `;`, ordered by Settings → Days when given.
  static String joinDayTokens(
    Iterable<String> tokens, {
    List<String>? preferredOrder,
  }) {
    return orderDayTokens(tokens, preferredOrder: preferredOrder).join(';');
  }

  /// User-facing artist Day (`Pre, Day 1`), ordered by Settings → Days when given.
  static String displayDayTokens(String raw, {List<String>? preferredOrder}) =>
      orderDayTokens(
        parseDayTokens(raw),
        preferredOrder: preferredOrder,
      ).join(', ');

  /// True when each date is exactly one calendar day after the previous.
  static bool datesAreConsecutive(List<String> dates) {
    final list = meaningful(dates);
    if (list.length < 2) return true;
    DateTime? prev;
    for (final s in list) {
      final dt = parseDate(s);
      if (dt == null) return false;
      if (prev != null) {
        final expected = prev.add(const Duration(days: 1));
        if (dt.year != expected.year ||
            dt.month != expected.month ||
            dt.day != expected.day) {
          return false;
        }
      }
      prev = dt;
    }
    return true;
  }

  /// Days N and Dates N+1 (after normalizing blanks).
  static bool hasAlignedCounts(List<String> days, List<String> dates) {
    final d = meaningful(days);
    final t = meaningful(dates);
    if (d.isEmpty) return t.isEmpty;
    return t.length == d.length + 1;
  }

  /// Human-readable problems for Settings save / Load feedback.
  ///
  /// Days and Dates must be 1:1 by line order, plus exactly one trailing date
  /// for overnight on the last day (`dates.length == days.length + 1`).
  /// Both empty is allowed (festival not using schedule vocabulary yet).
  static List<String> validateLists({
    required List<String> days,
    required List<String> dates,
  }) {
    final d = normalizeDays(days);
    final t = normalizeDates(dates);
    final errors = <String>[];
    if (d.isEmpty && t.isEmpty) return errors;

    if (d.isEmpty && t.isNotEmpty) {
      errors.add(
        'Days and Dates must align 1:1 with one extra Date. '
        'Days is empty but Dates has ${t.length} '
        '${t.length == 1 ? 'entry' : 'entries'}.',
      );
      return errors;
    }
    if (t.isEmpty && d.isNotEmpty) {
      errors.add(
        'Days and Dates must align 1:1 with one extra Date. '
        'Have ${d.length} ${d.length == 1 ? 'Day' : 'Days'} but no Dates. '
        'Add ${d.length + 1} consecutive Dates (last = overnight buffer).',
      );
      return errors;
    }
    if (t.length != d.length + 1) {
      final need = d.length + 1;
      errors.add(
        'Days and Dates must align 1:1 with one extra Date. '
        'Have ${d.length} ${d.length == 1 ? 'Day' : 'Days'} and '
        '${t.length} ${t.length == 1 ? 'Date' : 'Dates'}; '
        'need exactly $need Dates (one overnight buffer after the last Day).',
      );
    }
    if (t.length >= 2 && !datesAreConsecutive(t)) {
      errors.add(
        'Dates must be consecutive calendar days in order '
        '(e.g. 1/13/2027 then 1/14/2027).',
      );
    }
    return errors;
  }

  /// Throws [StateError] when Days/Dates counts are not aligned.
  static void requireAlignedLists({
    required List<String> days,
    required List<String> dates,
  }) {
    final errors = validateLists(days: days, dates: dates);
    if (errors.isNotEmpty) {
      throw StateError(errors.join('\n'));
    }
  }

  /// Parse rollover like `8:00`, `8`, `08:00`. Defaults to 8:00.
  static (int hour, int minute) parseRolloverTime(String? raw) {
    final t = (raw ?? '').trim();
    final candidate = t.isEmpty ? defaultRolloverTime : t;
    try {
      final (h, m) = ScheduleValidation.parseTimeParts(
        candidate.contains(':') ? candidate : '$candidate:00',
      );
      if (h < 0 || h > 23 || m < 0 || m > 59) return (8, 0);
      return (h, m);
    } catch (_) {
      return (8, 0);
    }
  }

  static String formatRolloverTime(int hour, int minute) {
    if (minute == 0) return '$hour:00';
    return '$hour:${minute.toString().padLeft(2, '0')}';
  }

  /// Resolve calendar Date for a Day label + start time.
  ///
  /// Returns null when lists are not aligned or [day] is not in the Days list.
  static String? resolveDate({
    required List<String> days,
    required List<String> dates,
    required String day,
    required String startHour,
    required String startMin,
    String rolloverTime = defaultRolloverTime,
  }) {
    final dList = normalizeDays(days);
    final dateList = normalizeDates(dates);
    if (dList.isEmpty || dateList.length != dList.length + 1) return null;

    final dayKey = day.trim();
    if (dayKey.isEmpty) return null;
    final i = dList.indexWhere((d) => d == dayKey);
    if (i < 0) return null;

    final hour = int.tryParse(startHour.trim());
    final minute = int.tryParse(startMin.trim()) ?? 0;
    if (hour == null) {
      // No start yet — use base (daytime) date.
      return dateList[i];
    }

    final (rollH, rollM) = parseRolloverTime(rolloverTime);
    final startMins = hour * 60 + minute;
    final rollMins = rollH * 60 + rollM;
    if (startMins < rollMins) {
      return dateList[i + 1];
    }
    return dateList[i];
  }

  /// Move every date by the same number of days so [index] becomes [nextDate].
  ///
  /// The list stays consecutive. Returns null when either date cannot be read.
  static List<String>? shiftDatesKeepingConsecutive({
    required List<String> dates,
    required int index,
    required String nextDate,
  }) {
    final list = meaningful(dates);
    if (index < 0 || index >= list.length) return null;
    final target = parseDate(nextDate);
    final current = parseDate(list[index]);
    if (target == null || current == null) return null;
    final delta = _dayNumber(target) - _dayNumber(current);
    return [
      for (final raw in list) formatDate(_addDays(parseDate(raw)!, delta)),
    ];
  }

  /// Add one Day and keep Dates consecutive with one overnight date.
  ///
  /// The first Day needs [firstDate]. Later Days take the current overnight
  /// date, and a new overnight date is added after that.
  static ({List<String> days, List<String> dates})? appendDayDate({
    required List<String> days,
    required List<String> dates,
    required String day,
    String firstDate = '',
    bool atStart = false,
  }) {
    final label = day.trim();
    if (label.isEmpty) return null;
    final d = normalizeDays(days);
    if (d.any((item) => item.toLowerCase() == label.toLowerCase())) {
      return null;
    }
    final t = meaningful(dates);
    if (d.isEmpty) {
      final start = parseDate(firstDate);
      if (start == null) return null;
      return (
        days: [label],
        dates: [formatDate(start), formatDate(_addDays(start, 1))],
      );
    }
    if (t.length != d.length + 1 || !datesAreConsecutive(t)) return null;
    if (atStart) {
      final first = parseDate(t.first);
      if (first == null) return null;
      return (
        days: [label, ...d],
        dates: [formatDate(_addDays(first, -1)), ...t],
      );
    }
    final overnight = parseDate(t.last);
    if (overnight == null) return null;
    return (
      days: [...d, label],
      dates: [...t, formatDate(_addDays(overnight, 1))],
    );
  }

  /// Remove one Day and rebuild consecutive Dates, including the overnight date.
  static ({List<String> days, List<String> dates})? removeDayDate({
    required List<String> days,
    required List<String> dates,
    required int index,
  }) {
    final d = normalizeDays(days);
    final t = meaningful(dates);
    if (index < 0 || index >= d.length) return null;
    final nextDays = [...d]..removeAt(index);
    if (nextDays.isEmpty) return (days: <String>[], dates: <String>[]);
    if (t.isEmpty) return null;
    final startRaw = index == 0 && t.length > 1 ? t[1] : t.first;
    final start = parseDate(startRaw);
    if (start == null) return null;
    return (
      days: nextDays,
      dates: [
        for (var i = 0; i < nextDays.length + 1; i++)
          formatDate(_addDays(start, i)),
      ],
    );
  }

  static int _dayNumber(DateTime dt) => DateTime.utc(
    dt.year,
    dt.month,
    dt.day,
  ).difference(DateTime.utc(1970)).inDays;

  static DateTime _addDays(DateTime dt, int days) =>
      DateTime(dt.year, dt.month, dt.day + days);

  /// If Load found N days and N dates, append the next calendar day as overnight buffer.
  static List<String> ensureOvernightBuffer({
    required List<String> days,
    required List<String> dates,
  }) {
    final d = normalizeDays(days);
    final t = normalizeDates(dates);
    if (d.isEmpty || t.isEmpty) return t;
    if (t.length == d.length + 1) return t;
    return appendMissingOvernightDate(days: d, dates: t);
  }

  /// Older configs stored one Date per Day. Append the overnight Date when
  /// the lists have the same count and the Dates are consecutive.
  static List<String> appendMissingOvernightDate({
    required List<String> days,
    required List<String> dates,
  }) {
    final d = meaningful(days);
    final t = meaningful(dates);
    if (d.isEmpty || t.length != d.length) return [...dates];
    if (t.any((s) => parseDate(s) == null) || !datesAreConsecutive(t)) {
      return [...dates];
    }
    final last = parseDate(t.last);
    if (last == null) return [...dates];
    return [...t, formatDate(_addDays(last, 1))];
  }
}
