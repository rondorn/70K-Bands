import 'package:promoter_admin/src/models/attendee_schedule_prompt.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/models/pointer_file.dart';
import 'package:promoter_admin/src/services/csv_util.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/festival_year_service.dart';
import 'package:promoter_admin/src/services/http_fetch.dart';
import 'package:promoter_admin/src/services/pointer_service.dart';
import 'package:promoter_admin/src/services/schedule_service.dart';
import 'package:promoter_admin/src/services/schedule_staging.dart';

/// Whether Testing and Production Current data files resolve to the same Dropbox file.
class DataFileShareStatus {
  const DataFileShareStatus({
    this.artistsShared = false,
    this.scheduleShared = false,
    this.mapShared = false,
  });

  final bool artistsShared;
  final bool scheduleShared;
  final bool mapShared;

  bool get anyShared => artistsShared || scheduleShared || mapShared;
}

class PromoteDiff {
  PromoteDiff({
    this.bandsTesting = 0,
    this.bandsProduction = 0,
    this.eventsTesting = 0,
    this.eventsProduction = 0,
    this.mapRowsTesting = 0,
    this.mapRowsProduction = 0,
    this.testingYear = '',
    this.productionYear = '',
    this.addedBandNames = const [],
    this.removedBandNames = const [],
    this.announcedAddedBandNames = const [],
    this.announcedRemovedBandNames = const [],
    this.announcementBody = '',
    this.artistsShared = false,
    this.scheduleShared = false,
    this.mapShared = false,
    this.bandsContentDiffer = false,
    this.eventsContentDiffer = false,
    this.mapContentDiffer = false,
    this.attendeePromptDiffer = false,
    List<String>? changeDetailLines,
    List<String>? messages,
  }) : changeDetailLines = changeDetailLines ?? <String>[],
       messages = messages ?? <String>[];

  int bandsTesting;
  int bandsProduction;
  int eventsTesting;
  int eventsProduction;
  int mapRowsTesting;
  int mapRowsProduction;
  String testingYear;
  String productionYear;
  List<String> addedBandNames;
  List<String> removedBandNames;

  /// Names actually written into the queued announcement (after checkboxes).
  List<String> announcedAddedBandNames;
  List<String> announcedRemovedBandNames;

  /// Body of the queued announcement, empty when nothing was queued.
  String announcementBody;

  bool artistsShared;
  bool scheduleShared;
  bool mapShared;

  /// True when Testing artists CSV text differs from the Production target.
  bool bandsContentDiffer;

  /// True when Testing schedule CSV text differs from the Production target.
  bool eventsContentDiffer;

  /// True when Testing description map CSV text differs from the Production target.
  bool mapContentDiffer;

  /// True when the Testing attendee-schedule prompt differs from Production.
  bool attendeePromptDiffer;

  /// Plain-language summary of adds/removes/edits (may be non-empty when row counts match).
  final List<String> changeDetailLines;

  final List<String> messages;

  bool get isYearRoll {
    final t = testingYear.trim();
    final p = productionYear.trim();
    return t.isNotEmpty && p.isNotEmpty && t != p;
  }

  /// True when Publish would change Production (year-roll or CSV content differs).
  bool get hasPublishableChanges {
    if (isYearRoll) return true;
    return bandsContentDiffer ||
        eventsContentDiffer ||
        mapContentDiffer ||
        attendeePromptDiffer;
  }

  List<String> get summaryLines {
    final lines = <String>[];
    if (isYearRoll) {
      lines.add(
        'Event year: testing $testingYear → production $productionYear '
        '(will archive production Current as $productionYear and point '
        'Current at $testingYear production files)',
      );
    } else if (testingYear.isNotEmpty || productionYear.isNotEmpty) {
      final y = testingYear.isNotEmpty ? testingYear : productionYear;
      lines.add('Event year: $y (same on testing and production)');
    }
    lines.addAll([
      'Bands: testing $bandsTesting → production $bandsProduction',
      'Schedule events: testing $eventsTesting → production $eventsProduction',
      'Description map rows: testing $mapRowsTesting → production $mapRowsProduction',
      ...messages,
    ]);
    return lines;
  }
}

/// Additions and removals the operator left checked on the Publish screen.
///
/// The check is for the whole group. An unchecked group is omitted entirely.
class BandAnnouncementSelection {
  const BandAnnouncementSelection({
    this.addedNames = const [],
    this.removedNames = const [],
  });

  final List<String> addedNames;
  final List<String> removedNames;

  static const addedKind = 'added';
  static const removedKind = 'removed';

  static bool isGroupChecked(Set<String> unchecked, String kind) =>
      !unchecked.contains(kind);

  static List<String> checkedNames(
    List<String> names,
    Set<String> unchecked,
    String kind,
  ) {
    if (!isGroupChecked(unchecked, kind)) return const [];
    return names;
  }

  factory BandAnnouncementSelection.fromUnchecked({
    required List<String> addedNames,
    required List<String> removedNames,
    required Set<String> unchecked,
  }) {
    return BandAnnouncementSelection(
      addedNames: checkedNames(addedNames, unchecked, addedKind),
      removedNames: checkedNames(removedNames, unchecked, removedKind),
    );
  }
}

class PromoteService {
  PromoteService({required this.pointerService, required this.dropboxApi});

  final PointerService pointerService;
  final DropboxApi dropboxApi;

  /// Testing Dropbox path → sibling production path (`…_test.csv` → `….csv`).
  static String productionPathFromTestingPath(String apiPath) {
    var path = apiPath.trim().replaceAll('\\', '/');
    if (!path.startsWith('/')) path = '/$path';
    if (!path.toLowerCase().endsWith('_test.csv')) {
      throw ArgumentError(
        'Expected a testing file path ending in _test.csv, got: $apiPath',
      );
    }
    return '${path.substring(0, path.length - '_test.csv'.length)}.csv';
  }

