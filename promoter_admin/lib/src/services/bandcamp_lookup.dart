import 'dart:convert';

import 'package:promoter_admin/src/services/location_parse.dart';

/// One band row from Bandcamp's public band search page.
class BandcampSearchHit {
  const BandcampSearchHit({
    required this.name,
    required this.url,
    this.location = '',
    this.genre = '',
    this.imageUrl = '',
  });

  final String name;

  /// Artist root, such as `https://exhumed.bandcamp.com`.
  final String url;
  final String location;
  final String genre;
  final String imageUrl;
}

/// Fields read from an artist page and its music page.
class BandcampArtistInfo {
  const BandcampArtistInfo({
    required this.name,
    required this.url,
    this.imageUrl = '',
    this.location = '',
    this.genre = '',
    this.officialSite = '',
    this.latestAlbum = '',
  });

  final String name;
  final String url;
  final String imageUrl;
  final String location;
  final String genre;

  /// A non-Bandcamp website when the page lists one.
  final String officialSite;
  final String latestAlbum;

  BandcampArtistInfo copyWith({String? latestAlbum}) {
    return BandcampArtistInfo(
      name: name,
      url: url,
      imageUrl: imageUrl,
      location: location,
      genre: genre,
      officialSite: officialSite,
      latestAlbum: latestAlbum ?? this.latestAlbum,
    );
  }
}

/// Artist root for a `*.bandcamp.com` URL, or null when [raw] is not one.
///
/// Album and track paths collapse to the artist host. `bandcamp.com` itself
/// (search, daily) is not an artist.
String? canonicalBandcampArtistUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  if (host == 'bandcamp.com' || host == 'www.bandcamp.com') return null;
  if (host == 'daily.bandcamp.com') return null;
  if (!host.endsWith('.bandcamp.com')) return null;
  return 'https://$host';
}

/// Artist rows from Bandcamp's autocomplete JSON (`type` `b`).
///
/// Tracks and albums in the same response are ignored. The HTML search page
/// is a browser check and does not contain these rows.
List<BandcampSearchHit> parseBandcampAutocomplete(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! Map) return const [];
  final auto = decoded['auto'];
  final results = auto is Map ? auto['results'] : null;
  if (results is! List) return const [];
  final hits = <BandcampSearchHit>[];
  final seen = <String>{};
  for (final raw in results) {
    if (raw is! Map) continue;
    if (raw['type']?.toString() != 'b') continue;
    if (raw['is_label'] == true) continue;
    final name = (raw['name'] ?? '').toString().trim();
    final url = (raw['item_url_root'] ?? '').toString().trim();
    if (name.isEmpty || !_isHttpUrl(url) || !seen.add(url)) continue;
    hits.add(
      BandcampSearchHit(
        name: name,
        url: url,
        location: (raw['location'] ?? '').toString().trim(),
        genre: _autocompleteGenre(raw),
        imageUrl: (raw['img'] ?? '').toString().trim(),
      ),
    );
  }
  return hits;
}

String _autocompleteGenre(Map raw) {
  final tags = raw['tag_names'];
  final names = tags is List
      ? [
          for (final tag in tags)
            if (tag.toString().trim().isNotEmpty) tag.toString().trim(),
        ]
      : const <String>[];
  final fromTags = bandcampGenreFromTags(names);
  if (fromTags.isNotEmpty) return fromTags;
  return bandcampGenreFromTags([(raw['genre_name'] ?? '').toString()]);
}

bool _isHttpUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return false;
  return uri.scheme == 'http' || uri.scheme == 'https';
}

