import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:promoter_admin/src/services/bandcamp_lookup.dart';
import 'package:promoter_admin/src/services/discover_timing.dart';
import 'package:promoter_admin/src/services/theaudiodb.dart';
import 'package:promoter_admin/src/services/location_parse.dart';
import 'package:promoter_admin/src/services/ma_fetch_log.dart';
import 'package:promoter_admin/src/services/ma_web_html_fetch.dart';
import 'package:promoter_admin/src/services/platform_http.dart';
import 'package:promoter_admin/src/services/windows_system_http.dart';

/// Default number of Discover lookups in flight.
///
/// Metal Archives page loads use 2 on Mac and 1 on iOS/Windows. MusicBrainz
/// and Bandcamp each keep their own pace via [RequestPacer]. The three
/// searches start together; one service's wait does not hold the others.
/// After the chooser opens, each row waits for a logo and looks up album art
/// only when that logo is missing.
const int kDiscoverLookupConcurrency = 3;

/// Band discovery from Metal Archives, Bandcamp, and MusicBrainz.
class BandDiscoverService {
  /// Shared Apple URLSession client for MA HTML only (approved UA).
  http.Client? _htmlClient;

  static final _maBandUrl = RegExp(
    r'https?://(?:www\.)?metal-archives\.com/bands/[^/]+/(\d+)',
    caseSensitive: false,
  );
  static final _maAnyBand = RegExp(
    r'https?://(?:www\.)?metal-archives\.com/bands/',
    caseSensitive: false,
  );
  static final _mbArtistUrl = RegExp(
    r'https?://(?:www\.)?musicbrainz\.org/artist/'
    r'([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})',
    caseSensitive: false,
  );

  /// MusicBrainz allows an average of one request per second from an IP.
  /// Crossing that, or a busy server, rejects the call with HTTP 503 until
  /// the average falls. 3 seconds leaves room for a retry after a 503.
  static const kMusicBrainzMinGap = Duration(milliseconds: 3000);

  /// Bandcamp publishes no per-IP quota. This gap only spaces Bandcamp
  /// calls (search, artist page, music page) so they do not burst.
  static const kBandcampMinGap = Duration(milliseconds: 750);

  final _mbPacer = RequestPacer(kMusicBrainzMinGap);
  final _bcPacer = RequestPacer(kBandcampMinGap);

  /// Bumped when a new Discover starts so an older MusicBrainz retry is not sent.
  int _mbEpoch = 0;

  /// This search no longer needs MusicBrainz, or the chooser was closed.
  bool _mbCancel = false;

  void Function()? _cancelPreview;

  void _stopPriorMusicBrainz() {
    _mbEpoch++;
    final cancel = _cancelPreview;
    _cancelPreview = null;
    cancel?.call();
    // cancel() marks the previous search finished. The new search starts clean.
    _mbCancel = false;
  }

  /// Shared WebView fetches must stay one at a time (a second iOS load
  /// cancels the first). Mac HTTP can do two before Metal Archives 429s.
  late final AsyncSlots _maFetchSlots = AsyncSlots(
    MaWebHtmlFetch.isSupported ? 1 : 2,
  );

  DiscoverTiming? _timing;

  void _time(String message, {Duration? took}) =>
      _timing?.event(message, took: took);

  Future<DiscoverResult> discover({
    String metalArchivesUrl = '',
    String musicBrainzUrl = '',
    String bandcampUrl = '',
    String bandName = '',
  }) async {
    _stopPriorMusicBrainz();
    final timing = DiscoverTiming();
    _timing = timing;
    timing.event(
      'start name="${bandName.trim()}" '
      'platform=${Platform.operatingSystem} '
      'ma="${metalArchivesUrl.trim()}" bc="${bandcampUrl.trim()}" '
      'mb="${musicBrainzUrl.trim()}"',
    );
    try {
      final result = await _discoverOnce(
        metalArchivesUrl: metalArchivesUrl,
        musicBrainzUrl: musicBrainzUrl,
        bandcampUrl: bandcampUrl,
        bandName: bandName,
      );
      // Picture lookups keep logging after the chooser opens. They end the
      // session when the last one finishes or the dialog is dismissed.
      if (!result.coverPreviewRunning) _endTiming(timing);
      return result;
    } catch (e) {
      _endTiming(timing);
      rethrow;
    }
  }

  void _endTiming(DiscoverTiming timing) {
    timing.event('session end');
    if (identical(DiscoverTiming.active, timing)) DiscoverTiming.active = null;
    if (identical(_timing, timing)) _timing = null;
  }

  Future<DiscoverResult> _discoverOnce({
    String metalArchivesUrl = '',
    String musicBrainzUrl = '',
    String bandcampUrl = '',
    String bandName = '',
  }) async {
    final warnings = <String>[];
    final data = <String, String>{};
    final sources = <String>[];

    var maUrl = metalArchivesUrl.trim();
    var mbUrl = musicBrainzUrl.trim();
    var bcUrl = bandcampUrl.trim();
    final inputName = bandName.trim();

    if (maUrl.isNotEmpty && _mbArtistUrl.hasMatch(maUrl) && mbUrl.isEmpty) {
      mbUrl = maUrl;
      maUrl = '';
    }
    if (canonicalBandcampArtistUrl(maUrl) != null) {
      bcUrl = maUrl;
      maUrl = '';
    }
    if (canonicalBandcampArtistUrl(mbUrl) != null) {
      bcUrl = mbUrl;
      mbUrl = '';
    }

    // Name-only: one clear band fills in. Several exact names open the chooser.
    if (maUrl.isEmpty && mbUrl.isEmpty && bcUrl.isEmpty) {
      if (inputName.isEmpty) {
        return DiscoverResult.fail(
          'Enter a Metal Archives URL, Bandcamp URL, MusicBrainz URL, or band name.',
          warnings,
        );
      }
      return _discoverByExactName(inputName);
    }

    if (maUrl.isNotEmpty && !_maAnyBand.hasMatch(maUrl)) {
      return DiscoverResult.fail(
        'Metal Archives URL must be a band page on metal-archives.com.',
        warnings,
      );
    }

    if (maUrl.isNotEmpty) {
      try {
        final ma = await _fromMetalArchives(maUrl, inputName);
        data.addAll({
          for (final e in ma.data.entries)
            if (e.value.trim().isNotEmpty) e.key: e.value,
        });
        warnings.addAll(ma.warnings);
        sources.add('metal_archives');
      } catch (e) {
        warnings.add(e.toString());
      }
    }

    // Bandcamp fills gaps after Metal Archives. A pasted Bandcamp URL is not
    // used as a silent follow-up when the user only gave another site's URL.
    if (bcUrl.isNotEmpty) {
      try {
        final bc = await _fromBandcamp(
          bcUrl,
          inputName.isNotEmpty ? inputName : (data['bandName'] ?? ''),
        );
        if (data.isEmpty) {
          data.addAll({
            for (final e in bc.data.entries)
              if (e.value.trim().isNotEmpty) e.key: e.value,
          });
        } else {
          _mergeMissing(data, bc.data);
        }
        warnings.addAll(bc.warnings);
        sources.add('bandcamp');
      } catch (e) {
        warnings.add(e.toString());
      }
    }

    // MusicBrainz only when the user pasted an MB URL (never as silent fill-in
    // after Metal Archives already resolved the band).
    if (mbUrl.isNotEmpty) {
      try {
        final mb = await _fromMusicBrainzUrl(
          mbUrl,
          fallbackName: inputName.isNotEmpty
              ? inputName
              : (data['bandName'] ?? ''),
        );
        _mergeMissing(data, mb.data);
        warnings.addAll(mb.warnings);
        sources.add('musicbrainz');
      } catch (e) {
        warnings.add(e.toString());
      }
    }

    if ((data['bandName'] ?? '').isEmpty && inputName.isNotEmpty) {
      data['bandName'] = inputName;
    }

    return _finalizeDiscover(data, warnings, sources);
  }

  Future<DiscoverResult> _discoverByExactName(String name) async {
    final warnings = <String>[];

    // Different hosts: start all three searches now. Each service waits on
    // its own limiter, so a MusicBrainz gap does not hold Bandcamp or
    // Metal Archives.
    _time('name search "$name" — Metal Archives, Bandcamp, and MusicBrainz');
    final maStarted = DateTime.now();
    final bcStarted = DateTime.now();
    final mbStarted = DateTime.now();
    final maFuture = () async {
      try {
        final hits = await _searchMetalArchivesExact(name);
        _time(
          'Metal Archives search hits=${hits.length}',
          took: DateTime.now().difference(maStarted),
        );
        return hits;
      } catch (e) {
        _time(
          'Metal Archives search failed ($e)',
          took: DateTime.now().difference(maStarted),
        );
        rethrow;
      }
    }();
    final bcFuture = () async {
      try {
        final hits = await _searchBandcampExact(name);
        _time(
          'Bandcamp search hits=${hits.length}',
          took: DateTime.now().difference(bcStarted),
        );
        return hits;
      } catch (e) {
        _time(
          'Bandcamp search failed ($e)',
          took: DateTime.now().difference(bcStarted),
        );
        rethrow;
      }
    }();
    final epoch = _mbEpoch;
    bool stop() => epoch != _mbEpoch || _mbCancel;
    final mbFuture = () async {
      try {
        final artists = await _searchMusicBrainzExactArtists(
          name,
          abandon: stop,
        );
        _time(
          'MusicBrainz search artists=${artists.length}',
          took: DateTime.now().difference(mbStarted),
        );
        return artists;
      } catch (e) {
        _time(
          'MusicBrainz search failed ($e)',
          took: DateTime.now().difference(mbStarted),
        );
        rethrow;
      }
    }();

    List<MaBandSearchHit> maHits = const [];
    Object? maSearchError;
    try {
      maHits = await maFuture;
    } catch (e) {
      maSearchError = e;
    }

    List<BandcampSearchHit> bcHits = const [];
    Object? bcSearchError;
    try {
      bcHits = await bcFuture;
    } catch (e) {
      bcSearchError = e;
    }

    if (maSearchError != null) {
      warnings.add('Metal Archives search failed ($maSearchError).');
    }
    if (bcSearchError != null) {
      warnings.add('Bandcamp search failed ($bcSearchError).');
    }

    // Metal Archives or Bandcamp already has rows. Open on those and let
    // MusicBrainz catch up. One clear band fills now and does not keep polling.
    if (maHits.isNotEmpty || bcHits.isNotEmpty) {
      final early = await _nameChoices(
        maHits: maHits,
        bcHits: bcHits,
        mbArtists: const [],
        warnings: warnings,
      );
      if (early.length >= 2) {
        return _chooserWhileMusicBrainzLoads(
          choices: early,
          warnings: warnings,
          musicBrainz: mbFuture,
          epoch: epoch,
        );
      }
      if (early.length == 1) {
        _mbCancel = true;
        unawaited(mbFuture.then((_) {}, onError: (_) {}));
        return _discoverFromChoice(early.single, name, warnings);
      }
    }

    List<Map<String, dynamic>> mbArtists = const [];
    Object? mbSearchError;
    try {
      mbArtists = await mbFuture;
    } catch (e) {
      if (stop()) {
        return DiscoverResult.fail(
          'Discover was replaced by a newer search.',
          warnings,
        );
      }
      mbSearchError = e;
    }
    if (mbSearchError != null) {
      warnings.add('MusicBrainz search failed ($mbSearchError).');
    }

    if (maHits.isEmpty && bcHits.isEmpty && mbArtists.isEmpty) {
      if (maSearchError != null ||
          bcSearchError != null ||
          mbSearchError != null) {
        return DiscoverResult.fail(
          'No exact match, and a lookup failed. '
          '${warnings.join(' ')} Paste a band URL, or try again.',
          warnings,
        );
      }
      return DiscoverResult.fail(
        '"$name" does not appear to exist on Metal Archives, Bandcamp, or '
        'MusicBrainz (tight name match: case and accents like ü/u may differ). '
        'Check the spelling, or paste a page URL.',
        warnings,
      );
    }

    // One site, one band: fill from that site. Metal Archives wins when it
    // is the only hit. Bandcamp is next. MusicBrainz is last.
    if (maHits.length == 1 && bcHits.isEmpty && mbArtists.isEmpty) {
      return _discoverFromMetalArchivesHit(maHits.first, name, warnings);
    }
    if (maHits.isEmpty && bcHits.length == 1 && mbArtists.isEmpty) {
      return _discoverFromBandcamp(
        bcHits.first.url,
        name,
        warnings,
        genre: bcHits.first.genre,
      );
    }
    if (maHits.isEmpty && bcHits.isEmpty && mbArtists.length == 1) {
      return _discoverFromMusicBrainzArtist(mbArtists.first, name, warnings);
    }

    // One Metal Archives band and one MusicBrainz artist, with no Bandcamp
    // row. If MusicBrainz points at that page, keep the Metal Archives fill.
    if (maHits.length == 1 && mbArtists.length == 1 && bcHits.isEmpty) {
      final sameBand = await _musicBrainzLinksToMetalArchives(
        mbArtists.first,
        maHits.first.url,
      );
      if (sameBand) {
        return _discoverFromMetalArchivesHit(maHits.first, name, warnings);
      }
    }

    final choices = await _nameChoices(
      maHits: maHits,
      bcHits: bcHits,
      mbArtists: mbArtists,
      warnings: warnings,
    );
    if (choices.length == 1) {
      return _discoverFromChoice(choices.first, name, warnings);
    }
    if (choices.isEmpty) {
      return DiscoverResult.fail(
        '"$name" does not appear to exist on Metal Archives, Bandcamp, or '
        'MusicBrainz (tight name match: case and accents like ü/u may differ). '
        'Check the spelling, or paste a page URL.',
        warnings,
      );
    }
    final pendingChoices = [
      for (final choice in choices)
        if (choice.logoUrl.trim().isEmpty &&
            musicBrainzArtistId(choice.musicBrainzUrl) != null)
          choice.copyWith(artworkPending: true)
        else
          choice,
    ];
    final previewChoices = [
      for (final choice in pendingChoices)
        if (choice.artworkPending) choice,
    ];
    if (previewChoices.isEmpty) {
      return DiscoverResult.choose(pendingChoices, warnings);
    }
    final preview = _startMusicBrainzCoverPreview(previewChoices);
    _cancelPreview = preview.cancel;
    return DiscoverResult.choose(
      pendingChoices,
      warnings,
      coverUpdates: preview.updates,
      cancelCoverPreview: preview.cancel,
      coverPreviewRunning: true,
    );
  }

