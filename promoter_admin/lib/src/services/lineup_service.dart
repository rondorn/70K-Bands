import 'package:flutter/foundation.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/csv_staging.dart';
import 'package:promoter_admin/src/services/csv_util.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/emergency_local_mode_support.dart';
import 'package:promoter_admin/src/services/pointer_service.dart';
import 'package:promoter_admin/src/services/youtube_url.dart';

/// Lineup read/write against the testing band list URL (edit in place via Dropbox).
class LineupService {
  LineupService({
    required this.pointerService,
    required this.dropboxApi,
    CsvStagingCoordinator? staging,
  }) : staging = staging ??
            CsvStagingCoordinator(
              dropboxApi: dropboxApi,
              channelSuffix: 'artists',
              displayName: 'Artists',
              resolveUrl: (workspace) async {
                if (workspace.usesEmergencyLocalMode) {
                  final path = workspace.emergencyLocalPaths.artistsCsv.trim();
                  if (path.isEmpty) {
                    throw StateError('Artists CSV path is not configured.');
                  }
                  return path;
                }
                var url = workspace.bandListUrl.trim();
                if (url.isEmpty) {
                  final refreshed = await pointerService.applyTestingPointer(
                    workspace,
                  );
                  url = refreshed.bandListUrl.trim();
                }
                if (url.isEmpty) {
                  throw StateError('Testing pointer has no Current::artistUrl.');
                }
                return url;
              },
              pendingChangeCounter: (stagingCsv, syncedCsv) async {
                return CsvStagingCoordinator.pendingRowKeyCount(
                  stagingCsv: stagingCsv,
                  syncedCsv: syncedCsv,
                  keyColumn: 'bandName',
                  skipKeyLower: 'bandname',
                );
              },
              mergeKeyColumn: 'bandName',
              mergeSkipKeyLower: 'bandname',
            );

  final PointerService pointerService;
  final DropboxApi dropboxApi;
  final CsvStagingCoordinator staging;

  CsvSyncStatus get syncStatus => staging.status;

  void addSyncListener(VoidCallback listener) => staging.addListener(listener);

  void removeSyncListener(VoidCallback listener) =>
      staging.removeListener(listener);

  static const fields = [
    'bandName',
    'officalSite',
    'imageUrl',
    'youtube',
    'metalArchives',
    'wikipedia',
    'country',
    'genre',
    'noteworthy',
    'priorYears',
    // Title Case to match schedule Day / iOS BandCSVImporter (also accepts lowercase day).
    'Day',
  ];

  /// CSV columns for the lineup file; includes city/state when enabled.
  static List<String> fieldsFor({required bool useCityState}) {
    if (!useCityState) return fields;
    return [...fields, 'city', 'state'];
  }

  Future<List<BandRow>> load(
    FestivalWorkspace workspace, {
    bool forceRefresh = false,
  }) async {
    final text = forceRefresh
        ? await staging.reloadFromPublished(
            workspace,
            forceRefresh: true,
          )
        : await staging.loadWorkingCsv(workspace);
    return PointerService.parseLineupCsv(text);
  }

  /// Local staging only — no network seed. See [CsvStagingSoftLoad].
  Future<({List<BandRow> bands, bool shouldRefreshInBackground})> loadSoft(
    FestivalWorkspace workspace,
  ) async {
    final soft = await staging.loadWorkingCsvSoft(workspace);
    return (
      bands: PointerService.parseLineupCsv(soft.csvText),
      shouldRefreshInBackground: soft.shouldRefreshInBackground,
    );
  }

  /// Background Dropbox reload when safe. Null if skipped (unsynced edits).
  Future<List<BandRow>?> refreshInBackground(
    FestivalWorkspace workspace,
  ) async {
    final text = await staging.refreshPublishedInBackground(workspace);
    if (text == null) return null;
    return PointerService.parseLineupCsv(text);
  }

  /// Save locally immediately and queue a background Dropbox sync.
  ///
  /// Fetches the live artists CSV first and overlays only this device's row
  /// edits so bands added elsewhere (automation, another admin) are kept.
  Future<List<BandRow>> save(
    FestivalWorkspace workspace,
    List<BandRow> bands,
  ) async {
    var csv = toCsv(
      bands,
      useCityState: workspace.useCityStateField,
    );
    try {
      csv = await staging.mergeLocalCsvWithPublished(workspace, csv);
    } catch (e) {
      debugPrint('Artists merge skipped (saving local copy): $e');
    }
    csv = normalizeYoutubeUrlsInLineupCsv(csv);
    await staging.saveLocalAndQueue(workspace, csv);
    return PointerService.parseLineupCsvPreservingOrder(csv);
  }

  Future<void> flushSync(FestivalWorkspace workspace) =>
      staging.flushSync(workspace);

  void dispose() => staging.dispose();

  /// The lineup row whose band name matches [name], ignoring case.
  ///
  /// [exceptIndex] skips the row being edited so that artist can keep its
  /// own name. Band name is the lineup key, so a second row with the same
  /// name would replace the first on save.
  static BandRow? bandNamed(
    List<BandRow> bands,
    String name, {
    int? exceptIndex,
  }) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return null;
    for (var i = 0; i < bands.length; i++) {
      if (exceptIndex != null && i == exceptIndex) continue;
      if (bands[i].name.toLowerCase() == key) return bands[i];
    }
    return null;
  }

  static String toCsv(
    List<BandRow> bands, {
    bool useCityState = false,
  }) {
    return mapsToCsv(
      fieldsFor(useCityState: useCityState),
      bands.map((b) {
        final fields = Map<String, String>.from(b.fields);
        final youtube = fields['youtube'];
        if (youtube != null) {
          fields['youtube'] = normalizeYoutubeUrlForInstalledIos(youtube);
        }
        return fields;
      }).toList(),
    );
  }
}