/// Name, picture, location, tags, and website from an artist page.
BandcampArtistInfo parseBandcampArtistPage(String html, String pageUrl) {
  final url = canonicalBandcampArtistUrl(pageUrl) ?? pageUrl.trim();
  final fromJson = _musicGroup(html);
  final name = _firstNonEmpty([
    _headerBandName(html),
    fromJson?.name ?? '',
    _metaContent(html, 'og:site_name'),
  ]);
  final location = _firstNonEmpty([
    fromJson?.location ?? '',
    _locationText(html),
  ]);
  final image = _firstNonEmpty([
    fromJson?.imageUrl ?? '',
    _metaContent(html, 'og:image'),
    _imageUrl(html),
  ]);
  final genre = bandcampGenreFromTags(_bandcampTagTexts(html));
  final official = _officialSite([
    ...?fromJson?.links,
    ..._bandLinkHrefs(html),
  ], url);
  return BandcampArtistInfo(
    name: name,
    url: url,
    imageUrl: image,
    location: location,
    genre: genre,
    officialSite: official,
  );
}

/// Newest album title on a `/music` page. Empty when the grid has none.
String parseBandcampLatestAlbum(String html) {
  final items = RegExp(
    r'<li\b[^>]*class="[^"]*\bmusic-grid-item\b[^"]*"[^>]*>([\s\S]*?)</li>',
    caseSensitive: false,
  ).allMatches(html);
  String? firstTitle;
  for (final item in items) {
    final block = item.group(1)!;
    final title = _albumTitle(block);
    if (title.isEmpty) continue;
    firstTitle ??= title;
    final kind = _textOf(
      block,
      r'class="[^"]*\bart-type\b[^"]*"',
    ).toLowerCase();
    final href = RegExp(
      r'href="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(block)?.group(1)?.toLowerCase();
    final isAlbum =
        kind.contains('album') || (href != null && href.contains('/album/'));
    if (isAlbum && !kind.contains('track')) return title;
  }
  return firstTitle ?? '';
}

/// "San Jose, California" becomes city, state code, and United States.
/// "Oslo, Norway" becomes city and country. A lone place stays a country.
({String city, String state, String country}) parseBandcampLocation(
  String raw,
) {
  var text = raw.trim();
  text = text.replaceFirst(RegExp(r'^from\s+', caseSensitive: false), '');
  if (text.isEmpty) return (city: '', state: '', country: '');
  final parts = text
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return (city: '', state: '', country: '');
  if (parts.length == 1) {
    final state = stateNameToCode(parts[0]);
    if (state.isNotEmpty && parts[0].trim().length > 2) {
      return (city: '', state: state, country: 'United States');
    }
    return (city: '', state: '', country: _countryName(parts[0]));
  }
  final city = parts.first;
  final region = parts.last;
  final country = _knownCountry(region);
  if (country != null) return (city: city, state: '', country: country);
  final state = stateNameToCode(region);
  if (state.isNotEmpty) {
    return (city: city, state: state, country: 'United States');
  }
  return (city: city, state: '', country: region.trim());
}

/// Style words, highest priority first. The first matching tag is kept whole.
///
/// Grind, sludge, and stoner sit ahead of Metal because those tags often
/// omit the word "metal", and a leading department tag would otherwise win.
/// Hardcore sits after Metal so "metalcore" stays ahead of a bare "hardcore".
const List<String> bandcampGenreKeywords = [
  'death',
  'thrash',
  'doom',
  'black',
  'grind',
  'sludge',
  'stoner',
  'metal',
  'hardcore',
  'pop',
  'punk',
  'rock',
  'experimental',
  'fusion',
];

/// First tag that contains the highest-priority style word. Empty when none do.
String bandcampGenreFromTags(Iterable<String> tags) {
  final names = [
    for (final tag in tags)
      if (tag.trim().isNotEmpty) tag.trim(),
  ];
  for (final keyword in bandcampGenreKeywords) {
    for (final tag in names) {
      if (tag.toLowerCase().contains(keyword)) return formatBandcampGenre(tag);
    }
  }
  return '';
}

/// Tag line into the same "A / B" shape Discover stores for other sources.
String formatBandcampGenre(String raw) {
  final stripped = raw
      .replaceFirst(RegExp(r'^(tags|genre)\s*:\s*', caseSensitive: false), '')
      .trim();
  if (stripped.isEmpty) return '';
  final parts = stripped
      .split(RegExp(r'\s*[,/]\s*'))
      .map(_titleCase)
      .where((part) => part.isNotEmpty)
      .take(3);
  return parts.join(' / ');
}

class _MusicGroup {
  const _MusicGroup({
    this.name = '',
    this.imageUrl = '',
    this.location = '',
    this.genre = '',
    this.links = const [],
  });

  final String name;
  final String imageUrl;
  final String location;
  final String genre;
  final List<String> links;
}

_MusicGroup? _musicGroup(String html) {
  final scripts = RegExp(
    r'<script\b[^>]*type="application/ld\+json"[^>]*>([\s\S]*?)</script>',
    caseSensitive: false,
  );
  for (final script in scripts.allMatches(html)) {
    final body = script.group(1)!.trim();
    if (body.isEmpty) continue;
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      continue;
    }
    final found = _findMusicGroup(decoded);
    if (found != null) return found;
  }
  return null;
}