  Future<List<BandDiscoverChoice>> _nameChoices({
    required List<MaBandSearchHit> maHits,
    required List<BandcampSearchHit> bcHits,
    required List<Map<String, dynamic>> mbArtists,
    required List<String> warnings,
  }) async {
    _time(
      'loading choices: Metal Archives pages=${maHits.length} '
      'Bandcamp rows=${bcHits.length} '
      'MusicBrainz rows=${mbArtists.length}',
    );
    final maConcurrency = MaWebHtmlFetch.isSupported ? 1 : 2;
    final maChoices = await mapWithConcurrency(
      maHits,
      (hit) => _choiceFromMetalArchivesHit(hit, warnings),
      concurrency: maConcurrency,
    );
    return combineBandDiscoverChoices(
      metalArchives: maChoices,
      bandcamp: [
        for (final hit in bcHits) bandDiscoverChoiceFromBandcamp(hit),
      ],
      musicBrainz: [
        for (final artist in mbArtists)
          bandDiscoverChoiceFromMusicBrainz(artist),
      ],
    );
  }

  /// Chooser is already showing Metal Archives and Bandcamp. MusicBrainz
  /// arrives later. A Bandcamp row that matches one of those artists then
  /// tries the TheAudioDB logo and keeps its Bandcamp picture if that misses.
  DiscoverResult _chooserWhileMusicBrainzLoads({
    required List<BandDiscoverChoice> choices,
    required List<String> warnings,
    required Future<List<Map<String, dynamic>>> musicBrainz,
    required int epoch,
  }) {
    final pendingChoices = [
      for (final choice in choices)
        if (choice.logoUrl.trim().isEmpty)
          choice.copyWith(artworkPending: true)
        else
          choice,
    ];
    final choiceController = StreamController<BandDiscoverChoice>();
    final warningController = StreamController<String>();
    var cancelled = false;

    void cancel() {
      cancelled = true;
      _mbCancel = true;
      if (!choiceController.isClosed) choiceController.close();
      if (!warningController.isClosed) warningController.close();
    }

    bool stop() => cancelled || epoch != _mbEpoch;
    _cancelPreview = cancel;

    unawaited(() async {
      final timing = _timing;
      try {
        List<Map<String, dynamic>> artists;
        try {
          artists = await musicBrainz;
        } catch (e) {
          if (stop()) return;
          if (!warningController.isClosed) {
            warningController.add('MusicBrainz search failed ($e).');
          }
          return;
        }
        if (stop()) return;
        var shown = [...pendingChoices];
        for (final artist in artists) {
          if (stop()) return;
          final incoming = bandDiscoverChoiceFromMusicBrainz(
            artist,
          ).copyWith(artworkPending: true);
          final next = applyDiscoverCoverUpdate(shown, incoming);
          if (identical(next, shown)) continue;
          final changed = _changedDiscoverChoice(shown, next);
          shown = next;
          if (changed == null || choiceController.isClosed) continue;
          final pictured = changed.logoUrl.trim().isEmpty &&
                  !changed.artworkPending
              ? changed.copyWith(artworkPending: true)
              : changed;
          shown = applyDiscoverCoverUpdate(shown, pictured);
          choiceController.add(pictured);
        }
        if (stop()) return;
        shown = [
          for (final choice in shown)
            if (choice.logoUrl.trim().isEmpty &&
                musicBrainzArtistId(choice.musicBrainzUrl) == null &&
                choice.artworkPending)
              choice.copyWith(artworkPending: false)
            else
              choice,
        ];
        for (final choice in shown) {
          if (choice.logoUrl.trim().isEmpty &&
              musicBrainzArtistId(choice.musicBrainzUrl) == null &&
              !choice.artworkPending) {
            if (choiceController.isClosed) return;
            choiceController.add(choice);
          }
        }
        if (stop()) return;
        for (var i = 0; i < shown.length; i++) {
          final choice = shown[i];
          if (stop()) return;
          if (choice.source != 'bandcamp') continue;
          final mbid = musicBrainzArtistId(choice.musicBrainzUrl);
          if (mbid == null) continue;
          final logo = preferredBandcampLogo(
            await TheAudioDb.logoUrl(mbid),
            choice.logoUrl,
          );
          if (stop()) return;
          if (logo.isEmpty || logo == choice.logoUrl.trim()) continue;
          final pictured = choice.copyWith(
            logoUrl: _absoluteDiscoverUrl(logo),
            artworkPending: false,
          );
          shown = [
            for (var j = 0; j < shown.length; j++)
              if (j == i) pictured else shown[j],
          ];
          if (choiceController.isClosed) return;
          choiceController.add(pictured);
        }
        if (stop()) return;
        final pendingArt = [
          for (final choice in shown)
            if (choice.logoUrl.trim().isEmpty &&
                musicBrainzArtistId(choice.musicBrainzUrl) != null)
              choice.copyWith(artworkPending: true),
        ];
        await _previewMusicBrainzCovers(
          pendingArt,
          emit: (choice) {
            if (!choiceController.isClosed) choiceController.add(choice);
          },
          isCancelled: stop,
        );
      } finally {
        if (!choiceController.isClosed) choiceController.close();
        if (!warningController.isClosed) warningController.close();
        if (timing != null && epoch == _mbEpoch) _endTiming(timing);
      }
    }());

    final maShown = choices
        .where((choice) => choice.source == 'metal_archives')
        .length;
    final mbShown = choices
        .where((choice) => choice.source == 'musicbrainz')
        .length;
    final bcShown = choices
        .where((choice) => choice.source == 'bandcamp')
        .length;
    _time(
      'chooser ready: Metal Archives=$maShown '
      'Bandcamp=$bcShown MusicBrainz=$mbShown',
    );
    return DiscoverResult.choose(
      pendingChoices,
      warnings,
      coverUpdates: choiceController.stream,
      warningUpdates: warningController.stream,
      cancelCoverPreview: cancel,
      coverPreviewRunning: true,
    );
  }

  /// Logo first, then an album cover, for each row that has no picture yet.
  ///
  /// MusicBrainz is not browsed until TheAudioDB has missed. Callers cancel
  /// this when the dialog closes so the next Discover is not stuck behind a
  /// queued MusicBrainz call.
  ({Stream<BandDiscoverChoice> updates, void Function() cancel})
  _startMusicBrainzCoverPreview(List<BandDiscoverChoice> choices) {
    final timing = _timing;
    final queued = <BandDiscoverChoice>[];
    var cancelled = false;
    late final StreamController<BandDiscoverChoice> controller;

    void emit(BandDiscoverChoice choice) {
      if (cancelled || controller.isClosed) return;
      if (!controller.hasListener) {
        queued.add(choice);
        return;
      }
      controller.add(choice);
    }

    controller = StreamController<BandDiscoverChoice>(
      onListen: () {
        for (final choice in queued) {
          if (!controller.isClosed) controller.add(choice);
        }
        queued.clear();
      },
    );

    void cancel() {
      cancelled = true;
      queued.clear();
      if (!controller.isClosed) controller.close();
    }

    unawaited(() async {
      try {
        await _previewMusicBrainzCovers(
          choices,
          emit: emit,
          isCancelled: () => cancelled,
        );
      } finally {
        if (!controller.isClosed) controller.close();
        if (timing != null) _endTiming(timing);
      }
    }());

    return (updates: controller.stream, cancel: cancel);
  }

  Future<void> _previewMusicBrainzCovers(
    List<BandDiscoverChoice> choices, {
    required void Function(BandDiscoverChoice choice) emit,
    required bool Function() isCancelled,
  }) async {
    final pending = <({BandDiscoverChoice choice, Future<String> logo})>[];
    for (final choice in choices) {
      if (isCancelled()) return;
      final mbid = musicBrainzArtistId(choice.musicBrainzUrl);
      if (mbid == null || choice.logoUrl.trim().isNotEmpty) continue;
      // TheAudioDB has its own pace, so every row starts now. MusicBrainz
      // browses wait until that row's logo has missed, and they stay one
      // at a time.
      pending.add((choice: choice, logo: TheAudioDb.logoUrl(mbid)));
    }
    final misses = <BandDiscoverChoice>[];
    for (var i = 0; i < pending.length; i++) {
      final item = pending[i];
      if (isCancelled()) {
        for (final rest in pending.skip(i)) {
          unawaited(rest.logo);
        }
        return;
      }
      final started = DateTime.now();
      final logoUrl = await item.logo;
      if (isCancelled()) {
        for (final rest in pending.skip(i + 1)) {
          unawaited(rest.logo);
        }
        return;
      }
      if (logoUrl.isNotEmpty) {
        _time(
          'TheAudioDB logo "${item.choice.name}" found',
          took: DateTime.now().difference(started),
        );
        emit(item.choice.copyWith(logoUrl: logoUrl, artworkPending: false));
        continue;
      }
      _time('TheAudioDB logo "${item.choice.name}" none');
      misses.add(item.choice);
    }
    for (final choice in misses) {
      if (isCancelled()) return;
      final mbid = musicBrainzArtistId(choice.musicBrainzUrl);
      if (mbid == null) {
        emit(choice.copyWith(artworkPending: false));
        continue;
      }
      final releaseGroupIds = await _browsePreviewReleaseGroups(
        choice.name,
        mbid,
        isCancelled,
      );
      if (isCancelled()) return;
      await _emitPreviewCover(
        choice,
        releaseGroupIds: releaseGroupIds,
        emit: emit,
        isCancelled: isCancelled,
      );
    }
  }

  /// Album browse first. A second browse runs only when that list is empty,
  /// for an EP or single. A 503 is tried once more after Retry-After.
  Future<List<String>> _browsePreviewReleaseGroups(
    String name,
    String mbid,
    bool Function() isCancelled,
  ) async {
    final started = DateTime.now();
    Map<String, dynamic> browse;
    try {
      browse = await _mbGet(
        musicBrainzAlbumBrowsePath(mbid),
        maxAttempts: 2,
        abandon: isCancelled,
      );
    } catch (e) {
      if (isCancelled()) return const [];
      _time(
        'MusicBrainz album browse "$name" skipped ($e)',
        took: DateTime.now().difference(started),
      );
      return const [];
    }
    final albums = previewReleaseGroupIds(browse);
    _time(
      'MusicBrainz album browse "$name" '
      '${albums.isEmpty ? "none" : albums.join(",")}',
      took: DateTime.now().difference(started),
    );
    if (albums.isNotEmpty || isCancelled()) return albums;

    final fallbackStarted = DateTime.now();
    try {
      final other = await _mbGet(
        musicBrainzOtherReleaseBrowsePath(mbid),
        maxAttempts: 2,
        abandon: isCancelled,
      );
      final ids = previewReleaseGroupIds(other);
      _time(
        'MusicBrainz release browse "$name" '
        '${ids.isEmpty ? "none" : ids.join(",")}',
        took: DateTime.now().difference(fallbackStarted),
      );
      return ids;
    } catch (e) {
      if (isCancelled()) return const [];
      _time(
        'MusicBrainz release browse "$name" skipped ($e)',
        took: DateTime.now().difference(fallbackStarted),
      );
      return const [];
    }
  }

  Future<void> _emitPreviewCover(
    BandDiscoverChoice choice, {
    required List<String> releaseGroupIds,
    required void Function(BandDiscoverChoice choice) emit,
    required bool Function() isCancelled,
  }) async {
    final started = DateTime.now();
    for (final releaseGroupId in releaseGroupIds) {
      if (isCancelled()) return;
      try {
        final payload = await _fetchCoverArtDocument(releaseGroupId);
        if (isCancelled()) return;
        final coverUrl = payload == null
            ? ''
            : coverArtFrontUrl(payload, preview: true);
        if (coverUrl.isEmpty) {
          _time('MusicBrainz cover "${choice.name}" miss $releaseGroupId');
          continue;
        }
        _time(
          'MusicBrainz cover "${choice.name}" found',
          took: DateTime.now().difference(started),
        );
        emit(choice.copyWith(logoUrl: coverUrl, artworkPending: false));
        return;
      } catch (e) {
        if (isCancelled()) return;
        _time('MusicBrainz cover "${choice.name}" miss $releaseGroupId ($e)');
      }
    }
    if (releaseGroupIds.isEmpty) {
      _time('cover art skipped, no release');
    }
    _time(
      'MusicBrainz cover "${choice.name}" none',
      took: DateTime.now().difference(started),
    );
    emit(choice.copyWith(artworkPending: false));
  }