  /// True when [path] looks like a dedicated Testing CSV (`*_test.csv`).
  static bool isTestingCsvPath(String apiPath) {
    final path = apiPath.trim().replaceAll('\\', '/').toLowerCase();
    return path.endsWith('_test.csv');
  }

  /// Cheap URL equality (normalized). Prefer [sameDataFile] when Dropbox is available.
  static bool sameShareUrl(String a, String b) {
    final left = normalizeDropboxUrl(a).trim().toLowerCase();
    final right = normalizeDropboxUrl(b).trim().toLowerCase();
    if (left.isEmpty || right.isEmpty) return false;
    return left == right;
  }

  /// Compare Testing vs Production Current data-file URLs (path-aware when possible).
  Future<DataFileShareStatus> inspectDataFileSharing(
    FestivalWorkspace workspace, {
    bool forceRefresh = false,
  }) async {
    final testingUrl = workspace.testingPointerUrl.trim();
    final productionUrl = workspace.productionPointerUrl.trim();
    if (testingUrl.isEmpty || productionUrl.isEmpty) {
      return const DataFileShareStatus();
    }
    final pointerPair = await Future.wait([
      _currentUrls(testingUrl, forceRefresh: forceRefresh),
      _currentUrls(productionUrl, forceRefresh: forceRefresh),
    ]);
    final testUrls = pointerPair[0];
    final prodUrls = pointerPair[1];
    final artists = await sameDataFile(
      testUrls['band_list_url'] ?? '',
      prodUrls['band_list_url'] ?? '',
    );
    final schedule = await sameDataFile(
      testUrls['schedule_url'] ?? '',
      prodUrls['schedule_url'] ?? '',
    );
    final map = await sameDataFile(
      testUrls['description_map_url'] ?? '',
      prodUrls['description_map_url'] ?? '',
    );
    return DataFileShareStatus(
      artistsShared: artists,
      scheduleShared: schedule,
      mapShared: map,
    );
  }

