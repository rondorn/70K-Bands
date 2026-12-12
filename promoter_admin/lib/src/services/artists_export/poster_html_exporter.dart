import 'dart:convert';
import 'dart:typed_data';

import 'package:promoter_admin/src/services/artists_export/artist_export_entry.dart';
import 'package:promoter_admin/src/services/artists_export/artist_poster.dart';
import 'package:promoter_admin/src/services/artists_export/logo_fetcher.dart';

/// Lineup flyer. Each band is its logo with the name beside it.
/// Logo and name share one scale: large, medium, or normal.
class PosterHtmlExporter {
  const PosterHtmlExporter._();

  static Uint8List build({
    required List<ArtistPosterSection> sections,
    required String festivalName,
    String year = '',
    Uint8List? festivalLogoBytes,
    String festivalLogoMimeType = 'image/png',
  }) {
    final titleYear = year.trim().isEmpty ? '' : ' $year';
    final html = StringBuffer()
      ..writeln('<!doctype html>')
      ..writeln('<html lang="en"><head>')
      ..writeln('<meta charset="utf-8">')
      ..writeln('<meta name="viewport" content="width=device-width">')
      ..writeln('<title>${_escape(festivalName)}$titleYear Lineup</title>')
      ..writeln('<style>${_styles()}</style>')
      ..writeln('</head><body>')
      ..writeln('<main class="lineup">')
      ..writeln('<header class="brand">');

    if (festivalLogoBytes != null) {
      html.writeln(
        '<img class="festival-logo" alt="${_escape(festivalName)}" '
        'src="data:$festivalLogoMimeType;base64,'
        '${base64Encode(festivalLogoBytes)}">',
      );
    } else {
      html.writeln('<h1>${_escape(festivalName)}</h1>');
    }
    if (year.trim().isNotEmpty) {
      html.writeln('<p class="year">${_escape(year.trim())}</p>');
    }
    html.writeln('</header>');

    for (final section in sections) {
      if (section.lines.isEmpty) continue;
      html.writeln('<section class="day">');
      final title = section.title?.trim() ?? '';
      if (title.isNotEmpty) {
        html.writeln('<h2>${_escape(title)}</h2>');
      }
      for (final line in section.lines) {
        final size = switch (line.tier) {
          ArtistPosterTier.headliner => 'headliner',
          ArtistPosterTier.support => 'support',
          ArtistPosterTier.opener => 'opener',
          null => 'single',
        };
        html.writeln('<p class="band $size">${_bandInner(line)}</p>');
      }
      html.writeln('</section>');
    }

    html
      ..writeln('</main>')
      ..writeln('</body></html>');
    return Uint8List.fromList(utf8.encode(html.toString()));
  }

  static String _styles() => '''
:root { color-scheme: dark; }
* { box-sizing: border-box; }
html, body {
  margin: 0;
  background: #050505;
  color: #f4f4f4;
  font-family: "Helvetica Neue", Helvetica, Arial, sans-serif;
}
.lineup {
  max-width: 860px;
  margin: 0 auto;
  padding: 48px 24px 72px;
  text-align: center;
}
.brand { margin-bottom: 36px; }
.festival-logo {
  display: block;
  max-height: 96px;
  max-width: min(420px, 80vw);
  width: auto;
  height: auto;
  margin: 0 auto 12px;
  object-fit: contain;
}
.brand h1, .year, .day h2, .band {
  text-transform: uppercase;
}
.brand h1 {
  margin: 0;
  font-size: 1.6rem;
  letter-spacing: 0.14em;
  font-weight: 700;
}
.year {
  margin: 10px 0 0;
  color: #9a9a9a;
  letter-spacing: 0.22em;
  font-size: 0.95rem;
}
.day { margin: 0 0 42px; }
.day h2 {
  margin: 0 0 18px;
  color: #bdbdbd;
  font-size: 0.95rem;
  font-weight: 700;
  letter-spacing: 0.28em;
}
.band {
  margin: 0;
  line-height: 1.15;
}
.band a { color: inherit; text-decoration: none; }
.band.headliner { --logo: 320px; --name: 32px; --text: 43px; --gap: 20px; margin-top: 1.1rem; }
.band.support { --logo: 240px; --name: 24px; --text: 32px; --gap: 15px; margin-top: 0.75rem; }
.band.opener, .band.single { --logo: 160px; --name: 16px; --text: 22px; --gap: 10px; margin-top: 0.45rem; }
.band-row {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: var(--gap);
  max-width: 100%;
}
.band-logo {
  display: block;
  width: var(--logo);
  height: auto;
  max-width: 100%;
  flex: 0 0 auto;
}
.band-name {
  font-size: var(--name);
  font-weight: 700;
  letter-spacing: 0.06em;
  line-height: 1.05;
  text-align: left;
}
.band-text {
  font-size: var(--text);
  font-weight: 800;
  letter-spacing: 0.04em;
}
@media print {
  html, body { background: #fff; color: #111; }
  .year, .day h2 { color: #333; }
  .band a { color: #111; }
}
''';

  /// Downloads a logo for every line that has an image URL.
  static Future<List<ArtistPosterSection>> withBandLogos(
    List<ArtistPosterSection> sections,
  ) async {
    final pending = <ArtistExportEntry>[];
    for (final section in sections) {
      for (final line in section.lines) {
        if (line.imageUrl.trim().isEmpty) continue;
        pending.add(
          ArtistExportEntry(
            name: line.name,
            imageUrl: line.imageUrl,
            officialUrl: line.officialUrl,
          ),
        );
      }
    }
    if (pending.isEmpty) return sections;
    final fetched = await LogoFetcher.attachBandLogos(pending);
    var index = 0;
    return [
      for (final section in sections)
        ArtistPosterSection(
          title: section.title,
          lines: [
            for (final line in section.lines)
              if (line.imageUrl.trim().isNotEmpty)
                line.copyWith(imageBytes: fetched[index++].imageBytes)
              else
                line,
          ],
        ),
    ];
  }

  static String _bandInner(ArtistPosterLine line) {
    final name = _escape(line.name);
    final bytes = line.imageBytes;
    final url = line.officialUrl.trim();
    if (bytes != null && bytes.isNotEmpty) {
      final mime = logoMimeType(line.imageUrl);
      final img =
          '<img class="band-logo" alt="$name" '
          'src="data:$mime;base64,${base64Encode(bytes)}">';
      final label = '<span class="band-name">$name</span>';
      if (url.isEmpty) {
        return '<span class="band-row">$img$label</span>';
      }
      return '<a class="band-row" href="${_escapeAttr(url)}">$img$label</a>';
    }
    if (url.isEmpty) return '<span class="band-text">$name</span>';
    return '<a class="band-text" href="${_escapeAttr(url)}">$name</a>';
  }

  static String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _escapeAttr(String value) =>
      _escape(value).replaceAll("'", '&#39;');
}