  Future<DiscoverResult> _discoverFromChoice(
    BandDiscoverChoice choice,
    String name,
    List<String> warnings,
  ) {
    if (choice.source == 'bandcamp' && choice.bandcampUrl.trim().isNotEmpty) {
      return _discoverFromBandcamp(
        choice.bandcampUrl,
        name,
        warnings,
        genre: choice.genre,
        musicBrainzUrl: choice.musicBrainzUrl,
      );
    }
    if (choice.metalArchivesUrl.trim().isNotEmpty &&
        choice.source != 'musicbrainz') {
      return _discoverFromMetalArchivesHit(
        MaBandSearchHit(name: choice.name, url: choice.metalArchivesUrl),
        name,
        warnings,
      );
    }
    final mbid = musicBrainzArtistId(choice.musicBrainzUrl);
    if (mbid == null) {
      return Future.value(
        DiscoverResult.fail(
          'Could not load the selected band. Paste a page URL and try again.',
          warnings,
        ),
      );
    }
    return _discoverFromMusicBrainzArtist(
      {'id': mbid, 'name': choice.name},
      name,
      warnings,
    );
  }

  Future<DiscoverResult> _discoverFromMetalArchivesHit(
    MaBandSearchHit hit,
    String name,
    List<String> warnings,
  ) async {
    try {
      final ma = await _fromMetalArchives(hit.url, name);
      final data = <String, String>{
        for (final e in ma.data.entries)
          if (e.value.trim().isNotEmpty) e.key: e.value,
      };
      warnings.addAll(ma.warnings);
      return _finalizeDiscover(data, warnings, const ['metal_archives']);
    } catch (e) {
      return DiscoverResult.fail(
        'Found "$name" on Metal Archives but could not load the page ($e).',
        warnings,
      );
    }
  }

  Future<DiscoverResult> _discoverFromMusicBrainzArtist(
    Map<String, dynamic> artist,
    String name,
    List<String> warnings,
  ) async {
    final mbid = (artist['id'] ?? '').toString().trim();
    if (mbid.isEmpty) {
      return DiscoverResult.fail(
        'MusicBrainz search returned no artist ID.',
        warnings,
      );
    }
    try {
      final detail = await _fromMusicBrainzArtist(mbid, name);
      final data = <String, String>{
        for (final e in detail.data.entries)
          if (e.value.trim().isNotEmpty) e.key: e.value,
      };
      warnings.addAll(detail.warnings);
      return _finalizeDiscover(data, warnings, const ['musicbrainz']);
    } catch (e) {
      return DiscoverResult.fail(
        'Found "$name" on MusicBrainz but could not load the artist ($e).',
        warnings,
      );
    }
  }

  Future<DiscoverResult> _discoverFromBandcamp(
    String url,
    String name,
    List<String> warnings, {
    String genre = '',
    String musicBrainzUrl = '',
  }) async {
    // One exact Bandcamp band. Ask TheAudioDB while the page loads. A
    // MusicBrainz id already on the row is more precise than the name.
    final mbid = musicBrainzArtistId(musicBrainzUrl);
    final byId = mbid == null ? null : TheAudioDb.logoUrl(mbid);
    final byName = mbid == null ? TheAudioDb.searchArtist(name) : null;
    try {
      final bc = await _fromBandcamp(url, name, fallbackGenre: genre);
      final data = <String, String>{
        for (final e in bc.data.entries)
          if (e.value.trim().isNotEmpty) e.key: e.value,
      };
      warnings.addAll(bc.warnings);
      final bandName = (data['bandName'] ?? name).trim();
      var logo = byId == null ? '' : await byId;
      if (logo.isEmpty) {
        final hit = byName != null
            ? await byName
            : await TheAudioDb.searchArtist(bandName);
        logo = bandcampLogoFromAudioDbSearch(
          bandName: bandName,
          returnedName: hit?.name ?? '',
          logoUrl: hit?.logoUrl ?? '',
        );
      }
      final image = preferredBandcampLogo(logo, data['imageUrl'] ?? '');
      if (image.isNotEmpty) data['imageUrl'] = _stripScheme(image);
      if (logo.isNotEmpty) {
        _time('Bandcamp logo from TheAudioDB "$bandName"');
      }
      return _finalizeDiscover(data, warnings, const ['bandcamp']);
    } catch (e) {
      return DiscoverResult.fail(
        'Found "$name" on Bandcamp but could not load the page ($e).',
        warnings,
      );
    }
  }

  Future<BandDiscoverChoice> _choiceFromMetalArchivesHit(
    MaBandSearchHit hit,
    List<String> warnings,
  ) async {
    var page = <String, String>{};
    final started = DateTime.now();
    try {
      page = _parseMaBandPage(await _fetchHtml(hit.url), hit.url);
      _time(
        'Metal Archives page ${hit.name}',
        took: DateTime.now().difference(started),
      );
    } catch (e) {
      warnings.add(
        'Could not load the Metal Archives page for ${hit.name} ($e).',
      );
    }
    return bandDiscoverChoiceFromMetalArchives(hit: hit, page: page);
  }

  /// True when this MusicBrainz artist page links to [metalArchivesUrl].
  /// A failed lookup returns false so the chooser stays on screen.
  Future<bool> _musicBrainzLinksToMetalArchives(
    Map<String, dynamic> artist,
    String metalArchivesUrl,
  ) async {
    final maId = metalArchivesBandId(metalArchivesUrl);
    final mbid = (artist['id'] ?? '').toString().trim();
    if (maId == null || mbid.isEmpty) return false;
    try {
      final detail = await _mbGet('/artist/$mbid?inc=url-rels&fmt=json');
      final linked = _urlContaining(detail, 'metal-archives.com');
      return metalArchivesBandId(linked) == maId;
    } catch (_) {
      return false;
    }
  }

  DiscoverResult _finalizeDiscover(
    Map<String, String> data,
    List<String> warnings,
    List<String> sources,
  ) {
    final name = discoverBandNameCase(data['bandName'] ?? '');
    if (name.isNotEmpty) data['bandName'] = name;
    final latestAlbum = (data['latestAlbum'] ?? '').trim();
    if (name.isNotEmpty) {
      if ((data['wikipedia'] ?? '').isEmpty) {
        data['wikipedia'] = _wikipediaSearch(name);
      }
      data['youtube'] = _youtubeSearch(name, latestAlbum);
    }

    if (name.isEmpty) {
      return DiscoverResult.fail(
        'No band data found. Provide a Metal Archives URL, Bandcamp URL, MusicBrainz URL, or band name.',
        warnings,
      );
    }

    data.remove('noteworthy');
    if ((data['genre'] ?? '').isNotEmpty) {
      data['genre'] = data['genre']!.replaceAll(RegExp(r',\s*'), '/');
    }

    return DiscoverResult.ok(
      data: data,
      warnings: warnings,
      source: _formatDiscoverSource(sources),
    );
  }

  String _formatDiscoverSource(List<String> sources) {
    if (sources.isEmpty) return 'unknown';
    return sources
        .map(
          (s) => switch (s) {
            'metal_archives' => 'Metal Archives',
            'bandcamp' => 'Bandcamp',
            'musicbrainz' => 'MusicBrainz',
            _ => s,
          },
        )
        .join(' + ');
  }

  void _mergeMissing(Map<String, String> target, Map<String, String> incoming) {
    for (final e in incoming.entries) {
      if (e.value.trim().isNotEmpty && (target[e.key] ?? '').isEmpty) {
        target[e.key] = e.value;
      }
    }
  }

  // --- Metal Archives -------------------------------------------------------