  /// True when two share links resolve to the same Dropbox path (or equal URLs).
  Future<bool> sameDataFile(String urlA, String urlB) async {
    if (sameShareUrl(urlA, urlB)) return true;
    final a = normalizeDropboxUrl(urlA).trim();
    final b = normalizeDropboxUrl(urlB).trim();
    if (a.isEmpty || b.isEmpty) return false;
    try {
      final paths = await Future.wait([
        dropboxApi.resolveApiPath(a),
        dropboxApi.resolveApiPath(b),
      ]);
      return paths[0].toLowerCase() == paths[1].toLowerCase();
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, String>> _currentUrls(
    String pointerUrl, {
    bool forceRefresh = false,
  }) async {
    final pointer = await pointerService.fetchPointer(
      pointerUrl,
      forceRefresh: forceRefresh,
    );
    final current = pointer.current;
    if (current.isEmpty) {
      throw StateError('Pointer has no Current section: $pointerUrl');
    }
    return {
      'band_list_url': (current['artistUrl'] ?? '').trim(),
      'schedule_url': (current['scheduleUrl'] ?? '').trim(),
      'description_map_url': (current['descriptionMap'] ?? '').trim(),
      'event_year': (current['eventYear'] ?? '').trim(),
      'auto_schedule_flag': (current['AutoScheduleFlag'] ?? '').trim(),
      'auto_schedule_repeat': (current['AutoScheduleFlagRepeat'] ?? '').trim(),
    };
  }

  /// Confidential mode edits private copies stored on the workspace.
  /// Otherwise the source is the pointer's public testing URL.
  String _sourceUrl({
    required FestivalWorkspace workspace,
    required String key,
    required Map<String, String> pointerTestingUrls,
  }) {
    if (!workspace.usesConfidentialTesting) {
      return (pointerTestingUrls[key] ?? '').trim();
    }
    switch (key) {
      case 'band_list_url':
        return workspace.bandListUrl.trim();
      case 'schedule_url':
        return workspace.scheduleUrl.trim();
      case 'description_map_url':
        return workspace.descriptionMapUrl.trim();
    }
    return (pointerTestingUrls[key] ?? '').trim();
  }

  /// When the confidential file and the public testing file disagree, publish
  /// still has work even if Production already matches the confidential file.
  Future<void> _noteLiveTestingDrift({
    required PromoteDiff diff,
    required Map<String, String> testUrls,
    required FestivalWorkspace workspace,
    required bool forceRefresh,
    required String? bandsTesting,
    required String? scheduleTesting,
    required String? mapTesting,
  }) async {
    Future<void> note({
      required String key,
      required String label,
      required String? sourceText,
      required bool Function(String live) equivalent,
      required void Function() markDiffer,
    }) async {
      if (sourceText == null) return;
      final liveUrl = (testUrls[key] ?? '').trim();
      final sourceUrl = _sourceUrl(
        workspace: workspace,
        key: key,
        pointerTestingUrls: testUrls,
      );
      if (liveUrl.isEmpty || sourceUrl.isEmpty) return;
      if (await sameDataFile(sourceUrl, liveUrl)) return;
      try {
        final liveText = await fetchUrlText(
          liveUrl,
          forceRefresh: forceRefresh,
        );
        if (!equivalent(liveText)) {
          markDiffer();
          diff.messages.add(
            'Live Testing $label differs from the confidential file and will '
            'be updated on publish.',
          );
        }
      } catch (e) {
        markDiffer();
        diff.messages.add(
          'Could not compare live Testing $label with the confidential file: $e',
        );
      }
    }

    await note(
      key: 'band_list_url',
      label: 'artists',
      sourceText: bandsTesting,
      equivalent: (live) => PromoteService.bandsCsvEquivalent(
        testingCsv: bandsTesting!,
        productionCsv: live,
      ),
      markDiffer: () => diff.bandsContentDiffer = true,
    );
    await note(
      key: 'schedule_url',
      label: 'schedule',
      sourceText: scheduleTesting,
      equivalent: (live) => PromoteService.scheduleCsvEquivalent(
        testingCsv: scheduleTesting!,
        productionCsv: live,
      ),
      markDiffer: () => diff.eventsContentDiffer = true,
    );
    await note(
      key: 'description_map_url',
      label: 'description map',
      sourceText: mapTesting,
      equivalent: (live) => PromoteService.mapCsvEquivalent(
        testingCsv: mapTesting!,
        productionCsv: live,
      ),
      markDiffer: () => diff.mapContentDiffer = true,
    );
  }

  Future<String> _productionShareUrlForTestingUrl(
    String testingShareUrl,
  ) async {
    final testPath = await dropboxApi.resolveApiPath(testingShareUrl);
    final prodPath = productionPathFromTestingPath(testPath);
    return dropboxApi.shareUrlForPath(prodPath);
  }

  /// Destination production URLs for each data file.
  ///
  /// Same-year promote uses Current on the production pointer.
  /// Year-roll promote uses the non-`_test` siblings of the testing Current files
  /// (never the production pointer's existing Current URLs — those stay archived).
  Future<Map<String, String>> _destinationUrls({
    required Map<String, String> testUrls,
    required Map<String, String> prodUrls,
    required bool yearRoll,
  }) async {
    if (!yearRoll) {
      return {
        'band_list_url': prodUrls['band_list_url'] ?? '',
        'schedule_url': prodUrls['schedule_url'] ?? '',
        'description_map_url': prodUrls['description_map_url'] ?? '',
      };
    }

    Future<String> resolve(String key) async {
      final src = (testUrls[key] ?? '').trim();
      if (src.isEmpty) return '';
      // Intentional shared artists/map: Testing already points at a production
      // (non-_test) file — that file is the year-roll destination.
      try {
        final path = await dropboxApi.resolveApiPath(src);
        if (!isTestingCsvPath(path)) {
          return src;
        }
      } catch (_) {
        if (!src.toLowerCase().contains('_test.csv')) {
          return src;
        }
      }
      return _productionShareUrlForTestingUrl(src);
    }

    final resolved = await Future.wait([
      resolve('band_list_url'),
      resolve('schedule_url'),
      resolve('description_map_url'),
    ]);
    final dest = {
      'band_list_url': resolved[0],
      'schedule_url': resolved[1],
      'description_map_url': resolved[2],
    };

    // Refuse to target the old Current production files.
    for (final key in dest.keys) {
      final newUrl = (dest[key] ?? '').trim();
      final oldUrl = (prodUrls[key] ?? '').trim();
      if (newUrl.isEmpty || oldUrl.isEmpty) continue;
      final newPath = await dropboxApi.resolveApiPath(newUrl);
      final oldPath = await dropboxApi.resolveApiPath(oldUrl);
      if (newPath.toLowerCase() == oldPath.toLowerCase()) {
        throw StateError(
          'Year-roll destination for $key resolved to the existing production '
          'Current file ($oldPath). New-year production files must be separate '
          'so $key for the prior year is left unchanged.',
        );
      }
    }

    return dest;
  }

  static int countCsvRows(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return 0;
    return lines.length - 1;
  }

  /// Band names present in [testingCsv] but not in [productionCsv] (case-insensitive).
  static List<String> addedBandsFromCsv({
    required String testingCsv,
    required String productionCsv,
  }) {
    return _bandsOnlyIn(presentCsv: testingCsv, absentCsv: productionCsv);
  }

  /// Band names present in [productionCsv] but not in [testingCsv] (case-insensitive).
  static List<String> removedBandsFromCsv({
    required String testingCsv,
    required String productionCsv,
  }) {
    return _bandsOnlyIn(presentCsv: productionCsv, absentCsv: testingCsv);
  }

  static List<String> _bandsOnlyIn({
    required String presentCsv,
    required String absentCsv,
  }) {
    final present = PointerService.parseLineupCsv(presentCsv);
    final absent = PointerService.parseLineupCsv(absentCsv);
    final absentKeys = {for (final b in absent) b.name.toLowerCase()};
    final names = <String>[];
    for (final b in present) {
      if (!absentKeys.contains(b.name.toLowerCase())) {
        names.add(b.name);
      }
    }
    names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names;
  }

  /// Detected names whose trimmed lowercase form is in [selected].
  /// Keeps detected spelling and order.
  static List<String> namesSelectedForAnnouncement({
    required List<String> detected,
    required List<String> selected,
  }) {
    final wanted = <String>{
      for (final name in selected)
        if (name.trim().isNotEmpty) name.trim().toLowerCase(),
    };
    return [
      for (final name in detected)
        if (wanted.contains(name.trim().toLowerCase())) name,
    ];
  }

  /// "1 addition", "2 additions and 1 removal", or "no lineup changes".
  static String lineupChangePhrase({int added = 0, int removed = 0}) {
    final parts = <String>[];
    if (added > 0) {
      parts.add('$added addition${added == 1 ? '' : 's'}');
    }
    if (removed > 0) {
      parts.add('$removed removal${removed == 1 ? '' : 's'}');
    }
    if (parts.isEmpty) return 'no lineup changes';
    return parts.join(' and ');
  }

  static String _bandFingerprint(BandRow band) {
    final keys = band.fields.keys.toList()..sort();
    return keys
        .map((k) => '$k=${(band.fields[k] ?? '').trim()}')
        .join('\u001f');
  }

  static List<String> bandChangeDetailLines({
    required String testingCsv,
    required String productionCsv,
    int maxNames = 8,
  }) {
    final testing = PointerService.parseLineupCsvPreservingOrder(testingCsv);
    final production = PointerService.parseLineupCsvPreservingOrder(
      productionCsv,
    );
    final prodByName = {for (final b in production) b.name.toLowerCase(): b};
    final testByName = {for (final b in testing) b.name.toLowerCase(): b};

    final added = <String>[];
    final removed = <String>[];
    final updated = <String>[];
    for (final b in testing) {
      final key = b.name.toLowerCase();
      final prod = prodByName[key];
      if (prod == null) {
        added.add(b.name);
      } else if (_bandFingerprint(b) != _bandFingerprint(prod)) {
        updated.add(b.name);
      }
    }
    for (final b in production) {
      if (!testByName.containsKey(b.name.toLowerCase())) {
        removed.add(b.name);
      }
    }

    added.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    removed.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    updated.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return _formatChangeGroups(
      label: 'Artists',
      added: added,
      removed: removed,
      updated: updated,
      maxNames: maxNames,
    );
  }

  static String _scheduleEventLabel(ScheduleEvent event) {
    final parts = <String>[event.band.trim()];
    if (event.day.trim().isNotEmpty) {
      parts.add(event.day.trim());
    } else if (event.date.trim().isNotEmpty) {
      parts.add(event.date.trim());
    }
    if (event.startTime.trim().isNotEmpty) {
      parts.add(event.startTime.trim());
    }
    if (event.location.trim().isNotEmpty) {
      parts.add('@ ${event.location.trim()}');
    }
    return parts.join(' · ');
  }

  static List<String> scheduleChangeDetailLines({
    required String testingCsv,
    required String productionCsv,
    int maxNames = 10,
  }) {
    final testing = ScheduleService.parseEvents(testingCsv);
    final production = ScheduleService.parseEvents(productionCsv);

    String keyOf(ScheduleEvent e) => ScheduleStagingCoordinator.eventKey(
      band: e.band,
      location: e.location,
      date: e.date,
      startTime: e.startTime,
    );

    String fingerprint(ScheduleEvent e) =>
        ScheduleStagingCoordinator.eventFingerprintFromCsvRow(e.asRow());

    final prodByKey = {for (final e in production) keyOf(e): e};
    final testByKey = {for (final e in testing) keyOf(e): e};

    final added = <String>[];
    final removed = <String>[];
    final updated = <String>[];
    for (final e in testing) {
      final key = keyOf(e);
      final prod = prodByKey[key];
      if (prod == null) {
        added.add(_scheduleEventLabel(e));
      } else if (fingerprint(e) != fingerprint(prod)) {
        updated.add(_scheduleEventLabel(e));
      }
    }
    for (final e in production) {
      if (!testByKey.containsKey(keyOf(e))) {
        removed.add(_scheduleEventLabel(e));
      }
    }

    added.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    removed.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    updated.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return _formatChangeGroups(
      label: 'Schedule',
      added: added,
      removed: removed,
      updated: updated,
      maxNames: maxNames,
    );
  }

  static List<String> mapChangeDetailLines({
    required String testingCsv,
    required String productionCsv,
    int maxNames = 8,
  }) {
    final testingRows = parseCsvMaps(testingCsv);
    final productionRows = parseCsvMaps(productionCsv);

    String bandOf(Map<String, String> row) => (row['Band'] ?? '').trim();
    String fingerprint(Map<String, String> row) => [
      bandOf(row).toLowerCase(),
      (row['URL'] ?? '').trim(),
      (row['Date'] ?? '').trim(),
    ].join('\u001f');

    final prodByBand = <String, Map<String, String>>{};
    for (final row in productionRows) {
      final band = bandOf(row);
      if (band.isEmpty || band.toLowerCase() == 'band') continue;
      prodByBand[band.toLowerCase()] = row;
    }
    final testByBand = <String, Map<String, String>>{};
    for (final row in testingRows) {
      final band = bandOf(row);
      if (band.isEmpty || band.toLowerCase() == 'band') continue;
      testByBand[band.toLowerCase()] = row;
    }

    final added = <String>[];
    final removed = <String>[];
    final updated = <String>[];
    for (final entry in testByBand.entries) {
      final band = bandOf(entry.value);
      final prod = prodByBand[entry.key];
      if (prod == null) {
        added.add(band);
      } else if (fingerprint(entry.value) != fingerprint(prod)) {
        updated.add(band);
      }
    }
    for (final entry in prodByBand.entries) {
      if (!testByBand.containsKey(entry.key)) {
        removed.add(bandOf(entry.value));
      }
    }

    added.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    removed.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    updated.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return _formatChangeGroups(
      label: 'Descriptions',
      added: added,
      removed: removed,
      updated: updated,
      maxNames: maxNames,
    );
  }

  /// True when parsed artist rows match (ignores trailing commas, row order, etc.).
  static bool bandsCsvEquivalent({
    required String testingCsv,
    required String productionCsv,
  }) {
    return bandChangeDetailLines(
      testingCsv: testingCsv,
      productionCsv: productionCsv,
    ).isEmpty;
  }

  /// True when parsed schedule events match (ignores header/empty-file formatting).
  static bool scheduleCsvEquivalent({
    required String testingCsv,
    required String productionCsv,
  }) {
    return scheduleChangeDetailLines(
      testingCsv: testingCsv,
      productionCsv: productionCsv,
    ).isEmpty;
  }

  /// True when parsed description map rows match.
  static bool mapCsvEquivalent({
    required String testingCsv,
    required String productionCsv,
  }) {
    return mapChangeDetailLines(
      testingCsv: testingCsv,
      productionCsv: productionCsv,
    ).isEmpty;
  }

  static List<String> _formatChangeGroups({
    required String label,
    required List<String> added,
    required List<String> removed,
    required List<String> updated,
    required int maxNames,
  }) {
    final lines = <String>[];
    void addGroup(String verb, List<String> names) {
      if (names.isEmpty) return;
      final shown = names.take(maxNames).toList();
      final tail = names.length - shown.length;
      final suffix = tail > 0 ? ' (and $tail more)' : '';
      lines.add('$label — ${names.length} $verb: ${shown.join('; ')}$suffix');
    }

    addGroup('added in Testing', added);
    addGroup('removed from Testing', removed);
    addGroup('edited in Testing', updated);
    return lines;
  }

  /// Short push body. Band names lead. Additions come before removals.
  ///
  /// One band stays on the same line as its verb. Several bands are listed
  /// one per line, then the verb. A mixed change names the festival once,
  /// on the removal clause.
  static String bandAnnouncementText({
    required String festivalName,
    List<String> added = const [],
    List<String> removed = const [],
  }) {
    final label = festivalName.trim().isEmpty
        ? 'the festival'
        : festivalName.trim();
    final adds = _cleanBandNames(added);
    final removes = _cleanBandNames(removed);
    if (adds.isEmpty && removes.isEmpty) return '';
    if (removes.isEmpty) {
      return _announcementClause(adds, 'added to $label');
    }
    if (adds.isEmpty) {
      return _announcementClause(removes, 'removed from $label');
    }
    return '${_announcementClause(adds, 'added')}\n'
        '${_announcementClause(removes, 'removed from $label')}';
  }

  static List<String> _cleanBandNames(List<String> names) {
    return [
      for (final name in names)
        if (name.trim().isNotEmpty) name.trim(),
    ];
  }

  static String _announcementClause(List<String> names, String verb) {
    if (names.length == 1) return '${names.first} $verb';
    return '${names.join('\n')}\n$verb';
  }

  /// `bandAnnouncements-YYYY-MM-DD-HH-MM-SS.pending`
  static String bandAnnouncementPendingFileName(DateTime when) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'bandAnnouncements-${when.year}-'
        '${two(when.month)}-${two(when.day)}-'
        '${two(when.hour)}-${two(when.minute)}-${two(when.second)}.pending';
  }

  /// `customAlert-YYYY-MM-DD-HH-MM-SS.pending`
  static String customAlertPendingFileName(DateTime when) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'customAlert-${when.year}-'
        '${two(when.month)}-${two(when.day)}-'
        '${two(when.hour)}-${two(when.minute)}-${two(when.second)}.pending';
  }