_MusicGroup? _findMusicGroup(dynamic node) {
  if (node is List) {
    for (final item in node) {
      final found = _findMusicGroup(item);
      if (found != null) return found;
    }
    return null;
  }
  if (node is! Map) return null;
  final type = node['@type'];
  final types = type is List
      ? type.map((t) => t.toString())
      : [type.toString()];
  if (types.any((t) => t.toLowerCase() == 'musicgroup')) {
    return _MusicGroup(
      name: (node['name'] ?? '').toString().trim(),
      imageUrl: _jsonImage(node['image']),
      location: _jsonPlace(node['foundingLocation']),
      genre: _jsonGenre(node['genre']),
      links: _jsonLinks(node['sameAs']),
    );
  }
  for (final value in node.values) {
    final found = _findMusicGroup(value);
    if (found != null) return found;
  }
  return null;
}

String _jsonImage(dynamic image) {
  if (image is String) return image.trim();
  if (image is Map) return (image['url'] ?? '').toString().trim();
  if (image is List && image.isNotEmpty) return _jsonImage(image.first);
  return '';
}

String _jsonPlace(dynamic place) {
  if (place is String) return place.trim();
  if (place is Map) return (place['name'] ?? '').toString().trim();
  return '';
}

String _jsonGenre(dynamic genre) {
  if (genre is String) return genre.trim();
  if (genre is List) {
    return genre
        .map((item) => item.toString().trim())
        .where((s) => s.isNotEmpty)
        .join(', ');
  }
  return '';
}

List<String> _jsonLinks(dynamic sameAs) {
  if (sameAs is String) return [sameAs.trim()];
  if (sameAs is List) {
    return [
      for (final item in sameAs) item.toString().trim(),
    ].where((item) => item.isNotEmpty).toList();
  }
  return const [];
}

String _officialSite(List<String> links, String artistUrl) {
  for (final link in links) {
    final uri = Uri.tryParse(link.trim());
    if (uri == null || uri.host.isEmpty) continue;
    if (uri.scheme != 'http' && uri.scheme != 'https') continue;
    final host = uri.host.toLowerCase();
    if (host == 'bandcamp.com' || host.endsWith('.bandcamp.com')) continue;
    if (_skippedOfficialHosts.any(host.endsWith)) continue;
    if (link.trim() == artistUrl) continue;
    return link.trim();
  }
  return '';
}

const _skippedOfficialHosts = [
  'facebook.com',
  'instagram.com',
  'twitter.com',
  'x.com',
  'youtube.com',
  'youtu.be',
  'spotify.com',
  'music.apple.com',
  'wikipedia.org',
  'metal-archives.com',
];

List<String> _bandLinkHrefs(String html) {
  final section = RegExp(
    r'id="band-links"[\s\S]*?</ol>',
    caseSensitive: false,
  ).firstMatch(html);
  final source = section?.group(0) ?? '';
  if (source.isEmpty) return const [];
  return [
    for (final match in RegExp(
      r'href="(https?://[^"]+)"',
      caseSensitive: false,
    ).allMatches(source))
      match.group(1)!.trim(),
  ];
}

