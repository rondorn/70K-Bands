import 'dart:io';

import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/artists_export/artist_poster.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/emergency_local_mode_support.dart';
import 'package:promoter_admin/src/services/local_content_store.dart';

/// Reads and writes [ArtistPosterMeta] beside the lineup file.
///
/// Dropbox festivals use the artists directory that holds the current lineup
/// CSV (the public testing file, or the confidential copy when that is on).
/// Local File Mode writes the same kind of file next to the local CSV.
/// The pointer is not updated.
class ArtistPosterStore {
  const ArtistPosterStore(this.dropboxApi);

  final DropboxApi dropboxApi;

  Future<ArtistPosterMeta> load(FestivalWorkspace workspace) async {
    final path = await pathFor(workspace);
    if (workspace.usesEmergencyLocalMode) {
      final file = File(LocalContentStore.expandPath(path));
      if (!await file.exists()) return ArtistPosterMeta.empty;
      return ArtistPosterMeta.parse(await LocalContentStore.readText(path));
    }
    if (!await dropboxApi.fileExists(path)) return ArtistPosterMeta.empty;
    return ArtistPosterMeta.parse(await dropboxApi.downloadTextAtPath(path));
  }

  Future<void> save(FestivalWorkspace workspace, ArtistPosterMeta meta) async {
    final path = await pathFor(workspace);
    final text = meta.toPrettyJson();
    if (workspace.usesEmergencyLocalMode) {
      await LocalContentStore.writeText(path, text);
      return;
    }
    await dropboxApi.uploadTextAtPath(path, text);
  }

  Future<String> pathFor(FestivalWorkspace workspace) async {
    if (workspace.usesEmergencyLocalMode) {
      final csv = workspace.emergencyLocalPaths.artistsCsv.trim();
      if (csv.isEmpty) {
        throw StateError('Artists CSV path is not configured.');
      }
      return artistPosterPathForLineup(csv);
    }
    final url = workspace.bandListUrl.trim();
    if (url.isEmpty) {
      throw StateError('Artists file is not configured.');
    }
    final lineupPath = await dropboxApi.resolveApiPath(url);
    return artistPosterPathForLineup(lineupPath);
  }
}