  Future<PromoteDiff> preview(
    FestivalWorkspace workspace, {
    bool forceRefresh = false,
    bool includeChangeDetails = true,
    String? scheduleTestingCsvOverride,
    String? artistsTestingCsvOverride,
    String? descriptionMapTestingCsvOverride,
  }) async {
    final testingUrl = workspace.testingPointerUrl.trim();
    final productionUrl = workspace.productionPointerUrl.trim();
    if (testingUrl.isEmpty) {
      throw StateError('Testing pointer URL is not configured.');
    }
    if (productionUrl.isEmpty) {
      throw StateError('Production pointer URL is not configured.');
    }

    final pointerPair = await Future.wait([
      _currentUrls(testingUrl, forceRefresh: forceRefresh),
      _currentUrls(productionUrl, forceRefresh: forceRefresh),
    ]);
    final testUrls = pointerPair[0];
    final prodUrls = pointerPair[1];
    final testingYear = testUrls['event_year'] ?? '';
    final productionYear = prodUrls['event_year'] ?? '';
    final yearRoll =
        testingYear.isNotEmpty &&
        productionYear.isNotEmpty &&
        testingYear != productionYear;

    final destUrls = await _destinationUrls(
      testUrls: testUrls,
      prodUrls: prodUrls,
      yearRoll: yearRoll,
    );

    final confidential = workspace.usesConfidentialTesting;
    final diff = PromoteDiff(
      testingYear: testingYear,
      productionYear: productionYear,
    );
    if (confidential) {
      diff.messages.add(
        'Confidential working files are copied to the live Testing files and '
        'Production together. Those working files are not listed on the pointer.',
      );
    }

    if (yearRoll) {
      diff.messages.add(
        'Production pointer will be rewritten: archive Current as '
        '$productionYear, set Current to $testingYear.',
      );
      diff.messages.add(
        'Data is written only to $testingYear production files; '
        '$productionYear production files are left unchanged.',
      );
    }

    Future<void> noteShare(String key, String label) async {
      final tUrl = _sourceUrl(
        workspace: workspace,
        key: key,
        pointerTestingUrls: testUrls,
      );
      final pUrl = (destUrls[key] ?? '').trim();
      if (tUrl.isEmpty || pUrl.isEmpty) return;
      if (!await sameDataFile(tUrl, pUrl)) return;
      if (key == 'schedule_url') {
        diff.scheduleShared = true;
        throw StateError(
          'Schedule Testing and Production resolve to the same file. '
          'Schedule must use a separate Testing file — fix the Testing pointer '
          'before publishing.',
        );
      }
      if (key == 'band_list_url') diff.artistsShared = true;
      if (key == 'description_map_url') diff.mapShared = true;
      diff.messages.add(
        '$label: Testing and Production share the same file '
        '(edits are live; Publish will skip copy).',
      );
    }

    await Future.wait([
      noteShare('band_list_url', 'Artists'),
      noteShare('schedule_url', 'Schedule'),
      noteShare('description_map_url', 'Description map'),
    ]);

    Future<({String? testing, String? production, String? error})> loadPair(
      String key,
      String label, {
      String? testingOverride,
    }) async {
      final tUrl = _sourceUrl(
        workspace: workspace,
        key: key,
        pointerTestingUrls: testUrls,
      );
      final pUrl = destUrls[key] ?? '';
      if (tUrl.isEmpty || pUrl.isEmpty) {
        return (
          testing: null,
          production: null,
          error: 'Missing URL for $label on testing or production target.',
        );
      }
      try {
        final texts = await Future.wait([
          testingOverride != null
              ? Future<String>.value(testingOverride)
              : fetchUrlText(tUrl, forceRefresh: forceRefresh),
          fetchUrlText(pUrl, forceRefresh: forceRefresh),
        ]);
        return (testing: texts[0], production: texts[1], error: null);
      } catch (e) {
        return (
          testing: null,
          production: null,
          error: 'Could not fetch $label: $e',
        );
      }
    }

    final loaded = await Future.wait([
      loadPair(
        'band_list_url',
        'artists',
        testingOverride: artistsTestingCsvOverride,
      ),
      loadPair(
        'schedule_url',
        'schedule',
        testingOverride: scheduleTestingCsvOverride,
      ),
      loadPair(
        'description_map_url',
        'description map',
        testingOverride: descriptionMapTestingCsvOverride,
      ),
    ]);

    final bands = loaded[0];
    if (bands.error != null) {
      diff.messages.add(bands.error!);
    } else {
      diff.bandsTesting = countCsvRows(bands.testing!);
      diff.bandsProduction = countCsvRows(bands.production!);
      diff.bandsContentDiffer =
          !diff.artistsShared &&
          !bandsCsvEquivalent(
            testingCsv: bands.testing!,
            productionCsv: bands.production!,
          );
      if (includeChangeDetails) {
        diff.addedBandNames = addedBandsFromCsv(
          testingCsv: bands.testing!,
          productionCsv: bands.production!,
        );
        diff.removedBandNames = removedBandsFromCsv(
          testingCsv: bands.testing!,
          productionCsv: bands.production!,
        );
        if (diff.bandsContentDiffer && !diff.artistsShared) {
          diff.changeDetailLines.addAll(
            bandChangeDetailLines(
              testingCsv: bands.testing!,
              productionCsv: bands.production!,
            ),
          );
        }
        if (diff.addedBandNames.isNotEmpty ||
            diff.removedBandNames.isNotEmpty) {
          diff.messages.add(
            '${lineupChangePhrase(added: diff.addedBandNames.length, removed: diff.removedBandNames.length)} '
            'vs production.',
          );
        }
      }
    }

    final schedule = loaded[1];
    if (schedule.error != null) {
      diff.messages.add(schedule.error!);
    } else {
      diff.eventsTesting = countCsvRows(schedule.testing!);
      diff.eventsProduction = countCsvRows(schedule.production!);
      diff.eventsContentDiffer =
          !diff.scheduleShared &&
          !scheduleCsvEquivalent(
            testingCsv: schedule.testing!,
            productionCsv: schedule.production!,
          );
      if (includeChangeDetails &&
          diff.eventsContentDiffer &&
          !diff.scheduleShared) {
        diff.changeDetailLines.addAll(
          scheduleChangeDetailLines(
            testingCsv: schedule.testing!,
            productionCsv: schedule.production!,
          ),
        );
      }
    }

    final map = loaded[2];
    if (map.error != null) {
      diff.messages.add(map.error!);
    } else {
      diff.mapRowsTesting = countCsvRows(map.testing!);
      diff.mapRowsProduction = countCsvRows(map.production!);
      diff.mapContentDiffer =
          !diff.mapShared &&
          !mapCsvEquivalent(
            testingCsv: map.testing!,
            productionCsv: map.production!,
          );
      if (includeChangeDetails && diff.mapContentDiffer && !diff.mapShared) {
        diff.changeDetailLines.addAll(
          mapChangeDetailLines(
            testingCsv: map.testing!,
            productionCsv: map.production!,
          ),
        );
      }
    }

    final testingPrompt = AttendeeSchedulePrompt.fromFlagValues(
      testUrls['auto_schedule_flag'],
      testUrls['auto_schedule_repeat'],
    );
    final productionPrompt = AttendeeSchedulePrompt.fromFlagValues(
      prodUrls['auto_schedule_flag'],
      prodUrls['auto_schedule_repeat'],
    );
    diff.attendeePromptDiffer = testingPrompt != productionPrompt;
    if (diff.attendeePromptDiffer && includeChangeDetails) {
      diff.changeDetailLines.add(
        'Attendee schedule prompt: ${productionPrompt.label} → ${testingPrompt.label}',
      );
    }

    if (confidential) {
      await _noteLiveTestingDrift(
        diff: diff,
        testUrls: testUrls,
        workspace: workspace,
        forceRefresh: forceRefresh,
        bandsTesting: bands.testing,
        scheduleTesting: schedule.testing,
        mapTesting: map.testing,
      );
    }

    if (!diff.hasPublishableChanges && !diff.scheduleShared) {
      diff.messages.add(
        confidential
            ? 'Confidential working files already match live Testing and '
                  'Production — nothing to publish.'
            : 'Testing and Production data files match — nothing to publish.',
      );
    }

    return diff;
  }