/// The name in the page header. A featured track's og:title is the song.
String _headerBandName(String html) {
  final header = RegExp(
    r'id="band-name-location"[\s\S]{0,600}',
    caseSensitive: false,
  ).firstMatch(html);
  if (header == null) return '';
  final title = RegExp(
    r'class="[^"]*\btitle\b[^"]*"[^>]*>([\s\S]*?)</span>',
    caseSensitive: false,
  ).firstMatch(header.group(0)!);
  if (title == null) return '';
  return _text(title.group(1)!);
}

String _locationText(String html) {
  final byId = _textOf(html, r'id="band-name-location"');
  if (byId.isNotEmpty && !_looksLikeBandNameOnly(byId)) return byId;
  final secondary = RegExp(
    r'class="[^"]*\blocation\b[^"]*"[^>]*>([\s\S]*?)</',
    caseSensitive: false,
  ).firstMatch(html);
  if (secondary == null) return '';
  return _text(secondary.group(1)!);
}

bool _looksLikeBandNameOnly(String value) => !value.contains(',');

String _albumTitle(String block) {
  final title = RegExp(
    r'class="[^"]*\btitle\b[^"]*"[^>]*>([\s\S]*?)</p>',
    caseSensitive: false,
  ).firstMatch(block);
  if (title == null) return '';
  final withoutType = title
      .group(1)!
      .replaceAll(RegExp(r'<span\b[\s\S]*?</span>', caseSensitive: false), ' ');
  return _text(withoutType);
}

List<String> _bandcampTagTexts(String html) {
  final section = RegExp(
    r'class="[^"]*\btralbum-tags\b[^"]*"[\s\S]*',
    caseSensitive: false,
  ).firstMatch(html);
  final source = section?.group(0) ?? html;
  return [
    for (final match in RegExp(
      r'<a\b[^>]*class="[^"]*\btag\b[^"]*"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    ).allMatches(source))
      _text(match.group(1)!),
  ];
}

String _textOf(String html, String attrPattern) {
  final match = RegExp(
    '$attrPattern[^>]*>([\\s\\S]*?)</',
    caseSensitive: false,
  ).firstMatch(html);
  if (match == null) return '';
  return _text(match.group(1)!);
}

String _metaContent(String html, String property) {
  final match = RegExp(
    '<meta\\b[^>]*(?:property|name)="${RegExp.escape(property)}"[^>]*>',
    caseSensitive: false,
  ).firstMatch(html);
  if (match == null) return '';
  final content = RegExp(
    r'content="([^"]*)"',
    caseSensitive: false,
  ).firstMatch(match.group(0)!);
  return _decode(content?.group(1) ?? '').trim();
}

String _imageUrl(String html) {
  final match = RegExp(
    r'<img\b[^>]*src="(https?://[^"]+)"',
    caseSensitive: false,
  ).firstMatch(html);
  return match?.group(1)?.trim() ?? '';
}

String _text(String html) {
  return _decode(
    html.replaceAll(RegExp(r'<[^>]+>'), ' '),
  ).replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _decode(String value) {
  return value
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ');
}

String _titleCase(String value) {
  return value
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .map((word) {
        if (word.length <= 3 && word == word.toUpperCase()) return word;
        return word[0].toUpperCase() + word.substring(1).toLowerCase();
      })
      .join(' ');
}

String? _knownCountry(String value) {
  switch (value.trim().toLowerCase()) {
    case 'us':
    case 'usa':
    case 'u.s.':
    case 'u.s.a.':
    case 'united states':
      return 'United States';
    case 'uk':
    case 'u.k.':
    case 'united kingdom':
    case 'england':
    case 'scotland':
    case 'wales':
      return 'United Kingdom';
    default:
      return null;
  }
}

String _countryName(String value) => _knownCountry(value) ?? value.trim();

String _firstNonEmpty(List<String> values) {
  for (final value in values) {
    if (value.trim().isNotEmpty) return value.trim();
  }
  return '';
}
