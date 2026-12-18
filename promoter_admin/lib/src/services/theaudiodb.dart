import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:promoter_admin/src/services/platform_http.dart';

final _mbidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

final _apiKeyPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Public test key. A build can replace it with
/// `--dart-define=THEAUDIODB_API_KEY=...`.
const kTheAudioDbTestKey = '123';

/// Free-tier ceiling is about 30 calls a minute. Space starts a little
/// wider than that so a chooser full of MusicBrainz rows stays under it.
const theAudioDbMinGap = Duration(milliseconds: 2100);

String theAudioDbApiKey() {
  const fromEnv = String.fromEnvironment('THEAUDIODB_API_KEY');
  final override = fromEnv.trim();
  if (override.isNotEmpty) return override;
  return kTheAudioDbTestKey;
}

/// Logo URL from a TheAudioDB artist payload, or empty.
///
/// `strArtistLogo` wins. `strArtistClearart` is the transparent fallback.
/// Photos and banners are left for the album-cover path.
String theAudioDbLogoUrl(Map payload) {
  final artists = payload['artists'];
  if (artists is! List || artists.isEmpty) return '';
  final artist = artists.first;
  if (artist is! Map) return '';
  for (final field in const ['strArtistLogo', 'strArtistClearart']) {
    final url = theAudioDbImageUrl((artist[field] ?? '').toString());
    if (url.isNotEmpty) return url;
  }
  return '';
}

/// https image on a TheAudioDB host, or empty.
String theAudioDbImageUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.host.isEmpty) return '';
  if (uri.scheme != 'https' && uri.scheme != 'http') return '';
  final host = uri.host.toLowerCase();
  if (host != 'theaudiodb.com' && !host.endsWith('.theaudiodb.com')) {
    return '';
  }
  return uri.replace(scheme: 'https').toString();
}

/// First artist from a `search.php` payload, or null when the list is empty.
///
/// The free key returns one artist. [logoUrl] is `strArtistLogo`, then
/// `strArtistClearart`, or empty when neither is a TheAudioDB image.
({String name, String logoUrl})? theAudioDbSearchArtist(Map payload) {
  final artists = payload['artists'];
  if (artists is! List || artists.isEmpty) return null;
  final artist = artists.first;
  if (artist is! Map) return null;
  final name = (artist['strArtist'] ?? '').toString().trim();
  if (name.isEmpty) return null;
  return (name: name, logoUrl: theAudioDbLogoUrl({'artists': [artist]}));
}

/// TheAudioDB logo for a MusicBrainz artist id, or by artist name.
///
/// Uses the free test key. A miss, a rate limit, or a transport error
/// returns empty so the caller can keep the album cover. The name search
/// does not check that the returned artist is the band that was asked for.
class TheAudioDb {
  const TheAudioDb._();

  static final _pacer = _CallPacer(theAudioDbMinGap);

  static Future<String> logoUrl(String mbid) async {
    final id = mbid.trim().toLowerCase();
    final key = theAudioDbApiKey();
    if (!_mbidPattern.hasMatch(id) || !_apiKeyPattern.hasMatch(key)) {
      return '';
    }
    final payload = await _getJson(
      Uri.https('www.theaudiodb.com', '/api/v1/json/$key/artist-mb.php', {
        'i': id,
      }),
    );
    if (payload == null) return '';
    return theAudioDbLogoUrl(payload);
  }

  /// `search.php?s=` for [name]. Null when the name is blank or the call fails.
  static Future<({String name, String logoUrl})?> searchArtist(
    String name,
  ) async {
    final query = name.trim();
    final key = theAudioDbApiKey();
    if (query.isEmpty || !_apiKeyPattern.hasMatch(key)) return null;
    final payload = await _getJson(
      Uri.https('www.theaudiodb.com', '/api/v1/json/$key/search.php', {
        's': query,
      }),
    );
    if (payload == null) return null;
    return theAudioDbSearchArtist(payload);
  }

  static Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    try {
      await _pacer.waitTurn();
      final resp = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': kMusicBrainzUserAgent,
            },
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
      final payload = jsonDecode(resp.body);
      if (payload is! Map) return null;
      return Map<String, dynamic>.from(payload);
    } catch (_) {
      return null;
    }
  }
}

class _CallPacer {
  _CallPacer(this.minGap);

  final Duration minGap;
  DateTime? _last;
  Future<void> _chain = Future<void>.value();

  Future<void> waitTurn() {
    final gate = _chain.then((_) async {
      final last = _last;
      if (last != null) {
        final wait = minGap - DateTime.now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
      _last = DateTime.now();
    });
    _chain = gate.then<void>((_) {}, onError: (_, _) {});
    return gate;
  }
}