  /// Header badge / background check: row counts and differ flags only.
  Future<PromoteDiff> previewQuick(
    FestivalWorkspace workspace, {
    bool forceRefresh = false,
    String? scheduleTestingCsvOverride,
    String? artistsTestingCsvOverride,
    String? descriptionMapTestingCsvOverride,
  }) {
    return preview(
      workspace,
      forceRefresh: forceRefresh,
      includeChangeDetails: false,
      scheduleTestingCsvOverride: scheduleTestingCsvOverride,
      artistsTestingCsvOverride: artistsTestingCsvOverride,
      descriptionMapTestingCsvOverride: descriptionMapTestingCsvOverride,
    );
  }

  /// Copy testing CSV contents onto production files in place.
  ///
  /// When testing and production event years differ:
  /// - Writes only to new-year production siblings of the testing files
  /// - Leaves the prior-year production Current files unchanged
  /// - Rewrites the production pointer (archive Current → old year, point
  ///   Current at the new-year production files)
  ///
  /// Same-year promote copies the attendee schedule prompt onto the production
  /// pointer when Testing and Production disagree, and writes data files to
  /// Current URLs.
  ///
  /// Only promotes files the workspace can edit (bands / schedule / map).
  ///
  /// When [announcement] is set, only those checked names are queued.
  /// Null announces every addition and removal detected at publish time.
  Future<PromoteDiff> promote(
    FestivalWorkspace workspace, {
    BandAnnouncementSelection? announcement,
  }) async {
    final testingUrl = workspace.testingPointerUrl.trim();
    final productionUrl = workspace.productionPointerUrl.trim();
    if (testingUrl.isEmpty) {
      throw StateError('Testing pointer URL is not configured.');
    }
    if (productionUrl.isEmpty) {
      throw StateError('Production pointer URL is not configured.');
    }
    if (testingUrl == productionUrl) {
      throw StateError(
        'Testing and production pointers must be different URLs.',
      );
    }

    final pointerPair = await Future.wait([
      _currentUrls(testingUrl),
      _currentUrls(productionUrl),
    ]);
    final testUrls = pointerPair[0];
    final prodUrls = pointerPair[1];
    final testingYear = (testUrls['event_year'] ?? '').trim();
    final productionYear = (prodUrls['event_year'] ?? '').trim();
    final yearRoll =
        testingYear.isNotEmpty &&
        productionYear.isNotEmpty &&
        testingYear != productionYear;

    // Resolve destinations before preview so year-roll path guards run first.
    final destUrls = await _destinationUrls(
      testUrls: testUrls,
      prodUrls: prodUrls,
      yearRoll: yearRoll,
    );

    // Reuses URL text cache filled by the Publish preview (reads stay local).
    final diff = await preview(workspace);

    final jobs = <({String key, String label, bool enabled})>[
      (key: 'band_list_url', label: 'lineup', enabled: workspace.canEditBands),
      (
        key: 'schedule_url',
        label: 'schedule',
        enabled: workspace.canEditSchedule,
      ),
      (
        key: 'description_map_url',
        label: 'description map',
        enabled: workspace.canEditDescriptions,
      ),
    ];

    var anyEnabled = false;
    var lineupPromoted = false;
    String? testingLineupText;
    String? productionLineupBeforeText;

    for (final job in jobs) {
      if (!job.enabled) {
        diff.messages.add('${job.label}: skipped (no write access).');
        continue;
      }
      anyEnabled = true;
      final src = _sourceUrl(
        workspace: workspace,
        key: job.key,
        pointerTestingUrls: testUrls,
      );
      final live = (testUrls[job.key] ?? '').trim();
      final dest = destUrls[job.key] ?? '';
      final archivedProd = (prodUrls[job.key] ?? '').trim();
      if (src.isEmpty || dest.isEmpty) {
        throw StateError(
          'Cannot promote ${job.label}: missing URL on pointer.',
        );
      }
      if (workspace.usesConfidentialTesting) {
        if (live.isEmpty) {
          throw StateError(
            'Cannot promote ${job.label}: missing live Testing URL on the pointer.',
          );
        }
        if (await sameDataFile(src, live)) {
          throw StateError(
            'Confidential ${job.label} is not separate from the live Testing file. '
            'Save configuration with Confidential testing files checked, then try again.',
          );
        }
        if (job.key == 'schedule_url' && await sameDataFile(src, dest)) {
          throw StateError(
            'Confidential schedule and Production resolve to the same file. '
            'Refusing to publish.',
          );
        }
        try {
          final text = await fetchUrlText(src);
          if (job.key == 'band_list_url') {
            String productionBefore = '';
            try {
              productionBefore = await fetchUrlText(dest);
            } catch (_) {
              productionBefore = '';
            }
            testingLineupText = text;
            productionLineupBeforeText = productionBefore;
          }
          await dropboxApi.uploadTextInPlace(live, text);
          if (!await sameDataFile(live, dest)) {
            if (yearRoll && archivedProd.isNotEmpty) {
              final destPath = await dropboxApi.resolveApiPath(dest);
              final archivedPath = await dropboxApi.resolveApiPath(
                archivedProd,
              );
              if (destPath.toLowerCase() == archivedPath.toLowerCase()) {
                throw StateError(
                  'Refusing to overwrite $productionYear production ${job.label} '
                  '($archivedPath). Year-roll data must go to a separate $testingYear file.',
                );
              }
            }
            await dropboxApi.uploadTextInPlace(dest, text);
          }
          if (job.key == 'band_list_url') {
            lineupPromoted = true;
          }
          diff.messages.add(
            'Updated live Testing and Production ${job.label} from the confidential file.',
          );
        } catch (e) {
          if (e is StateError &&
              e.message.startsWith('Refusing to overwrite')) {
            rethrow;
          }
          throw StateError('Failed promoting ${job.label}: $e');
        }
        continue;
      }
      if (await sameDataFile(src, dest)) {
        if (job.key == 'schedule_url') {
          throw StateError(
            'Schedule Testing and Production resolve to the same file. '
            'Schedule must use a separate Testing file — refusing to publish.',
          );
        }
        diff.messages.add(
          '${job.label}: testing and production share the same file — skipped copy.',
        );
        continue;
      }
      if (yearRoll && archivedProd.isNotEmpty) {
        final destPath = await dropboxApi.resolveApiPath(dest);
        final archivedPath = await dropboxApi.resolveApiPath(archivedProd);
        if (destPath.toLowerCase() == archivedPath.toLowerCase()) {
          throw StateError(
            'Refusing to overwrite $productionYear production ${job.label} '
            '($archivedPath). Year-roll data must go to a separate $testingYear file.',
          );
        }
      }
      try {
        final text = await fetchUrlText(src);
        String productionBefore = '';
        if (job.key == 'band_list_url') {
          try {
            productionBefore = await fetchUrlText(dest);
          } catch (_) {
            productionBefore = '';
          }
          testingLineupText = text;
          productionLineupBeforeText = productionBefore;
        }
        await dropboxApi.uploadTextInPlace(dest, text);
        if (job.key == 'band_list_url') {
          lineupPromoted = true;
        }
        diff.messages.add(
          yearRoll
              ? 'Wrote testing ${job.label} → $testingYear production file '
                    '(left $productionYear file unchanged).'
              : 'Updated production ${job.label} in place.',
        );
      } catch (e) {
        throw StateError('Failed promoting ${job.label}: $e');
      }
    }

    if (!anyEnabled && !diff.attendeePromptDiffer) {
      throw StateError(
        'No writable data files to promote. Check File access in Settings.',
      );
    }

    if (lineupPromoted &&
        testingLineupText != null &&
        productionLineupBeforeText != null) {
      final detectedAdded = addedBandsFromCsv(
        testingCsv: testingLineupText,
        productionCsv: productionLineupBeforeText,
      );
      final detectedRemoved = removedBandsFromCsv(
        testingCsv: testingLineupText,
        productionCsv: productionLineupBeforeText,
      );
      diff.addedBandNames = detectedAdded;
      diff.removedBandNames = detectedRemoved;
      final added = announcement == null
          ? detectedAdded
          : namesSelectedForAnnouncement(
              detected: detectedAdded,
              selected: announcement.addedNames,
            );
      final removed = announcement == null
          ? detectedRemoved
          : namesSelectedForAnnouncement(
              detected: detectedRemoved,
              selected: announcement.removedNames,
            );
      if (added.isNotEmpty || removed.isNotEmpty) {
        await _enqueueBandAnnouncement(workspace, diff, added, removed);
      } else if (detectedAdded.isNotEmpty || detectedRemoved.isNotEmpty) {
        diff.messages.add(
          'Band announcement skipped: no checked lineup changes to announce.',
        );
      }
    }

    if (yearRoll) {
      final artistUrl = destUrls['band_list_url'] ?? '';
      final scheduleUrl = destUrls['schedule_url'] ?? '';
      final mapUrl = destUrls['description_map_url'] ?? '';
      if (artistUrl.isEmpty || scheduleUrl.isEmpty || mapUrl.isEmpty) {
        throw StateError(
          'Cannot rewrite production pointer: missing new-year production URLs.',
        );
      }
      final productionText = await fetchUrlText(productionUrl);
      var rewritten = FestivalYearService.rewritePointerText(
        pointerText: productionText,
        oldYear: productionYear,
        newYear: testingYear,
        artistUrl: artistUrl,
        scheduleUrl: scheduleUrl,
        descriptionMapUrl: mapUrl,
      );
      if (diff.attendeePromptDiffer) {
        rewritten = _productionPointerWithTestingPrompt(
          productionPointerText: rewritten,
          testUrls: testUrls,
        );
      }
      await dropboxApi.uploadTextInPlace(productionUrl, rewritten);
      diff.messages.add(
        'Updated production pointer: archived $productionYear (files unchanged), '
        'Current is now $testingYear.',
      );
      if (diff.attendeePromptDiffer) {
        diff.messages.add(_attendeePromptPublishedMessage(testUrls));
      }
    } else if (diff.attendeePromptDiffer) {
      final productionText = await fetchUrlText(
        productionUrl,
        forceRefresh: true,
      );
      final rewritten = _productionPointerWithTestingPrompt(
        productionPointerText: productionText,
        testUrls: testUrls,
      );
      if (rewritten != productionText) {
        await dropboxApi.uploadTextInPlace(productionUrl, rewritten);
      }
      diff.messages.add(_attendeePromptPublishedMessage(testUrls));
    }

    return diff;
  }