  Future<({Map<String, String> data, List<String> warnings})>
  _fromMetalArchives(String url, String fallbackName) async {
    final warnings = <String>[];
    final match = _maBandUrl.firstMatch(url);
    if (match == null) {
      throw StateError(
        'Metal Archives URL must be a band page '
        '(e.g. https://www.metal-archives.com/bands/Vreid/27072)',
      );
    }
    final bandId = match.group(1)!;
    var bandUrl = url.trim();
    if (!bandUrl.toLowerCase().startsWith('http')) {
      bandUrl = 'https://www.metal-archives.com/bands/_/$bandId';
    }

    final data = <String, String>{
      'bandName': '',
      'metalArchives': bandUrl,
      'latestAlbum': '',
      'officalSite': '',
      'imageUrl': '',
      'youtube': '',
      'wikipedia': '',
      'country': '',
      'genre': '',
    };

    // Page, discography, and links are independent. The MA slot cap keeps
    // WebView fetches serial and Mac HTTP at two.
    final bandHtmlFuture = _fetchHtml(bandUrl);
    final discoFuture = _fetchHtml(
      'https://www.metal-archives.com/band/discography/id/$bandId/tab/main',
    );
    final linksFuture = _fetchHtml(
      'https://www.metal-archives.com/link/ajax-list/type/band/id/$bandId',
    );

    late final String bandHtml;
    try {
      bandHtml = await bandHtmlFuture;
    } catch (e) {
      await _ignoreMaFetch(discoFuture);
      await _ignoreMaFetch(linksFuture);
      rethrow;
    }
    final page = _parseMaBandPage(bandHtml, bandUrl);
    data.addAll({
      for (final e in page.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value,
    });

    if ((data['bandName'] ?? '').isEmpty && fallbackName.trim().isNotEmpty) {
      data['bandName'] = fallbackName.trim();
      warnings.add('Band name taken from form input (not found on MA page).');
    } else if ((data['bandName'] ?? '').isEmpty) {
      warnings.add('Could not determine band name from Metal Archives.');
    }

    try {
      final latest = _parseLatestFullLength(await discoFuture);
      if (latest.isNotEmpty) {
        data['latestAlbum'] = latest;
      } else {
        warnings.add('No full-length releases found in discography.');
      }
    } catch (e) {
      warnings.add('Discography fetch failed: $e');
    }

    try {
      final official = _parseFirstOfficialLink(await linksFuture);
      if (official.isNotEmpty) {
        data['officalSite'] = _stripScheme(official);
      } else {
        warnings.add('No official links found on Metal Archives.');
      }
    } catch (e) {
      warnings.add('Official links fetch failed: $e');
    }

    if ((data['imageUrl'] ?? '').isNotEmpty) {
      data['imageUrl'] = _stripScheme(
        data['imageUrl']!.replaceFirst(RegExp(r'\?\d+$'), ''),
      );
    }

    return (data: data, warnings: warnings);
  }

  /// Exposed for unit tests (WebView2 escape / name parsing).
  @visibleForTesting
  Map<String, String> debugParseMaBandPage(String html, String bandUrl) =>
      _parseMaBandPage(html, bandUrl);

  Map<String, String> _parseMaBandPage(String html, String bandUrl) {
    // Prefer the clean JS string when present.
    var bandName = '';
    final script = RegExp(r'var bandName\s*=\s*"([^"]+)"').firstMatch(html);
    if (script != null) {
      bandName = _decodeHtml(script.group(1)!).trim();
    }
    if (bandName.isEmpty) {
      // Capture the whole <h1 class="band_name">…</h1> block, then strip tags.
      final block = RegExp(
        r'class="band_name"[^>]*>([\s\S]*?)</h1>',
        caseSensitive: false,
      ).firstMatch(html);
      if (block != null) {
        bandName = _decodeHtml(
          block.group(1)!.replaceAll(RegExp(r'<[^>]+>'), '').trim(),
        );
      }
    }
    if (bandName.isEmpty) {
      final h1 = RegExp(
        r'class="band_name"[^>]*>\s*(?:<a[^>]*>)?([^<]+)',
        caseSensitive: false,
      ).firstMatch(html);
      if (h1 != null) {
        bandName = _decodeHtml(h1.group(1)!.trim());
      }
    }
    // Never keep raw HTML fragments in the name field.
    bandName = bandName.replaceAll(RegExp(r'<[^>]+>'), '').trim();

    String dd(String label) {
      final re = RegExp(
        r'<dt[^>]*>\s*' +
            RegExp.escape(label) +
            r'[^<]*</dt>\s*<dd[^>]*>([\s\S]*?)</dd>',
        caseSensitive: false,
      );
      final m = re.firstMatch(html);
      if (m == null) return '';
      return _decodeHtml(
        m
            .group(1)!
            .replaceAll(RegExp(r'<[^>]+>'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim(),
      );
    }

    var imageUrl = '';
    final logo = RegExp(
      r'id="logo"[^>]*href="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(html);
    if (logo != null) {
      imageUrl = logo.group(1)!.split('?').first;
    } else {
      final img = RegExp(
        r'id="logo"[\s\S]{0,400}?src="([^"]+)"',
        caseSensitive: false,
      ).firstMatch(html);
      if (img != null) imageUrl = img.group(1)!.split('?').first;
    }

    final country = dd('Country of origin');
    final location = parseMaLocation(dd('Location'), country: country);
    return {
      'bandName': bandName,
      'country': country,
      'genre': dd('Genre'),
      'imageUrl': imageUrl,
      'metalArchives': bandUrl.trim(),
      if (location.city.isNotEmpty) 'city': location.city,
      if (location.state.isNotEmpty) 'state': location.state,
    };
  }

  String _parseLatestFullLength(String html) {
    var latest = '';
    final rows = RegExp(
      r'<tr[\s\S]*?</tr>',
      caseSensitive: false,
    ).allMatches(html);
    for (final row in rows) {
      final cells = RegExp(
        r'<td[\s\S]*?</td>',
        caseSensitive: false,
      ).allMatches(row.group(0)!).map((c) => c.group(0)!).toList();
      if (cells.length < 2) continue;
      final typeText = cells[1].replaceAll(RegExp(r'<[^>]+>'), '').trim();
      if (typeText != 'Full-length') continue;
      final link = RegExp(
        r'<a[^>]*>([^<]+)</a>',
        caseSensitive: false,
      ).firstMatch(cells[0]);
      if (link != null) {
        latest = _decodeHtml(link.group(1)!.trim());
      }
    }
    return latest;
  }

  String _parseFirstOfficialLink(String html) {
    var inOfficial = false;
    final rows = RegExp(
      r'<tr[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    ).allMatches(html);
    for (final row in rows) {
      final full = row.group(0)!;
      final idMatch = RegExp(
        r'id="([^"]+)"',
        caseSensitive: false,
      ).firstMatch(full);
      final rowId = idMatch?.group(1) ?? '';
      if (rowId.startsWith('header_Official') &&
          !rowId.toLowerCase().contains('merchandise')) {
        inOfficial = true;
        continue;
      }
      if (rowId.startsWith('header_') && inOfficial) break;
      if (!inOfficial) continue;
      final href = RegExp(
        r'href="([^"]+)"',
        caseSensitive: false,
      ).firstMatch(full);
      if (href != null) return href.group(1)!.trim();
    }
    return '';
  }

  // --- Bandcamp -------------------------------------------------------------

  Future<({Map<String, String> data, List<String> warnings})> _fromBandcamp(
    String url,
    String fallbackName, {
    String fallbackGenre = '',
  }) async {
    final warnings = <String>[];
    final artistUrl = canonicalBandcampArtistUrl(url) ?? url.trim();
    if (!_isBandcampPageUrl(artistUrl)) {
      throw StateError(
        'Bandcamp URL must be an artist page '
        '(e.g. https://knifeback.bandcamp.com)',
      );
    }
    final info = parseBandcampArtistPage(await _bcGet(artistUrl), artistUrl);
    var latestAlbum = '';
    try {
      final musicUrl = Uri.parse(artistUrl).replace(path: '/music').toString();
      latestAlbum = parseBandcampLatestAlbum(await _bcGet(musicUrl));
    } catch (e) {
      warnings.add('Bandcamp discography fetch failed: $e');
    }
    final bandName = info.name.trim().isNotEmpty
        ? info.name.trim()
        : fallbackName.trim();
    if (bandName.isEmpty) {
      throw StateError('Could not determine band name from Bandcamp.');
    }
    final location = parseBandcampLocation(info.location);
    final site = info.officialSite.trim().isNotEmpty
        ? info.officialSite.trim()
        : artistUrl;
    final data = <String, String>{
      'bandName': bandName,
      'officalSite': _stripScheme(site),
      'imageUrl': _stripScheme(info.imageUrl),
      'genre': info.genre.trim().isNotEmpty
          ? info.genre.trim()
          : fallbackGenre.trim(),
      'latestAlbum': latestAlbum,
      'country': location.country,
      if (location.city.isNotEmpty) 'city': location.city,
      if (location.state.isNotEmpty) 'state': location.state,
    };
    return (data: data, warnings: warnings);
  }

  Future<List<BandcampSearchHit>> _searchBandcampExact(String name) async {
    final byUrl = <String, BandcampSearchHit>{};
    Future<void> absorb(String query) async {
      for (final hit in parseBandcampAutocomplete(
        await _bcPostAutocomplete(query),
      )) {
        if (!bandNamesEqualForDiscover(hit.name, name)) continue;
        byUrl.putIfAbsent(hit.url, () => hit);
      }
    }

    await absorb(name.trim());
    if (byUrl.isEmpty) {
      final folded = foldBandNameForMatch(name);
      if (folded.isNotEmpty && folded != name.trim().toLowerCase()) {
        await absorb(folded);
      }
    }
    return byUrl.values.toList();
  }

  bool _isBandcampPageUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return false;
    return uri.scheme == 'http' || uri.scheme == 'https';
  }

  Future<String> _bcPostAutocomplete(String query) async {
    await _rateLimitBc();
    final started = DateTime.now();
    final resp = await http
        .post(
          Uri.parse(
            'https://bandcamp.com/api/bcsearch_public_api/1/autocomplete_elastic',
          ),
          headers: const {
            'User-Agent': kSafariUserAgent,
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'Origin': 'https://bandcamp.com',
            'Referer': 'https://bandcamp.com/',
          },
          body: jsonEncode({
            'search_text': query,
            'search_filter': '',
            'full_page': false,
            'fan_id': null,
          }),
        )
        .timeout(const Duration(seconds: 25));
    _time(
      'Bandcamp search HTTP ${resp.statusCode} "$query"',
      took: DateTime.now().difference(started),
    );
    if (resp.statusCode < 200 ||
        resp.statusCode >= 300 ||
        !resp.body.trimLeft().startsWith('{')) {
      throw StateError('Bandcamp search HTTP ${resp.statusCode}');
    }
    return resp.body;
  }

  Future<String> _bcGet(String url) async {
    await _rateLimitBc();
    final started = DateTime.now();
    final resp = await http
        .get(
          Uri.parse(url),
          headers: const {
            'User-Agent': kSafariUserAgent,
            'Accept': 'text/html,application/xhtml+xml',
            'Accept-Language': 'en-US,en;q=0.9',
          },
        )
        .timeout(const Duration(seconds: 25));
    _time(
      'Bandcamp HTTP ${resp.statusCode} $url',
      took: DateTime.now().difference(started),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300 || resp.body.isEmpty) {
      throw StateError('Bandcamp HTTP ${resp.statusCode}');
    }
    return resp.body;
  }

  Future<void> _rateLimitBc() async {
    final started = DateTime.now();
    await _bcPacer.waitTurn();
    final waited = DateTime.now().difference(started);
    if (waited.inMilliseconds > 50) {
      _time('Bandcamp rate-limit wait', took: waited);
    }
  }

  // --- MusicBrainz ----------------------------------------------------------

  Future<({Map<String, String> data, List<String> warnings})>
  _fromMusicBrainzUrl(String url, {required String fallbackName}) async {
    final m = _mbArtistUrl.firstMatch(url.trim());
    if (m == null) {
      throw StateError(
        'MusicBrainz URL must be an artist page '
        '(e.g. https://musicbrainz.org/artist/f291ffa8-891c-46ae-ba5e-fd3c53db56f0)',
      );
    }
    return _fromMusicBrainzArtist(m.group(1)!.toLowerCase(), fallbackName);
  }

  /// Open Metal Archives name search, then keep only tight Discover matches
  /// (case + accent fold; e.g. ü≈u, ñ≈n). Never uses MA "exact" search — that
  /// misses ASCII vs accented spellings.
  Future<List<MaBandSearchHit>> _searchMetalArchivesExact(String name) async {
    final byUrl = <String, MaBandSearchHit>{};
    void absorb(Iterable<MaBandSearchHit> hits) {
      for (final hit in hits) {
        if (!bandNamesEqualForDiscover(hit.name, name)) continue;
        byUrl.putIfAbsent(hit.url, () => hit);
      }
    }

    absorb(await _fetchMetalArchivesSearchRows(name));
    // Only pay for a second search when the original spelling found nothing.
    if (byUrl.isEmpty) {
      final folded = foldBandNameForMatch(name);
      // String inequality: e.g. "Mötley" → also try "motley" against MA's index.
      if (folded.isNotEmpty && folded != name) {
        absorb(await _fetchMetalArchivesSearchRows(folded));
      }
    }
    return byUrl.values.toList();
  }

  Future<List<MaBandSearchHit>> _fetchMetalArchivesSearchRows(
    String query,
  ) async {
    final uri = Uri.https(
      'www.metal-archives.com',
      '/search/ajax-advanced/searching/bands/',
      {
        'exactBandMatch': '0',
        'bandName': query,
        'sEcho': '1',
        'iColumns': '6',
        'iDisplayStart': '0',
        'iDisplayLength': '200',
      },
    );
    // Prefer JSON, but WebView/CF sometimes returns HTML (or HTML-wrapped /
    // mangled) search content. Parse either form.
    String body;
    try {
      body = await _fetchMaBody(uri.toString(), expectJson: true);
    } catch (_) {
      body = await _fetchMaBody(uri.toString(), expectJson: false);
    }
    return parseMetalArchivesSearchResponse(body);
  }

  /// MusicBrainz open search, then keep only tight Discover matches on
  /// name / sort-name (case + accent fold). Does not pick among duplicates.
  Future<List<Map<String, dynamic>>> _searchMusicBrainzExactArtists(
    String name, {
    bool Function()? abandon,
  }) async {
    final exactById = <String, Map<String, dynamic>>{};
    for (final q in musicBrainzSearchQueries(name)) {
      final encoded = Uri.encodeQueryComponent(q);
      final search = await _mbGet(
        '/artist/?query=$encoded&fmt=json&limit=25',
        abandon: abandon,
      );
      final artists = (search['artists'] as List<dynamic>?) ?? const [];
      for (final raw in artists) {
        if (raw is! Map) continue;
        if (!musicBrainzArtistMatchesExactName(raw, name)) continue;
        final artist = Map<String, dynamic>.from(raw);
        final id = (artist['id'] ?? '').toString();
        if (id.isEmpty) continue;
        exactById.putIfAbsent(id, () => artist);
      }
    }
    return exactById.values.toList();
  }

  Future<({Map<String, String> data, List<String> warnings})>
  _fromMusicBrainzArtist(String mbid, String fallbackName) async {
    final warnings = <String>[];
    final logoFuture = TheAudioDb.logoUrl(mbid);
    final detail = await _mbGet(
      '/artist/$mbid?inc=url-rels+tags+genres+release-groups&fmt=json',
    );

    final bandName = (detail['name']?.toString() ?? '').trim().isNotEmpty
        ? detail['name'].toString().trim()
        : fallbackName.trim();
    if (bandName.isEmpty) {
      throw StateError('Could not determine band name from MusicBrainz.');
    }

    final latestAlbum = _latestStudioAlbum(detail);

    var wikipedia = _urlForTypes(detail, const ['wikipedia']);
    if (wikipedia.isNotEmpty &&
        !wikipedia.toLowerCase().contains('wikipedia.org')) {
      wikipedia = '';
    }

    var metalArchives = _urlForTypes(detail, const ['metal archives']);
    if (metalArchives.isEmpty) {
      metalArchives = _urlContaining(detail, 'metal-archives.com');
    }

    var official = _urlForTypes(detail, const [
      'official homepage',
      'official site',
    ]);
    if (official.isEmpty) {
      official = _urlForTypes(detail, const ['bandcamp']);
    }

    final audioDbLogo = await logoFuture;
    final image = audioDbLogo.isNotEmpty
        ? audioDbLogo
        : await _resolveMbImage(detail, preview: false);

    var location = parseMusicBrainzLocation(detail);
    var state = location.state;
    if (state.isEmpty &&
        (detail['country']?.toString() ?? '').trim().toUpperCase() == 'US') {
      final beginArea = detail['begin-area'];
      final beginId = beginArea is Map ? beginArea['id']?.toString() : null;
      if (beginId != null && beginId.isNotEmpty) {
        state = await _stateFromAreaHierarchy(beginId);
      }
    }

    final data = <String, String>{
      'bandName': bandName,
      'musicBrainz': 'https://musicbrainz.org/artist/$mbid',
      'country': expandMusicBrainzCountry(detail['country']?.toString() ?? ''),
      'genre': formatMusicBrainzGenre(detail),
      'officalSite': _stripScheme(official),
      'wikipedia': wikipedia,
      'youtube': '',
      'metalArchives': metalArchives,
      'imageUrl': _stripScheme(image),
      'latestAlbum': latestAlbum.$1,
      if (location.city.isNotEmpty) 'city': location.city,
      if (state.isNotEmpty) 'state': state,
    };

    return (data: data, warnings: warnings);
  }

  /// Walk MusicBrainz area parents to find a US state subdivision.
  Future<String> _stateFromAreaHierarchy(
    String areaId, {
    int maxDepth = 6,
  }) async {
    final queue = <String>[areaId];
    final seen = <String>{};

    while (queue.isNotEmpty && seen.length < maxDepth) {
      final currentId = queue.removeAt(0);
      if (currentId.isEmpty || seen.contains(currentId)) continue;
      seen.add(currentId);

      Map<String, dynamic> area;
      try {
        area = await _mbGet('/area/$currentId?inc=area-rels&fmt=json');
      } catch (_) {
        continue;
      }

      final areaType = (area['type']?.toString() ?? '').trim().toLowerCase();
      final areaName = (area['name']?.toString() ?? '').trim();

      if (areaType == 'subdivision') {
        final code = stateNameToCode(areaName);
        if (code.isNotEmpty) return code;
      }

      for (final isoCode
          in (area['iso-3166-2-codes'] as List<dynamic>?) ?? const []) {
        if (isoCode is! String) continue;
        if (!isoCode.toUpperCase().startsWith('US-')) continue;
        final suffix = isoCode.split('-').last.trim().toUpperCase();
        if (suffix.length == 2) return suffix;
      }

      for (final rel in (area['relations'] as List<dynamic>?) ?? const []) {
        if (rel is! Map) continue;
        if (rel['type'] != 'part of') continue;
        final parent = rel['area'];
        if (parent is! Map) continue;
        final parentId = parent['id']?.toString() ?? '';
        if (parentId.isEmpty) continue;

        final parentType = (parent['type']?.toString() ?? '')
            .trim()
            .toLowerCase();
        final parentName = (parent['name']?.toString() ?? '').trim();
        if (parentType == 'subdivision') {
          final code = stateNameToCode(parentName);
          if (code.isNotEmpty) return code;
        }
        for (final isoCode
            in (parent['iso-3166-2-codes'] as List<dynamic>?) ?? const []) {
          if (isoCode is! String) continue;
          if (!isoCode.toUpperCase().startsWith('US-')) continue;
          final suffix = isoCode.split('-').last.trim().toUpperCase();
          if (suffix.length == 2) return suffix;
        }
        queue.add(parentId);
      }
    }
    return '';
  }

  Future<Map<String, dynamic>> _mbGet(
    String path, {
    int maxAttempts = 3,
    bool Function()? abandon,
  }) async {
    final url = 'https://musicbrainz.org/ws/2$path';
    final shortPath = path.length > 80 ? '${path.substring(0, 80)}…' : path;
    final epoch = _mbEpoch;
    bool abandonNow() => epoch != _mbEpoch || (abandon?.call() ?? false);
    Object? lastError;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (abandonNow()) {
        throw StateError('MusicBrainz preview cancelled');
      }
      await _rateLimitMb();
      if (abandonNow()) {
        throw StateError('MusicBrainz preview cancelled');
      }
      final started = DateTime.now();
      http.Response resp;
      try {
        resp = await http
            .get(
              Uri.parse(url),
              headers: {
                'User-Agent': kMusicBrainzUserAgent,
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 30));
      } on TimeoutException catch (e) {
        lastError = e;
        _time(
          'MusicBrainz timeout $shortPath',
          took: DateTime.now().difference(started),
        );
        // One extra try. Repeating a hung call for the full budget would
        // leave Discover waiting for more than a minute.
        if (attempt >= 1 ||
            !_pauseMbRetry(attempt: attempt, maxAttempts: maxAttempts)) {
          throw e;
        }
        continue;
      } on IOException catch (e) {
        lastError = e;
        _time('MusicBrainz connection failed $shortPath ($e)');
        if (!_pauseMbRetry(attempt: attempt, maxAttempts: maxAttempts)) {
          throw e;
        }
        continue;
      } on http.ClientException catch (e) {
        lastError = e;
        _time('MusicBrainz connection failed $shortPath ($e)');
        if (!_pauseMbRetry(attempt: attempt, maxAttempts: maxAttempts)) {
          throw e;
        }
        continue;
      }
      _time(
        'MusicBrainz HTTP ${resp.statusCode} $shortPath',
        took: DateTime.now().difference(started),
      );
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return jsonDecode(resp.body) as Map<String, dynamic>;
      }
      lastError = StateError('MusicBrainz HTTP ${resp.statusCode}');
      final retry = musicBrainzRetryDelay(
        statusCode: resp.statusCode,
        retryAfter: resp.headers['retry-after'],
        attempt: attempt,
        maxAttempts: maxAttempts,
      );
      if (retry == null) throw lastError;
      _time('MusicBrainz HTTP ${resp.statusCode} retry in ${retry.inSeconds}s');
      _mbPacer.holdFor(retry);
    }
    throw lastError ?? StateError('MusicBrainz request failed');
  }

  /// Holds the next MusicBrainz call for [musicBrainzRetryDelay].
  ///
  /// Returns false when this status or attempt should not be repeated.
  bool _pauseMbRetry({
    required int attempt,
    required int maxAttempts,
    int statusCode = 503,
    String? retryAfter,
  }) {
    final retry = musicBrainzRetryDelay(
      statusCode: statusCode,
      retryAfter: retryAfter,
      attempt: attempt,
      maxAttempts: maxAttempts,
    );
    if (retry == null) return false;
    // A 503 counts toward the one-per-second average. Nothing else is sent
    // until this wait has passed.
    _mbPacer.holdFor(retry);
    return true;
  }

  Future<void> _rateLimitMb() async {
    final started = DateTime.now();
    await _mbPacer.waitTurn();
    final waited = DateTime.now().difference(started);
    if (waited.inMilliseconds > 50) {
      _time('MusicBrainz rate-limit wait', took: waited);
    }
  }

  (String, List<String>) _latestStudioAlbum(Map<String, dynamic> detail) {
    final groups = (detail['release-groups'] as List<dynamic>?) ?? const [];
    var albums = groups.whereType<Map>().where((rg) {
      if (rg['primary-type'] != 'Album') return false;
      final secondary = (rg['secondary-types'] as List<dynamic>?) ?? const [];
      return !secondary.contains('Compilation') && !secondary.contains('Live');
    }).toList();
    if (albums.isEmpty) {
      albums = groups
          .whereType<Map>()
          .where((rg) => rg['primary-type'] == 'Album')
          .toList();
    }
    if (albums.isEmpty) {
      return ('', ['No album release groups found on MusicBrainz.']);
    }
    albums.sort((a, b) {
      final da = (a['first-release-date'] ?? '').toString();
      final db = (b['first-release-date'] ?? '').toString();
      return db.compareTo(da);
    });
    final title = (albums.first['title'] ?? '').toString().trim();
    if (title.isEmpty) {
      return ('', ['Latest album title missing on MusicBrainz.']);
    }
    return (title, const []);
  }

  Future<String> _resolveMbImage(
    Map<String, dynamic> detail, {
    required bool preview,
  }) async {
    final groups = (detail['release-groups'] as List<dynamic>?) ?? const [];
    final albums =
        groups
            .whereType<Map>()
            .where((rg) => rg['primary-type'] == 'Album')
            .toList()
          ..sort((a, b) {
            final da = (a['first-release-date'] ?? '').toString();
            final db = (b['first-release-date'] ?? '').toString();
            return db.compareTo(da);
          });
    if (albums.isEmpty) {
      _time('cover art skipped, no album');
      return '';
    }
    final rgId = albums.first['id']?.toString() ?? '';
    if (rgId.isEmpty) return '';
    try {
      final payload = await _fetchCoverArtDocument(rgId);
      if (payload == null) return '';
      return coverArtFrontUrl(payload, preview: preview);
    } catch (_) {}
    return '';
  }

  /// Cover Art Archive JSON. Windows uses the system HTTP stack because
  /// Dart's client fails that site's certificate.
  Future<Map?> _fetchCoverArtDocument(String releaseGroupId) async {
    final url = 'https://coverartarchive.org/release-group/$releaseGroupId';
    final started = DateTime.now();
    _time('cover art request $releaseGroupId');
    if (Platform.isWindows) {
      final fetched = await WindowsSystemHttp.fetchText(
        url,
        userAgent: kSafariUserAgent,
        accept: 'application/json',
      );
      _time(
        'cover art HTTP ${fetched.status ?? "none"} $releaseGroupId',
        took: DateTime.now().difference(started),
      );
      if (fetched.status == null ||
          fetched.status! < 200 ||
          fetched.status! >= 300 ||
          fetched.body.isEmpty) {
        return null;
      }
      final payload = jsonDecode(fetched.body);
      return payload is Map ? payload : null;
    }
    final resp = await http
        .get(
          Uri.parse(url),
          headers: {
            'User-Agent': kSafariUserAgent,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 20));
    _time(
      'cover art HTTP ${resp.statusCode} $releaseGroupId',
      took: DateTime.now().difference(started),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
    final payload = jsonDecode(resp.body);
    return payload is Map ? payload : null;
  }

  String _urlForTypes(Map<String, dynamic> detail, List<String> types) {
    final lowered = types.map((t) => t.toLowerCase()).toSet();
    for (final rel in (detail['relations'] as List<dynamic>? ?? const [])) {
      if (rel is! Map) continue;
      final relType = (rel['type'] ?? '').toString().toLowerCase();
      final resource =
          ((rel['url'] is Map) ? rel['url']['resource'] : null)
              ?.toString()
              .trim() ??
          '';
      if (lowered.contains(relType) && resource.isNotEmpty) return resource;
    }
    return '';
  }

  String _urlContaining(Map<String, dynamic> detail, String needle) {
    final n = needle.toLowerCase();
    for (final rel in (detail['relations'] as List<dynamic>? ?? const [])) {
      if (rel is! Map) continue;
      final resource =
          ((rel['url'] is Map) ? rel['url']['resource'] : null)
              ?.toString()
              .trim() ??
          '';
      if (resource.toLowerCase().contains(n)) return resource;
    }
    return '';
  }

  // --- HTTP / helpers -------------------------------------------------------

  http.Client _maHtmlClient() =>
      _htmlClient ??= createMetalArchivesHttpClient();

  Future<String> _fetchHtml(String url) => _fetchMaBody(url, expectJson: false);

  bool _isAcceptableMaBody(String body, {required bool expectJson}) {
    return MaWebHtmlFetch.isAcceptableMaBody(body, expectJson: expectJson);
  }

  Future<void> _ignoreMaFetch(Future<String> future) async {
    try {
      await future;
    } catch (_) {}
  }

  Future<String> _fetchMaBody(String url, {required bool expectJson}) async {
    final queued = DateTime.now();
    await _maFetchSlots.acquire();
    final wait = DateTime.now().difference(queued);
    if (wait.inMilliseconds > 50) {
      _time('Metal Archives waiting for a free fetch', took: wait);
    }
    final started = DateTime.now();
    try {
      final body = await _fetchMaBodyUnlocked(url, expectJson: expectJson);
      _time(
        'Metal Archives fetch ${body.length} bytes $url',
        took: DateTime.now().difference(started),
      );
      return body;
    } catch (e) {
      _time(
        'Metal Archives fetch failed $url ($e)',
        took: DateTime.now().difference(started),
      );
      rethrow;
    } finally {
      _maFetchSlots.release();
    }
  }

  Future<String> _fetchMaBodyUnlocked(
    String url, {
    required bool expectJson,
  }) async {
    Object? lastError;

    // Mac and iOS use URLSession with the allowlisted agent. Windows system
    // HTTP is rejected with 403 on every Metal Archives URL, so those
    // requests go straight to WebView2.
    if (!Platform.isWindows) {
      final httpStarted = DateTime.now();
      try {
        final resp = await _maHtmlClient()
            .get(Uri.parse(url), headers: kMetalArchivesHtmlHeaders)
            .timeout(const Duration(seconds: 12));
        final accepted =
            resp.statusCode >= 200 &&
            resp.statusCode < 300 &&
            _isAcceptableMaBody(resp.body, expectJson: expectJson);
        await MaFetchLog.append(
          MaFetchLog.entry(
            transport: 'http',
            url: url,
            expectJson: expectJson,
            elapsed: DateTime.now().difference(httpStarted),
            accepted: accepted,
            status: resp.statusCode,
            sent: kMetalArchivesHtmlHeaders,
            responseHeaders: resp.headers,
            body: resp.body,
          ),
        );
        if (accepted) return resp.body;
        lastError = 'HTTP ${resp.statusCode} (${resp.body.length} bytes)';
      } catch (e) {
        await MaFetchLog.append(
          MaFetchLog.entry(
            transport: 'http',
            url: url,
            expectJson: expectJson,
            elapsed: DateTime.now().difference(httpStarted),
            accepted: false,
            sent: kMetalArchivesHtmlHeaders,
            error: e.toString(),
          ),
        );
        lastError = e;
      }
    }

    // Hidden browser when the system client is blocked. iOS uses WKWebView.
    // Windows uses WebView2 and keeps polling until the page is actually there.
    if (MaWebHtmlFetch.isSupported) {
      final browserStarted = DateTime.now();
      final transport = Platform.isWindows ? 'Windows WebView2' : 'iOS WebView';
      _time('$transport start warm=${MaWebHtmlFetch.windowsSessionWarm} $url');
      try {
        final browserTimeout = Platform.isIOS
            ? const Duration(seconds: 32)
            : (MaWebHtmlFetch.windowsSessionWarm
                  ? const Duration(seconds: 18)
                  : const Duration(seconds: 50));
        final html = await MaWebHtmlFetch.fetchHtml(
          url,
          expectJson: expectJson,
        ).timeout(browserTimeout);
        final accepted = _isAcceptableMaBody(html, expectJson: expectJson);
        _time(
          '$transport ${accepted ? "accepted" : "rejected"} '
          '${html.length} bytes $url',
          took: DateTime.now().difference(browserStarted),
        );
        if (accepted) {
          return html;
        }
        lastError = expectJson
            ? 'Browser fetch returned non-JSON or blocked body'
            : 'Browser fetch returned blocked or short HTML';
      } catch (e) {
        _time(
          '$transport failed $url ($e)',
          took: DateTime.now().difference(browserStarted),
        );
        lastError = e;
      }
    }

    // Desktop curl fallback (macOS/Linux), with the same agent and headers.
    if (Platform.isMacOS || Platform.isLinux) {
      final fromCurl = await _fetchMaBodyViaCurl(url, expectJson: expectJson);
      if (fromCurl.body != null) return fromCurl.body!;
      lastError = fromCurl.error ?? lastError;
    }

    final logPath = await _maLogPath();
    throw StateError(
      'Metal Archives returned a blocked or empty response ($lastError).'
      '${logPath.isEmpty ? '' : ' Log: $logPath'}',
    );
  }

  Future<String> _maLogPath() async {
    try {
      return (await MaFetchLog.file()).path;
    } catch (_) {
      return '';
    }
  }

  Future<({String? body, Object? error})> _fetchMaBodyViaCurl(
    String url, {
    required bool expectJson,
  }) async {
    try {
      final result = await Process.run(
        Platform.isWindows ? 'curl.exe' : 'curl',
        [
          '-sL',
          '--max-time',
          '25',
          for (final entry in kMetalArchivesHtmlHeaders.entries) ...[
            '-H',
            '${entry.key}: ${entry.value}',
          ],
          url,
        ],
      );
      final out = (result.stdout as String?) ?? '';
      if (result.exitCode == 0 &&
          _isAcceptableMaBody(out, expectJson: expectJson)) {
        return (body: out, error: null);
      }
      return (
        body: null,
        error: result.exitCode != 0
            ? 'curl exit ${result.exitCode}'
            : 'curl returned blocked or short body (${out.length} bytes)',
      );
    } catch (e) {
      return (body: null, error: e);
    }
  }

  String _stripScheme(String url) {
    var v = url.trim();
    if (v.toLowerCase().startsWith('https://')) return v.substring(8);
    if (v.toLowerCase().startsWith('http://')) return v.substring(7);
    return v;
  }

  String _wikipediaSearch(String name) =>
      'https://en.wikipedia.org/wiki/Special:Search/${Uri.encodeComponent(name)}';

  String _youtubeSearch(String name, String album) {
    final band = Uri.encodeComponent(name);
    final suffix = album.trim().isEmpty
        ? band
        : '$band+${Uri.encodeComponent(album.trim())}';
    return 'https://www.youtube.com/results?search_query=official+music+video+$suffix';
  }

  String _decodeHtml(String value) {
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ');
  }
}

class DiscoverResult {
  DiscoverResult._({
    required this.ok,
    this.data = const {},
    this.warnings = const [],
    this.source = '',
    this.error = '',
    this.pickListUrl = '',
    this.pickListLabel = '',
    this.choices = const [],
    Stream<BandDiscoverChoice>? coverUpdates,
    Stream<String>? warningUpdates,
    void Function()? cancelCoverPreview,
    this.coverPreviewRunning = false,
  }) : coverUpdates = coverUpdates ?? const Stream<BandDiscoverChoice>.empty(),
       warningUpdates = warningUpdates ?? const Stream<String>.empty(),
       cancelCoverPreview = cancelCoverPreview ?? _ignoreCoverPreview;

  factory DiscoverResult.ok({
    required Map<String, String> data,
    required List<String> warnings,
    required String source,
  }) => DiscoverResult._(
    ok: true,
    data: data,
    warnings: warnings,
    source: source,
  );

  factory DiscoverResult.fail(
    String error,
    List<String> warnings, {
    String pickListUrl = '',
    String pickListLabel = '',
  }) => DiscoverResult._(
    ok: false,
    error: error,
    warnings: warnings,
    pickListUrl: pickListUrl,
    pickListLabel: pickListLabel,
  );

  static void _ignoreCoverPreview() {}

  /// Several exact-name bands. The form stays empty until the user picks one.
  ///
  /// [coverUpdates] emits a row again when a logo arrives.
  /// [cancelCoverPreview] stops those lookups.
  factory DiscoverResult.choose(
    List<BandDiscoverChoice> choices,
    List<String> warnings, {
    Stream<BandDiscoverChoice>? coverUpdates,
    Stream<String>? warningUpdates,
    void Function()? cancelCoverPreview,
    bool coverPreviewRunning = false,
  }) => DiscoverResult._(
    ok: false,
    warnings: warnings,
    choices: choices,
    coverUpdates: coverUpdates,
    warningUpdates: warningUpdates,
    cancelCoverPreview: cancelCoverPreview,
    coverPreviewRunning: coverPreviewRunning,
  );

  final bool ok;
  final Map<String, String> data;
  final List<String> warnings;
  final String source;
  final String error;

  /// Browser link kept for older failure paths. Name search uses [choices].
  final String pickListUrl;
  final String pickListLabel;

  /// Exact-name bands to show when [needsChoice] is true.
  final List<BandDiscoverChoice> choices;

  /// Rows whose [BandDiscoverChoice.logoUrl] was just filled in, or a
  /// MusicBrainz row that arrived after the chooser opened.
  final Stream<BandDiscoverChoice> coverUpdates;

  /// A lookup warning that arrived after the chooser opened.
  final Stream<String> warningUpdates;

  /// Stops logo and cover lookups still running for [coverUpdates].
  final void Function() cancelCoverPreview;

  /// True while logo and cover lookups are still running.
  final bool coverPreviewRunning;

  bool get needsChoice => choices.isNotEmpty;
}

/// One exact-name band shown in the Discover chooser.
class BandDiscoverChoice {
  const BandDiscoverChoice({
    required this.name,
    required this.source,
    this.logoUrl = '',
    this.city = '',
    this.country = '',
    this.genre = '',
    this.metalArchivesUrl = '',
    this.bandcampUrl = '',
    this.musicBrainzUrl = '',
    this.artworkPending = false,
  });

  final String name;

  /// `metal_archives`, `bandcamp`, or `musicbrainz`.
  final String source;
  final String logoUrl;
  final String city;
  final String country;
  final String genre;
  final String metalArchivesUrl;
  final String bandcampUrl;
  final String musicBrainzUrl;

  /// True while this row is still looking up a logo or album cover.
  final bool artworkPending;

  String get sourceLabel => switch (source) {
    'musicbrainz' => 'MusicBrainz',
    'bandcamp' => 'Bandcamp',
    _ => 'Metal Archives',
  };

  BandDiscoverChoice copyWith({
    String? logoUrl,
    String? bandcampUrl,
    String? musicBrainzUrl,
    bool? artworkPending,
  }) {
    return BandDiscoverChoice(
      name: name,
      source: source,
      logoUrl: logoUrl ?? this.logoUrl,
      city: city,
      country: country,
      genre: genre,
      metalArchivesUrl: metalArchivesUrl,
      bandcampUrl: bandcampUrl ?? this.bandcampUrl,
      musicBrainzUrl: musicBrainzUrl ?? this.musicBrainzUrl,
      artworkPending: artworkPending ?? this.artworkPending,
    );
  }
}

class MaBandSearchHit {
  const MaBandSearchHit({
    required this.name,
    required this.url,
    this.genre = '',
    this.country = '',
    this.formedYear = '',
  });

  final String name;
  final String url;
  final String genre;
  final String country;
  final String formedYear;
}

/// Which editor field a stored lineup link belongs in.
enum StoredBandLinkField { metalArchives, musicBrainz }

/// MusicBrainz URLs open in the MusicBrainz field. Metal Archives URLs, and
/// anything that is neither, open in the Metal Archives field.
StoredBandLinkField bandLinkFieldForUrl(String url) {
  final lower = url.trim().toLowerCase();
  if (lower.contains('musicbrainz.org')) {
    return StoredBandLinkField.musicBrainz;
  }
  return StoredBandLinkField.metalArchives;
}

/// Metal Archives band-name search results page for ambiguous Discover picks.
String metalArchivesSearchUrl(String name) => Uri.https(
  'www.metal-archives.com',
  '/search',
  {'searchString': name, 'type': 'band_name'},
).toString();

/// MusicBrainz artist search results page for ambiguous Discover picks.
String musicBrainzSearchUrl(String name) => Uri.https(
  'musicbrainz.org',
  '/search',
  {'query': name, 'type': 'artist', 'method': 'indexed'},
).toString();

/// Queries for a MusicBrainz name search.
///
/// Case-only variants are omitted. MusicBrainz already ignores case, and a
/// second request for "lockjaw" after "Lockjaw" just burns the rate limit.
/// A folded spelling is added when accents or punctuation differ
/// (Gürschach → gurschach, SATAN! → satan).
List<String> musicBrainzSearchQueries(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return const [];
  final queries = <String>[trimmed];
  final folded = foldBandNameForMatch(trimmed);
  if (folded.isNotEmpty && folded != trimmed.toLowerCase()) {
    queries.add(folded);
  }
  return queries;
}

/// Up to ten albums in one browse. The chooser picks among these.
String musicBrainzAlbumBrowsePath(String artistId) {
  return _musicBrainzReleaseGroupBrowsePath(artistId, type: 'album');
}

/// Used only when the album browse is empty. Includes EPs and singles.
String musicBrainzOtherReleaseBrowsePath(String artistId) {
  return _musicBrainzReleaseGroupBrowsePath(artistId);
}

String _musicBrainzReleaseGroupBrowsePath(String artistId, {String? type}) {
  final query = Uri(
    queryParameters: {
      'artist': artistId.trim(),
      if (type != null) 'type': type,
      'limit': '10',
      'fmt': 'json',
    },
  ).query;
  return '/release-group?$query';
}

/// Newest studio albums first, then other albums, then EPs and singles.
///
/// At most [limit] ids, so a cover lookup stops after a few Cover Art
/// Archive tries. Live and compilation albums wait behind studio albums.
List<String> previewReleaseGroupIds(
  Map<String, dynamic> payload, {
  int limit = 3,
}) {
  final groups = payload['release-groups'];
  if (groups is! List) return const [];
  final studio = <Map>[];
  final otherAlbums = <Map>[];
  final rest = <Map>[];
  for (final raw in groups) {
    if (raw is! Map) continue;
    final id = (raw['id'] ?? '').toString().trim();
    if (id.isEmpty) continue;
    final primary = (raw['primary-type'] ?? '').toString().toLowerCase();
    if (primary == 'album') {
      if (_releaseGroupIsLiveOrCompilation(raw)) {
        otherAlbums.add(raw);
      } else {
        studio.add(raw);
      }
    } else {
      rest.add(raw);
    }
  }
  int newestFirst(Map a, Map b) {
    final da = (a['first-release-date'] ?? '').toString();
    final db = (b['first-release-date'] ?? '').toString();
    return db.compareTo(da);
  }

  studio.sort(newestFirst);
  otherAlbums.sort(newestFirst);
  rest.sort(newestFirst);
  final ids = <String>[];
  for (final group in [...studio, ...otherAlbums, ...rest]) {
    final id = (group['id'] ?? '').toString().trim();
    if (id.isEmpty || ids.contains(id)) continue;
    ids.add(id);
    if (ids.length >= limit) break;
  }
  return ids;
}

bool _releaseGroupIsLiveOrCompilation(Map group) {
  final secondary = group['secondary-types'];
  if (secondary is! List) return false;
  for (final type in secondary) {
    final name = type.toString().toLowerCase();
    if (name == 'live' || name == 'compilation') return true;
  }
  return false;
}

/// Replaces a row with the same source and page, attaches a MusicBrainz id
/// onto the Metal Archives or Bandcamp row it repeats, or appends a new
/// MusicBrainz row.
///
/// Returns [choices] itself when nothing changes.
List<BandDiscoverChoice> applyDiscoverCoverUpdate(
  List<BandDiscoverChoice> choices,
  BandDiscoverChoice updated,
) {
  final index = _discoverChoiceIndex(choices, updated);
  if (index >= 0) {
    if (_sameDiscoverChoice(choices[index], updated)) return choices;
    return [
      for (var i = 0; i < choices.length; i++)
        if (i == index) updated else choices[i],
    ];
  }
  if (updated.source != 'musicbrainz') return choices;
  final attached = _attachMusicBrainzChoice(choices, updated);
  if (attached != null) return attached;
  if (updated.musicBrainzUrl.trim().isEmpty) return choices;
  return [...choices, updated];
}

int _discoverChoiceIndex(
  List<BandDiscoverChoice> choices,
  BandDiscoverChoice updated,
) {
  final url = _discoverChoiceUrl(updated);
  if (url.isEmpty) return -1;
  for (var i = 0; i < choices.length; i++) {
    final choice = choices[i];
    if (choice.source == updated.source && _discoverChoiceUrl(choice) == url) {
      return i;
    }
  }
  return -1;
}

String _discoverChoiceUrl(BandDiscoverChoice choice) {
  return switch (choice.source) {
    'bandcamp' => choice.bandcampUrl.trim(),
    'musicbrainz' => choice.musicBrainzUrl.trim(),
    _ => choice.metalArchivesUrl.trim(),
  };
}

/// The kept row with [incoming]'s MusicBrainz URL, when they are the same band.
List<BandDiscoverChoice>? _attachMusicBrainzChoice(
  List<BandDiscoverChoice> choices,
  BandDiscoverChoice incoming,
) {
  for (var i = 0; i < choices.length; i++) {
    final kept = choices[i];
    if (kept.source == 'musicbrainz') continue;
    if (!musicBrainzDuplicatesMetalArchives(incoming, kept)) continue;
    final mbUrl = incoming.musicBrainzUrl.trim();
    if (mbUrl.isEmpty || kept.musicBrainzUrl.trim().isNotEmpty) return choices;
    final merged = kept.copyWith(musicBrainzUrl: mbUrl);
    return [
      for (var j = 0; j < choices.length; j++)
        if (j == i) merged else choices[j],
    ];
  }
  return null;
}

bool _sameDiscoverChoice(BandDiscoverChoice a, BandDiscoverChoice b) {
  return a.name == b.name &&
      a.source == b.source &&
      a.logoUrl == b.logoUrl &&
      a.city == b.city &&
      a.country == b.country &&
      a.genre == b.genre &&
      a.metalArchivesUrl == b.metalArchivesUrl &&
      a.bandcampUrl == b.bandcampUrl &&
      a.musicBrainzUrl == b.musicBrainzUrl &&
      a.artworkPending == b.artworkPending;
}

BandDiscoverChoice? _changedDiscoverChoice(
  List<BandDiscoverChoice> before,
  List<BandDiscoverChoice> after,
) {
  if (after.length == before.length + 1) return after.last;
  final count = before.length < after.length ? before.length : after.length;
  for (var i = 0; i < count; i++) {
    if (!_sameDiscoverChoice(before[i], after[i])) return after[i];
  }
  return null;
}

/// How long to wait before repeating a MusicBrainz call, or null to stop.
///
/// 429, 500, 502, 503, and 504 are temporary. A [retryAfter] of whole seconds
/// is honored up to 15. When the server does not say, the first wait is
/// 5 seconds and the next is 10. A one-second gap keeps the IP in the
/// 503 window. [attempt] is zero-based. The caller applies this through the
/// MusicBrainz pacer so the next call cannot start early.
Duration? musicBrainzRetryDelay({
  required int statusCode,
  required String? retryAfter,
  required int attempt,
  int maxAttempts = 3,
}) {
  const retryable = {429, 500, 502, 503, 504};
  if (!retryable.contains(statusCode)) return null;
  if (attempt >= maxAttempts - 1) return null;
  final seconds = int.tryParse((retryAfter ?? '').trim());
  if (seconds != null && seconds > 0) {
    return Duration(seconds: seconds > 15 ? 15 : seconds);
  }
  return Duration(seconds: attempt <= 0 ? 5 : 10);
}

/// TheAudioDB logo when that service has one, otherwise the Bandcamp picture.
String preferredBandcampLogo(String theAudioDbLogo, String bandcampImage) {
  final logo = theAudioDbLogo.trim();
  if (logo.isNotEmpty) return logo;
  return bandcampImage.trim();
}

/// Name-search logo when [returnedName] is the band that was filled.
///
/// A different artist, or an empty logo, keeps the Bandcamp picture.
String bandcampLogoFromAudioDbSearch({
  required String bandName,
  required String returnedName,
  required String logoUrl,
}) {
  final logo = logoUrl.trim();
  if (logo.isEmpty) return '';
  if (!bandNamesEqualForDiscover(returnedName, bandName)) return '';
  return logo;
}

/// ISO country code from MusicBrainz, or the original text when it is already
/// a name.
String expandMusicBrainzCountry(String code) {
  final raw = code.trim();
  if (raw.isEmpty) return '';
  if (raw.length > 3 || raw.contains(' ')) return raw;
  const map = {
    'US': 'United States',
    'GB': 'United Kingdom',
    'CA': 'Canada',
    'DE': 'Germany',
    'NO': 'Norway',
    'SE': 'Sweden',
    'FI': 'Finland',
    'DK': 'Denmark',
    'FR': 'France',
    'NL': 'Netherlands',
    'BE': 'Belgium',
    'AT': 'Austria',
    'CH': 'Switzerland',
    'IT': 'Italy',
    'ES': 'Spain',
    'PT': 'Portugal',
    'PL': 'Poland',
    'CZ': 'Czechia',
    'AU': 'Australia',
    'NZ': 'New Zealand',
    'JP': 'Japan',
    'BR': 'Brazil',
    'MX': 'Mexico',
    'IE': 'Ireland',
    'IS': 'Iceland',
    'RU': 'Russia',
    'UA': 'Ukraine',
    'GR': 'Greece',
    'TR': 'Turkey',
    'CL': 'Chile',
    'AR': 'Argentina',
    'XW': 'Worldwide',
  };
  return map[raw.toUpperCase()] ?? raw;
}

/// Top MusicBrainz genres, then tags. Empty when the artist has neither.
String formatMusicBrainzGenre(Map artist) {
  String cap(String value) {
    final parts = value.split('/').map((seg) {
      return seg
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .map((w) {
            if (w.length <= 3 &&
                w == w.toUpperCase() &&
                RegExp(r'^[A-Z0-9]+$').hasMatch(w)) {
              return w;
            }
            return w[0].toUpperCase() + w.substring(1).toLowerCase();
          })
          .join(' ');
    });
    return parts.join('/');
  }

  final genres = (artist['genres'] as List<dynamic>?) ?? const [];
  if (genres.isNotEmpty) {
    final ranked = [...genres.whereType<Map>()]
      ..sort(
        (a, b) =>
            ((b['count'] as num?) ?? 0).compareTo((a['count'] as num?) ?? 0),
      );
    return ranked
        .take(3)
        .map((g) => cap((g['name'] ?? '').toString()))
        .where((s) => s.isNotEmpty)
        .join(' / ');
  }
  final tags = (artist['tags'] as List<dynamic>?) ?? const [];
  if (tags.isNotEmpty) {
    final ranked = [...tags.whereType<Map>()]
      ..sort(
        (a, b) =>
            ((b['count'] as num?) ?? 0).compareTo((a['count'] as num?) ?? 0),
      );
    return ranked
        .take(3)
        .map((t) => cap((t['name'] ?? '').toString()))
        .where((s) => s.isNotEmpty)
        .join(' / ');
  }
  return '';
}

/// Genre line for a chooser card: tags when present, otherwise the
/// disambiguation comment (for example "industrial goth rock").
String musicBrainzChoiceGenre(Map artist) {
  final fromTags = formatMusicBrainzGenre(artist);
  if (fromTags.isNotEmpty) return fromTags;
  final raw = (artist['disambiguation'] ?? '').toString().trim();
  if (raw.isEmpty) return '';
  return formatMusicBrainzGenre({
    'tags': [
      {'name': raw, 'count': 1},
    ],
  });
}

String bandDiscoverCityLabel(String city, String state) {
  final c = city.trim();
  final s = state.trim();
  if (c.isEmpty) return s;
  if (s.isEmpty) return c;
  return '$c, $s';
}

/// City name only, so "San Jose, CA" and "San Jose" compare as the same place.
String bandDiscoverCityKey(String cityLabel) {
  final head = cityLabel.split(',').first.trim();
  return foldBandNameForMatch(head);
}

/// True when [musicBrainz] is the same act as a Metal Archives row.
///
/// A shared band-page URL matches. So does the same city, and the same
/// country when both rows have one. Metal Archives is the row that stays.
bool musicBrainzDuplicatesMetalArchives(
  BandDiscoverChoice musicBrainz,
  BandDiscoverChoice metalArchives,
) {
  final mbId = metalArchivesBandId(musicBrainz.metalArchivesUrl);
  final maId = metalArchivesBandId(metalArchives.metalArchivesUrl);
  if (mbId != null && maId != null && mbId == maId) return true;

  final mbCity = bandDiscoverCityKey(musicBrainz.city);
  final maCity = bandDiscoverCityKey(metalArchives.city);
  if (mbCity.isEmpty || maCity.isEmpty || mbCity != maCity) return false;

  final mbCountry = foldBandNameForMatch(musicBrainz.country);
  final maCountry = foldBandNameForMatch(metalArchives.country);
  if (mbCountry.isEmpty || maCountry.isEmpty) return true;
  return mbCountry == maCountry;
}

String _absoluteDiscoverUrl(String url) {
  final value = url.trim();
  if (value.startsWith('//')) return 'https:$value';
  return value;
}

/// Band id from a Metal Archives band page URL, if the URL is one.
String? metalArchivesBandId(String url) {
  final match = RegExp(
    r'https?://(?:www\.)?metal-archives\.com/bands/[^/\s]+/(\d+)',
    caseSensitive: false,
  ).firstMatch(url.trim());
  return match?.group(1);
}

/// Artist id from a MusicBrainz artist page URL.
String? musicBrainzArtistId(String url) {
  final match = RegExp(
    r'https?://(?:www\.)?musicbrainz\.org/artist/'
    r'([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})',
    caseSensitive: false,
  ).firstMatch(url.trim());
  return match?.group(1)?.toLowerCase();
}

BandDiscoverChoice bandDiscoverChoiceFromMetalArchives({
  required MaBandSearchHit hit,
  Map<String, String> page = const {},
}) {
  String pick(String key, String fallback) {
    final value = (page[key] ?? '').trim();
    return value.isNotEmpty ? value : fallback;
  }

  return BandDiscoverChoice(
    name: pick('bandName', hit.name),
    source: 'metal_archives',
    logoUrl: _absoluteDiscoverUrl(page['imageUrl'] ?? ''),
    city: bandDiscoverCityLabel(page['city'] ?? '', page['state'] ?? ''),
    country: pick('country', hit.country),
    genre: pick('genre', hit.genre),
    metalArchivesUrl: pick('metalArchives', hit.url),
  );
}

BandDiscoverChoice bandDiscoverChoiceFromBandcamp(BandcampSearchHit hit) {
  final location = parseBandcampLocation(hit.location);
  return BandDiscoverChoice(
    name: hit.name,
    source: 'bandcamp',
    logoUrl: _absoluteDiscoverUrl(hit.imageUrl),
    city: bandDiscoverCityLabel(location.city, location.state),
    country: location.country,
    genre: hit.genre,
    bandcampUrl: hit.url,
  );
}

BandDiscoverChoice bandDiscoverChoiceFromMusicBrainz(
  Map artist, {
  String metalArchivesUrl = '',
  String logoUrl = '',
}) {
  final name = (artist['name'] ?? '').toString().trim();
  final id = (artist['id'] ?? '').toString().trim();
  final detail = Map<String, dynamic>.from(artist);
  final location = parseMusicBrainzLocation(detail);
  return BandDiscoverChoice(
    name: name,
    source: 'musicbrainz',
    logoUrl: _absoluteDiscoverUrl(logoUrl),
    city: bandDiscoverCityLabel(location.city, location.state),
    country: expandMusicBrainzCountry((artist['country'] ?? '').toString()),
    genre: musicBrainzChoiceGenre(artist),
    metalArchivesUrl: metalArchivesUrl.trim(),
    musicBrainzUrl: id.isEmpty ? '' : 'https://musicbrainz.org/artist/$id',
  );
}

/// Metal Archives, then Bandcamp, then MusicBrainz.
///
/// A lower-priority row is omitted when it is the same band as one already
/// kept. A matching MusicBrainz id stays on that row so a missing logo can
/// still be looked up.
List<BandDiscoverChoice> combineBandDiscoverChoices({
  required List<BandDiscoverChoice> metalArchives,
  List<BandDiscoverChoice> bandcamp = const [],
  required List<BandDiscoverChoice> musicBrainz,
}) {
  final bcUnused = [...bandcamp];
  final mbUnused = [...musicBrainz];
  final maChoices = <BandDiscoverChoice>[];
  for (final ma in metalArchives) {
    bcUnused.removeWhere((bc) => musicBrainzDuplicatesMetalArchives(bc, ma));
    maChoices.add(_attachMusicBrainz(ma, mbUnused));
  }
  final bcChoices = <BandDiscoverChoice>[];
  for (final bc in bcUnused) {
    bcChoices.add(_attachMusicBrainz(bc, mbUnused));
  }
  return [...maChoices, ...bcChoices, ...mbUnused];
}

BandDiscoverChoice _attachMusicBrainz(
  BandDiscoverChoice kept,
  List<BandDiscoverChoice> musicBrainz,
) {
  final matchIndex = musicBrainz.indexWhere(
    (mb) => musicBrainzDuplicatesMetalArchives(mb, kept),
  );
  if (matchIndex == -1) return kept;
  final match = musicBrainz.removeAt(matchIndex);
  musicBrainz.removeWhere((mb) => musicBrainzDuplicatesMetalArchives(mb, kept));
  final mbUrl = match.musicBrainzUrl.trim();
  if (kept.musicBrainzUrl.trim().isEmpty && mbUrl.isNotEmpty) {
    return kept.copyWith(musicBrainzUrl: mbUrl);
  }
  return kept;
}

/// Counts for the chooser heading, in source priority order.
String bandDiscoverChoiceSummary(List<BandDiscoverChoice> choices) {
  int count(String source) => choices.where((c) => c.source == source).length;
  return 'Metal Archives ${count('metal_archives')}, '
      'Bandcamp ${count('bandcamp')}, '
      'MusicBrainz ${count('musicbrainz')}. '
      'Pick the booked band.';
}

/// After Discover, each word starts with a capital letter and the rest of
/// the word is lowercase. `ABSOLUTE DARKNESS` becomes `Absolute Darkness`.
String discoverBandNameCase(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return trimmed;
  return trimmed.replaceAllMapped(RegExp(r'\S+'), (match) {
    return _discoverTitleCaseWord(match.group(0)!);
  });
}

String _discoverTitleCaseWord(String word) {
  final lower = word.toLowerCase();
  final buffer = StringBuffer();
  var capitalized = false;
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    if (!capitalized && _discoverNameLetter.hasMatch(ch)) {
      buffer.write(ch.toUpperCase());
      capitalized = true;
    } else {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

final _discoverNameLetter = RegExp(r'\p{L}', unicode: true);

/// Fold band names for Discover matching: trim, lowercase, strip diacritics
/// (ü→u, ñ→n / Spanish tilde, ÿ→y, …), drop punctuation, and expand a few
/// Latin ligatures (ß→ss). Spelling, spacing, and extra words stay put.
String foldBandNameForMatch(String input) {
  final lower = input.trim().toLowerCase();
  final buf = StringBuffer();
  for (final rune in lower.runes) {
    // Combining marks (including tilde U+0303 used to form ñ in NFD).
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    final ch = String.fromCharCodes([rune]);
    if (_namePunctuation.hasMatch(ch)) continue;
    final mapped = _diacriticAscii[ch];
    if (mapped != null) {
      buf.write(mapped);
      continue;
    }
    buf.write(ch);
  }
  return buf.toString();
}

/// Periods, bangs, apostrophes, and the other Unicode punctuation marks.
final _namePunctuation = RegExp(r'\p{P}', unicode: true);

/// Discover name match: case, accents, and punctuation. Extra letters and
/// extra words still differ, so Satane and Satan's Hallow are not Satan.
bool bandNamesEqualForDiscover(String a, String b) =>
    foldBandNameForMatch(a) == foldBandNameForMatch(b);

/// @nodoc Kept for older call sites / tests; same as [bandNamesEqualForDiscover].
bool bandNamesEqualIgnoreCase(String a, String b) =>
    bandNamesEqualForDiscover(a, b);

/// MusicBrainz exact match: [name] or [sort-name] equals [query]
/// (case + diacritic fold).
///
/// Enables typed "Green Jelly" / "Gurschach" against "Green Jellÿ" / "Gürschach".
bool musicBrainzArtistMatchesExactName(Map artist, String query) {
  final artistName = (artist['name'] ?? '').toString();
  final sortName = (artist['sort-name'] ?? '').toString();
  return bandNamesEqualForDiscover(artistName, query) ||
      bandNamesEqualForDiscover(sortName, query);
}

/// Common Latin letters with diacritics → ASCII base (or ligature expansion).
const _diacriticAscii = <String, String>{
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ç': 'c',
  'ć': 'c',
  'ĉ': 'c',
  'ċ': 'c',
  'č': 'c',
  'ď': 'd',
  'đ': 'd',
  'ð': 'd',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ĕ': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ĝ': 'g',
  'ğ': 'g',
  'ġ': 'g',
  'ģ': 'g',
  'ĥ': 'h',
  'ħ': 'h',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ĩ': 'i',
  'ī': 'i',
  'ĭ': 'i',
  'į': 'i',
  'ı': 'i',
  'ĵ': 'j',
  'ķ': 'k',
  'ĺ': 'l',
  'ļ': 'l',
  'ľ': 'l',
  'ŀ': 'l',
  'ł': 'l',
  'ñ': 'n',
  'ń': 'n',
  'ņ': 'n',
  'ň': 'n',
  'ŉ': 'n',
  'ŋ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ō': 'o',
  'ŏ': 'o',
  'ő': 'o',
  'œ': 'oe',
  'ŕ': 'r',
  'ŗ': 'r',
  'ř': 'r',
  'ś': 's',
  'ŝ': 's',
  'ş': 's',
  'š': 's',
  'ș': 's',
  'ß': 'ss',
  'ţ': 't',
  'ť': 't',
  'ŧ': 't',
  'ț': 't',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ũ': 'u',
  'ū': 'u',
  'ŭ': 'u',
  'ů': 'u',
  'ű': 'u',
  'ų': 'u',
  'ŵ': 'w',
  'ý': 'y',
  'ÿ': 'y',
  'ŷ': 'y',
  'ź': 'z',
  'ż': 'z',
  'ž': 'z',
  'æ': 'ae',
  'þ': 'th',
};

final _maSearchLink = RegExp(
  // MA sometimes prefixes a strong match with '*" before the <a>.
  r'''\*?\s*<a[^>]*href=["'](https?://(?:www\.)?metal-archives\.com/bands/[^"']+)["'][^>]*>([^<]+)''',
  caseSensitive: false,
);

/// Parse Metal Archives ajax-advanced JSON **or** HTML search body.
List<MaBandSearchHit> parseMetalArchivesSearchResponse(String body) {
  final text = MaWebHtmlFetch.unwrapJsStringResult(body);
  final byUrl = <String, MaBandSearchHit>{};

  void absorb(MaBandSearchHit? hit) {
    if (hit == null) return;
    byUrl.putIfAbsent(hit.url, () => hit);
  }

  // 1) Prefer structured ajax JSON when present.
  final jsonPayload = _extractJsonObject(text);
  if (jsonPayload != null) {
    try {
      final decoded = jsonDecode(jsonPayload);
      if (decoded is Map) {
        final rows = (decoded['aaData'] as List<dynamic>?) ?? const [];
        for (final row in rows) {
          if (row is! List) continue;
          absorb(parseMetalArchivesSearchHit(row));
        }
      }
    } catch (_) {
      // Fall through to HTML scrape.
    }
  }

  // 2) Scrape band links from HTML (or broken / HTML-wrapped JSON).
  // Always run when JSON yielded nothing — MA often returns markup-only bodies
  // through WebView (including a leading '*' on strong matches).
  if (byUrl.isEmpty) {
    for (final hit in parseMetalArchivesSearchHtml(text)) {
      absorb(hit);
    }
  }

  return byUrl.values.toList();
}

/// Return the first top-level `{ … }` slice, or null if none.
String? _extractJsonObject(String body) {
  final start = body.indexOf('{');
  if (start < 0) return null;
  var depth = 0;
  var inString = false;
  var escape = false;
  for (var i = start; i < body.length; i++) {
    final ch = body[i];
    if (inString) {
      if (escape) {
        escape = false;
      } else if (ch == r'\') {
        escape = true;
      } else if (ch == '"') {
        inString = false;
      }
      continue;
    }
    if (ch == '"') {
      inString = true;
      continue;
    }
    if (ch == '{') depth++;
    if (ch == '}') {
      depth--;
      if (depth == 0) {
        return body.substring(start, i + 1);
      }
    }
  }
  // Incomplete object — still try decode from start.
  return body.substring(start);
}

/// Band rows from a Metal Archives search page, including genre and country
/// when the result is a table instead of ajax JSON.
List<MaBandSearchHit> parseMetalArchivesSearchHtml(String text) {
  final fromRows = <MaBandSearchHit>[];
  for (final row in RegExp(
    r'<tr\b[^>]*>[\s\S]*?</tr>',
    caseSensitive: false,
  ).allMatches(text)) {
    final hit = _hitFromSearchRowHtml(row.group(0)!);
    if (hit != null) fromRows.add(hit);
  }
  if (fromRows.isNotEmpty) return fromRows;

  final fromLinks = <MaBandSearchHit>[];
  for (final match in _maSearchLink.allMatches(text)) {
    final url = match.group(1)?.trim() ?? '';
    final name = _decodeHtmlEntities(match.group(2)?.trim() ?? '');
    if (url.isEmpty || name.isEmpty) continue;
    fromLinks.add(MaBandSearchHit(name: name, url: url));
  }
  return fromLinks;
}

MaBandSearchHit? _hitFromSearchRowHtml(String row) {
  final link = _maSearchLink.firstMatch(row);
  if (link == null) return null;
  final url = link.group(1)!.trim();
  final name = _decodeHtmlEntities(link.group(2)!.trim());
  if (url.isEmpty || name.isEmpty) return null;
  final cells = RegExp(r'<td\b[^>]*>[\s\S]*?</td>', caseSensitive: false)
      .allMatches(row)
      .map((cell) => _cellText(cell.group(0)!))
      .where((text) => text.isNotEmpty)
      .toList();
  return MaBandSearchHit(
    name: name,
    url: url,
    genre: cells.length > 1 ? cells[1] : '',
    country: cells.length > 2 ? cells[2] : '',
  );
}

String _cellText(String cell) {
  return _decodeHtmlEntities(
    cell
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim(),
  );
}

/// Parse one Metal Archives ajax-advanced band search row.
MaBandSearchHit? parseMetalArchivesSearchHit(List<dynamic> row) {
  if (row.isEmpty) return null;
  final cell = row[0]?.toString() ?? '';
  final match = _maSearchLink.firstMatch(cell);
  if (match == null) return null;
  final url = match.group(1)!.trim();
  final name = _decodeHtmlEntities(match.group(2)!.trim());
  if (name.isEmpty || url.isEmpty) return null;
  return MaBandSearchHit(
    name: name,
    url: url,
    genre: row.length > 1 ? _decodeHtmlEntities(row[1].toString().trim()) : '',
    country: row.length > 2
        ? _decodeHtmlEntities(row[2].toString().trim())
        : '',
    formedYear: row.length > 3
        ? _decodeHtmlEntities(row[3].toString().trim())
        : '',
  );
}

String _decodeHtmlEntities(String value) {
  return value
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ');
}

/// Front-cover URL from a Cover Art Archive release-group document.
///
/// MusicBrainz does not store a band logo. The picture is this front cover.
/// [preview] prefers the 250px thumbnail so the chooser does not download
/// the full scan. A stored band image uses the full front file.
String coverArtFrontUrl(Map payload, {bool preview = false}) {
  for (final image in (payload['images'] as List<dynamic>? ?? const [])) {
    if (image is! Map) continue;
    if (image['front'] != true) continue;
    final thumbs = image['thumbnails'];
    if (preview && thumbs is Map) {
      final small = (thumbs['250'] ?? thumbs['small'] ?? thumbs['large'] ?? '')
          .toString();
      if (small.isNotEmpty) return small;
    }
    final full = (image['image'] ?? '').toString();
    if (full.isNotEmpty) return full;
    if (thumbs is Map) {
      final large = (thumbs['large'] ?? thumbs['500'] ?? thumbs['250'] ?? '')
          .toString();
      if (large.isNotEmpty) return large;
    }
  }
  return '';
}

/// Runs [work] for each item, at most [concurrency] at a time, in input order.
///
/// Pass the same [slots] to two calls that should share one cap.
Future<List<R>> mapWithConcurrency<T, R>(
  List<T> items,
  Future<R> Function(T item) work, {
  int concurrency = kDiscoverLookupConcurrency,
  AsyncSlots? slots,
}) async {
  if (items.isEmpty) return <R>[];
  final limit = concurrency < 1 ? 1 : concurrency;
  final gate = slots ?? AsyncSlots(limit);
  final results = List<R?>.filled(items.length, null);
  var next = 0;

  Future<void> worker() async {
    while (true) {
      final index = next;
      if (index >= items.length) return;
      next = index + 1;
      await gate.acquire();
      try {
        results[index] = await work(items[index]);
      } finally {
        gate.release();
      }
    }
  }

  final workers = items.length < limit ? items.length : limit;
  await Future.wait(List.generate(workers, (_) => worker()));
  return [for (final item in results) item as R];
}

/// A fixed number of permits. Extra callers wait until one is released.
class AsyncSlots {
  AsyncSlots(this._free);

  int _free;
  final _waiters = <Completer<void>>[];

  Future<void> acquire() {
    if (_free > 0) {
      _free--;
      return Future<void>.value();
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    return waiter.future;
  }

  void release() {
    if (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete();
      return;
    }
    _free++;
  }
}

/// Spaces the start of each turn by at least [minGap].
///
/// Concurrent callers queue. [holdFor] pushes the next turn later, which is
/// how a MusicBrainz 503 waits out Retry-After before anything else is sent.
class RequestPacer {
  RequestPacer(this.minGap);

  final Duration minGap;
  DateTime? _nextAllowed;
  Future<void> _chain = Future<void>.value();

  Future<void> waitTurn() {
    final gate = _chain.then((_) async {
      final next = _nextAllowed;
      final now = DateTime.now();
      if (next != null && next.isAfter(now)) {
        await Future<void>.delayed(next.difference(now));
      }
      _nextAllowed = DateTime.now().add(minGap);
    });
    _chain = gate.then<void>((_) {}, onError: (_, _) {});
    return gate;
  }

  /// The next [waitTurn] starts no sooner than [delay] from now.
  ///
  /// A longer gap already reserved by [waitTurn] is left in place.
  void holdFor(Duration delay) {
    if (delay <= Duration.zero) return;
    _chain = _chain.then((_) {
      final until = DateTime.now().add(delay);
      final reserved = _nextAllowed;
      if (reserved == null || until.isAfter(reserved)) {
        _nextAllowed = until;
      }
    });
  }
}
