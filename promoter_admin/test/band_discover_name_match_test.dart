import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/band_discover_service.dart';
import 'package:promoter_admin/src/services/platform_http.dart';
import 'package:promoter_admin/src/services/windows_ma_http.dart';

void main() {
  group('foldBandNameForMatch', () {
    test('folds case and common diacritics including Spanish ñ', () {
      expect(foldBandNameForMatch('  Gürschach '), 'gurschach');
      expect(foldBandNameForMatch('Gurschach'), 'gurschach');
      expect(foldBandNameForMatch('Green Jellÿ'), 'green jelly');
      expect(foldBandNameForMatch('Sólstafir'), 'solstafir');
      expect(foldBandNameForMatch('Señor'), 'senor');
      expect(foldBandNameForMatch('NIÑO'), 'nino');
      // n + combining tilde (NFD)
      expect(foldBandNameForMatch('n\u0303ino'), 'nino');
    });
  });

  group('bandNamesEqualForDiscover', () {
    test('matches same name ignoring case and accents', () {
      expect(bandNamesEqualForDiscover('Exhumed', 'exhumed'), isTrue);
      expect(bandNamesEqualForDiscover('Gürschach', 'Gurschach'), isTrue);
      expect(bandNamesEqualForDiscover('Señor', 'Senor'), isTrue);
      expect(bandNamesEqualForDiscover('El Niño', 'El Nino'), isTrue);
      expect(bandNamesEqualForDiscover('  Vreid ', 'Vreid'), isTrue);
    });

    test('does not fuzzy-match different spelling or spacing', () {
      expect(bandNamesEqualForDiscover('Exhumed', 'Ex humed'), isFalse);
      expect(bandNamesEqualForDiscover('Exhumed', 'Exhumeds'), isFalse);
      expect(bandNamesEqualForDiscover('Exhumed', 'The Exhumed'), isFalse);
      expect(bandNamesEqualForDiscover('Exhumed', 'Exumed'), isFalse);
      expect(bandNamesEqualForDiscover('Señor', 'Senora'), isFalse);
    });
  });

  group('parseMetalArchivesSearchHit', () {
    test('parses name, url, and metadata from an ajax row', () {
      final hit = parseMetalArchivesSearchHit([
        '<a href="https://www.metal-archives.com/bands/Exhumed/143">Exhumed</a>  <!-- 11 -->',
        'Death Metal',
        'United States',
        '1990',
      ]);
      expect(hit, isNotNull);
      expect(hit!.name, 'Exhumed');
      expect(hit.url, 'https://www.metal-archives.com/bands/Exhumed/143');
      expect(hit.genre, 'Death Metal');
      expect(hit.country, 'United States');
      expect(hit.formedYear, '1990');
    });

    test('parses strong-match cells that prefix name with *', () {
      final hit = parseMetalArchivesSearchHit([
        '*<a href="https://www.metal-archives.com/bands/Absolute_Darkness/3540421383">Absolute Darkness</a>',
        'Black Metal',
        'United States',
        '2020',
      ]);
      expect(hit, isNotNull);
      expect(hit!.name, 'Absolute Darkness');
      expect(hit.url, contains('3540421383'));
    });

    test('returns null for malformed rows', () {
      expect(parseMetalArchivesSearchHit(const []), isNull);
      expect(parseMetalArchivesSearchHit(['no link here']), isNull);
    });
  });

  group('parseMetalArchivesSearchResponse', () {
    test('parses valid ajax JSON', () {
      const body = '''
{"aaData":[["<a href=\\"https://www.metal-archives.com/bands/Exhumed/143\\">Exhumed</a>","Death Metal","United States","1990"]]}
''';
      final hits = parseMetalArchivesSearchResponse(body);
      expect(hits, hasLength(1));
      expect(hits.single.name, 'Exhumed');
    });

    test('scrapes HTML when body is not JSON', () {
      const body = '''
<html><body>
*<a href="https://www.metal-archives.com/bands/Absolute_Darkness/3540421383">Absolute Darkness</a>
</body></html>
''';
      final hits = parseMetalArchivesSearchResponse(body);
      expect(hits, hasLength(1));
      expect(hits.single.name, 'Absolute Darkness');
      expect(hits.single.url, contains('3540421383'));
    });

    test('scrapes genre and country from an HTML search table', () {
      const body = '''
<table>
<tr>
<td><a href="https://www.metal-archives.com/bands/Lockjaw/3540502393">Lockjaw</a></td>
<td>Melodic Groove Metal/Metalcore</td>
<td>United States</td>
</tr>
<tr>
<td><a href="https://www.metal-archives.com/bands/Lockjaw/60878">Lockjaw</a></td>
<td>Doom/Power Metal</td>
<td>United States</td>
</tr>
</table>
''';
      final hits = parseMetalArchivesSearchResponse(body);
      expect(hits, hasLength(2));
      expect(hits.first.genre, 'Melodic Groove Metal/Metalcore');
      expect(hits.first.country, 'United States');
      expect(hits.last.genre, 'Doom/Power Metal');
    });

    test('recovers when JSON decode would FormatException', () {
      // Mimics WebView returning markup where a bare * breaks jsonDecode.
      const body = '''
{
  "junk": true
}
*<a href="https://www.metal-archives.com/bands/Absolute_Darkness/3540421383">Absolute Darkness</a>
''';
      // First object has no aaData; HTML scrape should still find the band.
      final hits = parseMetalArchivesSearchResponse(body);
      expect(hits.any((h) => h.name == 'Absolute Darkness'), isTrue);
    });
  });

  group('exact-name filtering', () {
    test('keeps diacritic-equivalent primary names only', () {
      final rows = [
        [
          '<a href="https://www.metal-archives.com/bands/G%C3%BCrschach/3540404850">Gürschach</a>',
          'Heavy Metal',
          'United States',
          '2018',
        ],
        [
          '<a href="https://www.metal-archives.com/bands/Exhumed_Alive/999">Exhumed Alive</a>',
          'Death Metal',
          'Germany',
          '2001',
        ],
      ];
      final hits = rows
          .map(parseMetalArchivesSearchHit)
          .whereType<MaBandSearchHit>()
          .where((h) => bandNamesEqualForDiscover(h.name, 'Gurschach'))
          .toList();
      expect(hits, hasLength(1));
      expect(hits.single.url, contains('3540404850'));
    });
  });

  group('musicBrainzArtistMatchesExactName', () {
    test('matches on Name ignoring case', () {
      expect(
        musicBrainzArtistMatchesExactName({
          'name': 'Vreid',
          'sort-name': 'Vreid',
        }, 'vreid'),
        isTrue,
      );
    });

    test('matches folded Name and Sort Name with special characters', () {
      expect(
        musicBrainzArtistMatchesExactName({
          'name': 'Green Jellÿ',
          'sort-name': 'Green Jelly',
        }, 'Green Jelly'),
        isTrue,
      );
      expect(
        musicBrainzArtistMatchesExactName({
          'name': 'Gürschach',
          'sort-name': 'Gürschach',
        }, 'Gurschach'),
        isTrue,
      );
    });

    test('does not match unrelated names', () {
      expect(
        musicBrainzArtistMatchesExactName({
          'name': 'Green Day',
          'sort-name': 'Green Day',
        }, 'Green Jelly'),
        isFalse,
      );
    });
  });

  group('bandLinkFieldForUrl', () {
    test('sends MusicBrainz URLs to the MusicBrainz field', () {
      expect(
        bandLinkFieldForUrl(
          'https://musicbrainz.org/artist/f291ffa8-891c-46ae-ba5e-fd3c53db56f0',
        ),
        StoredBandLinkField.musicBrainz,
      );
    });

    test('sends Metal Archives URLs to the Metal Archives field', () {
      expect(
        bandLinkFieldForUrl('https://www.metal-archives.com/bands/Exhumed/143'),
        StoredBandLinkField.metalArchives,
      );
    });

    test('defaults other URLs to the Metal Archives field', () {
      expect(
        bandLinkFieldForUrl('https://example.com/band'),
        StoredBandLinkField.metalArchives,
      );
      expect(bandLinkFieldForUrl(''), StoredBandLinkField.metalArchives);
    });
  });

  group('ambiguous pick-list URLs', () {
    test('builds Metal Archives and MusicBrainz search links', () {
      expect(
        metalArchivesSearchUrl('Exhumed'),
        'https://www.metal-archives.com/search?searchString=Exhumed&type=band_name',
      );
      expect(
        musicBrainzSearchUrl('Green Jelly'),
        contains('musicbrainz.org/search'),
      );
      expect(musicBrainzSearchUrl('Green Jelly'), contains('type=artist'));
      expect(musicBrainzSearchUrl('Green Jelly'), contains('Green+Jelly'));
    });
  });

  group('Metal Archives request policy', () {
    test('document fetches use the same agent and headers as other calls', () {
      expect(kMetalArchivesHtmlHeaders['User-Agent'], kMetalArchivesUserAgent);
      expect(kMetalArchivesHtmlHeaders['User-Agent'], '70000tons');
      expect(
        kMetalArchivesHtmlHeaders['Accept'],
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      );
      expect(kMetalArchivesHtmlHeaders['Accept-Language'], 'en-US,en;q=0.9');
      expect(kMetalArchivesHtmlHeaders['Referer'], kMetalArchivesReferer);
      expect(kMetalArchivesReferer, 'https://www.metal-archives.com/');
    });

    test('Windows system request sends that same agent and header set', () {
      final script = WindowsMaHttp.script(
        url: 'https://www.metal-archives.com/bands/Lockjaw/1',
        bodyPath: r'C:\temp\body.txt',
        headerPath: r'C:\temp\headers.txt',
      );
      expect(script, contains("\$req.UserAgent = '70000tons'"));
      expect(
        script,
        contains("\$req.Accept = '${kMetalArchivesHtmlHeaders['Accept']}'"),
      );
      expect(script, contains("\$req.Referer = '$kMetalArchivesReferer'"));
      expect(
        script,
        contains("\$req.Headers.Add('Accept-Language', 'en-US,en;q=0.9')"),
      );
      expect(
        script,
        contains('https://www.metal-archives.com/bands/Lockjaw/1'),
      );
    });
  });

  group('MusicBrainz request policy', () {
    test('does not send a browser user agent', () {
      expect(kMusicBrainzUserAgent.toLowerCase(), isNot(contains('mozilla')));
      expect(kMusicBrainzUserAgent, contains('github.com/rondorn/70K-Bands'));
    });

    test('searches the typed name once when folding only changes case', () {
      expect(musicBrainzSearchQueries('Lockjaw'), ['Lockjaw']);
      expect(musicBrainzSearchQueries('Gürschach'), ['Gürschach', 'gurschach']);
    });

    test('retries MusicBrainz 503 and stops on other statuses', () {
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: '1', attempt: 0),
        const Duration(seconds: 1),
      );
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: '1', attempt: 2),
        isNull,
      );
      expect(
        musicBrainzRetryDelay(statusCode: 404, retryAfter: '1', attempt: 0),
        isNull,
      );
    });
  });

  group('band discover choices', () {
    test('Metal Archives page fields override the search row', () {
      final choice = bandDiscoverChoiceFromMetalArchives(
        hit: const MaBandSearchHit(
          name: 'Lockjaw',
          url: 'https://www.metal-archives.com/bands/Lockjaw/3540502393',
          genre: 'Search Genre',
          country: 'Search Country',
        ),
        page: {
          'bandName': 'Lockjaw',
          'genre': 'Melodic Groove Metal/Metalcore',
          'country': 'United States',
          'city': 'Fort Worth',
          'state': 'TX',
          'imageUrl': '//www.metal-archives.com/images/logo.png',
          'metalArchives':
              'https://www.metal-archives.com/bands/Lockjaw/3540502393',
        },
      );
      expect(choice.sourceLabel, 'Metal Archives');
      expect(choice.city, 'Fort Worth, TX');
      expect(choice.country, 'United States');
      expect(choice.genre, 'Melodic Groove Metal/Metalcore');
      expect(choice.logoUrl, 'https://www.metal-archives.com/images/logo.png');
    });

    test('falls back to the search row when the page did not load', () {
      final choice = bandDiscoverChoiceFromMetalArchives(
        hit: const MaBandSearchHit(
          name: 'Lockjaw',
          url: 'https://www.metal-archives.com/bands/Lockjaw/60878',
          genre: 'Doom/Power Metal',
          country: 'United States',
        ),
      );
      expect(choice.city, isEmpty);
      expect(choice.country, 'United States');
      expect(choice.genre, 'Doom/Power Metal');
      expect(choice.logoUrl, isEmpty);
    });

    test('MusicBrainz industrial Lockjaw uses tags, city, and no country', () {
      final choice = bandDiscoverChoiceFromMusicBrainz({
        'id': '2cd0a0f6-cde2-44eb-8431-b0995460d03c',
        'name': 'Lockjaw',
        'disambiguation': 'industrial goth rock',
        'area': {'name': 'Milwaukee', 'type': 'City'},
        'begin-area': {'name': 'Milwaukee', 'type': 'City'},
        'tags': [
          {'name': 'industrial', 'count': 1},
          {'name': 'gothic rock', 'count': 1},
        ],
      });
      expect(choice.sourceLabel, 'MusicBrainz');
      expect(choice.city, 'Milwaukee');
      expect(choice.country, isEmpty);
      expect(choice.genre, 'Industrial / Gothic Rock');
      expect(
        choice.musicBrainzUrl,
        'https://musicbrainz.org/artist/2cd0a0f6-cde2-44eb-8431-b0995460d03c',
      );
      expect(choice.logoUrl, isEmpty);
    });

    test('MusicBrainz uses disambiguation when there are no tags', () {
      final choice = bandDiscoverChoiceFromMusicBrainz({
        'id': 'a75acf59-b46f-4529-b650-fa862f8f2944',
        'name': 'Lockjaw',
        'disambiguation': 'Metal/hard tock from TX',
        'area': {'name': 'Dallas', 'type': 'City'},
      });
      expect(choice.city, 'Dallas');
      expect(choice.genre, 'Metal/Hard Tock From TX');
    });

    test(
      'drops a MusicBrainz row that points at a listed Metal Archives band',
      () {
        const maUrl = 'https://www.metal-archives.com/bands/Lockjaw/3540502393';
        final shown = combineBandDiscoverChoices(
          metalArchives: [
            bandDiscoverChoiceFromMetalArchives(
              hit: const MaBandSearchHit(
                name: 'Lockjaw',
                url: maUrl,
                genre: 'Melodic Groove Metal/Metalcore',
                country: 'United States',
              ),
            ),
          ],
          musicBrainz: [
            bandDiscoverChoiceFromMusicBrainz({
              'id': 'a75acf59-b46f-4529-b650-fa862f8f2944',
              'name': 'Lockjaw',
            }, metalArchivesUrl: maUrl),
            bandDiscoverChoiceFromMusicBrainz({
              'id': '2cd0a0f6-cde2-44eb-8431-b0995460d03c',
              'name': 'Lockjaw',
              'disambiguation': 'industrial goth rock',
              'tags': [
                {'name': 'industrial', 'count': 1},
              ],
            }),
          ],
        );
        expect(shown, hasLength(2));
        expect(shown.first.source, 'metal_archives');
        expect(shown.last.source, 'musicbrainz');
        expect(shown.last.genre, 'Industrial');
      },
    );

    test(
      'drops the MusicBrainz Exhumed that repeats a Metal Archives city',
      () {
        final shown = combineBandDiscoverChoices(
          metalArchives: [
            bandDiscoverChoiceFromMetalArchives(
              hit: const MaBandSearchHit(
                name: 'Exhumed',
                url: 'https://www.metal-archives.com/bands/Exhumed/143',
                genre: 'Goregrind (early); Death Metal/Grindcore (later)',
                country: 'United States',
              ),
              page: const {'city': 'San Jose', 'state': 'CA'},
            ),
            bandDiscoverChoiceFromMetalArchives(
              hit: const MaBandSearchHit(
                name: 'Exhumed',
                url: 'https://www.metal-archives.com/bands/Exhumed/999',
                genre: 'Death Metal',
                country: 'United States',
              ),
              page: const {'city': 'Easthampton', 'state': 'MA'},
            ),
          ],
          musicBrainz: [
            bandDiscoverChoiceFromMusicBrainz({
              'id': '11111111-1111-1111-1111-111111111111',
              'name': 'Exhumed',
              'country': 'US',
              'begin-area': {'name': 'San Jose', 'type': 'City'},
              'tags': [
                {'name': 'death metal', 'count': 2},
                {'name': 'grindcore', 'count': 1},
              ],
            }),
            bandDiscoverChoiceFromMusicBrainz({
              'id': '22222222-2222-2222-2222-222222222222',
              'name': 'Exhumed',
              'country': 'Costa Rica',
              'begin-area': {'name': 'San José', 'type': 'City'},
              'disambiguation': 'Costa Rican band',
            }),
          ],
        );
        expect(shown, hasLength(3));
        expect(
          shown.where((choice) => choice.source == 'musicbrainz'),
          hasLength(1),
        );
        expect(shown.last.country, 'Costa Rica');
        expect(shown.last.city, 'San José');
      },
    );
  });
}