  static String _productionPointerWithTestingPrompt({
    required String productionPointerText,
    required Map<String, String> testUrls,
  }) {
    return AttendeeSchedulePrompt.fromFlagValues(
      testUrls['auto_schedule_flag'],
      testUrls['auto_schedule_repeat'],
    ).applyToPointerText(productionPointerText);
  }

  static String _attendeePromptPublishedMessage(Map<String, String> testUrls) {
    final prompt = AttendeeSchedulePrompt.fromFlagValues(
      testUrls['auto_schedule_flag'],
      testUrls['auto_schedule_repeat'],
    );
    return 'Updated production attendee schedule prompt to ${prompt.label}.';
  }

  Future<void> _enqueueBandAnnouncement(
    FestivalWorkspace workspace,
    PromoteDiff diff,
    List<String> addedBands,
    List<String> removedBands,
  ) async {
    final phrase = lineupChangePhrase(
      added: addedBands.length,
      removed: removedBands.length,
    );
    final folderUrl = workspace.alertFolderUrl.trim();
    if (folderUrl.isEmpty) {
      diff.messages.add(
        'Band announcement skipped: no alert folder URL in Settings ($phrase).',
      );
      return;
    }
    if (!workspace.canEditAlerts) {
      diff.messages.add(
        'Band announcement skipped: no write access to alert folder '
        '($phrase). Fix access in Settings.',
      );
      return;
    }

    final body = bandAnnouncementText(
      festivalName: workspace.festivalName,
      added: addedBands,
      removed: removedBands,
    );
    final fileName = bandAnnouncementPendingFileName(DateTime.now());
    try {
      await dropboxApi.uploadTextInFolder(
        folderShareUrl: folderUrl,
        fileName: fileName,
        text: body,
      );
      diff.announcedAddedBandNames = addedBands;
      diff.announcedRemovedBandNames = removedBands;
      diff.announcementBody = body;
      diff.messages.add('Queued band announcement ($fileName) for $phrase.');
    } catch (e) {
      diff.messages.add('Failed to queue band announcement for $phrase: $e');
    }
  }

  /// Resolve Current URLs from a pointer (exposed for tests / diagnostics).
  Future<PointerFile> fetchPointer(String url) =>
      pointerService.fetchPointer(url);
}
