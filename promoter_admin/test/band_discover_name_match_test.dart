import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/band_discover_service.dart';
import 'package:promoter_admin/src/services/platform_http.dart';
import 'package:promoter_admin/src/services/windows_ma_http.dart';
import 'package:promoter_admin/src/services/windows_system_http.dart';

void main() {
  group('discoverBandNameCase', () {
    test('capitalizes the first letter of each word and lowercases the rest', () {
      expect(discoverBandNameCase('ABSOLUTE DARKNESS'), 'Absolute Darkness');
      expect(discoverBandNameCase('absolute darkness'), 'Absolute Darkness');
      expect(discoverBandNameCase('Absolute Darkness'), 'Absolute Darkness');
      expect(discoverBandNameCase('  CANNIBAL   CORPSE '), 'Cannibal   Corpse');
      expect(discoverBandNameCase('MOTÖRHEAD'), 'Motörhead');
      expect(discoverBandNameCase('(HED) PE'), '(Hed) Pe');
    });
  });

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
      expect(bandNamesEqualForDiscover('Satan', 'SATAN!'), isTrue);
      expect(bandNamesEqualForDiscover('Satan', 'Satan.'), isTrue);
      expect(bandNamesEqualForDiscover('Satàn', 'Satan'), isTrue);
      expect(bandNamesEqualForDiscover('A\u0303', 'A'), isTrue);
      expect(bandNamesEqualForDiscover('A.C./D.C.', 'ACDC'), isTrue);
    });

    test('does not fuzzy-match different spelling or spacing', () {
      expect(bandNamesEqualForDiscover('Exhumed', 'Ex humed'), isFalse);
      expect(bandNamesEqualForDiscover('Exhumed', 'Exhumeds'), isFalse);
      expect(bandNamesEqualForDiscover('Exhumed', 'The Exhumed'), isFalse);
      expect(bandNamesEqualForDiscover('Exhumed', 'Exumed'), isFalse);
      expect(bandNamesEqualForDiscover('Señor', 'Senora'), isFalse);
      expect(bandNamesEqualForDiscover("Satan's Hallow", 'Satan'), isFalse);
      expect(bandNamesEqualForDiscover('Satane', 'Satan'), isFalse);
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
      expect(musicBrainzSearchQueries('SATAN!'), ['SATAN!', 'satan']);
    });

    test('retries MusicBrainz 503 and stops on other statuses', () {
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: '1', attempt: 0),
        const Duration(seconds: 1),
      );
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: '12', attempt: 0),
        const Duration(seconds: 12),
      );
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: '90', attempt: 0),
        const Duration(seconds: 15),
      );
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: null, attempt: 0),
        const Duration(seconds: 5),
      );
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: null, attempt: 1),
        const Duration(seconds: 10),
      );
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: null, attempt: 2),
        isNull,
      );
      expect(
        musicBrainzRetryDelay(statusCode: 502, retryAfter: null, attempt: 0),
        const Duration(seconds: 5),
      );
      expect(
        musicBrainzRetryDelay(statusCode: 503, retryAfter: '1', attempt: 3),
        isNull,
      );
      expect(
        musicBrainzRetryDelay(statusCode: 404, retryAfter: '1', attempt: 0),
        isNull,
      );
      expect(
        musicBrainzRetryDelay(
          statusCode: 503,
          retryAfter: '1',
          attempt: 0,
          maxAttempts: 1,
        ),
        isNull,
      );
      expect(
        musicBrainzRetryDelay(
          statusCode: 503,
          retryAfter: '1',
          attempt: 0,
          maxAttempts: 2,
        ),
        const Duration(seconds: 1),
      );
      expect(
        musicBrainzRetryDelay(
          statusCode: 503,
          retryAfter: '1',
          attempt: 1,
          maxAttempts: 2,
        ),
        isNull,
      );
    });

    test('album browse asks for ten albums and prefers the newest studio', () {
      const artistId = 'ee2c4239-6a04-492a-a157-1382837962db';
      final albums = musicBrainzAlbumBrowsePath(artistId);
      final other = musicBrainzOtherReleaseBrowsePath(artistId);
      expect(albums, startsWith('/release-group?'));
      expect(albums, contains('artist=$artistId'));
      expect(albums, contains('type=album'));
      expect(albums, contains('limit=10'));
      expect(albums, isNot(contains('inc=release-groups')));
      expect(other, contains('limit=10'));
      expect(other, isNot(contains('type=album')));
      expect(
        previewReleaseGroupIds({
          'release-groups': [
            {
              'id': 'dirt',
              'primary-type': 'Album',
              'first-release-date': '2013-11-01',
            },
            {
              'id': 'sound',
              'primary-type': 'Album',
              'first-release-date': '2013-04-02',
            },
            {
              'id': 'white',
              'primary-type': 'Album',
              'first-release-date': '2018-02-01',
            },
            {
              'id': 'live',
              'primary-type': 'Album',
              'first-release-date': '2020-01-01',
              'secondary-types': ['Live'],
            },
            {
              'id': 'single',
              'primary-type': 'Single',
              'first-release-date': '2024-01-01',
            },
          ],
        }),
        ['white', 'dirt', 'sound'],
      );
      expect(
        previewReleaseGroupIds({
          'release-groups': [
            {
              'id': 'ep',
              'primary-type': 'EP',
              'first-release-date': '2019-01-01',
            },
            {
              'id': 'newer-single',
              'primary-type': 'Single',
              'first-release-date': '2021-05-01',
            },
          ],
        }),
        ['newer-single', 'ep'],
      );
      expect(previewReleaseGroupIds({'release-groups': []}), isEmpty);
    });

    test('cover update replaces only the matching MusicBrainz row', () {
      const ma = BandDiscoverChoice(
        name: 'Satan',
        source: 'metal_archives',
        metalArchivesUrl: 'https://www.metal-archives.com/bands/Satan/774',
      );
      const mb = BandDiscoverChoice(
        name: 'Satan',
        source: 'musicbrainz',
        musicBrainzUrl:
            'https://musicbrainz.org/artist/ee2c4239-6a04-492a-a157-1382837962db',
      );
      final updated = mb.copyWith(
        logoUrl: 'https://coverartarchive.org/release-group/abc/front-250',
      );
      final original = [ma, mb];
      final next = applyDiscoverCoverUpdate(original, updated);
      expect(next[0], same(ma));
      expect(next[1].logoUrl, contains('front-250'));
      expect(
        identical(applyDiscoverCoverUpdate(original, ma), original),
        isTrue,
      );
      final added = applyDiscoverCoverUpdate(const [ma], mb);
      expect(added, hasLength(2));
      expect(added.last.musicBrainzUrl, mb.musicBrainzUrl);
      const bandcamp = BandDiscoverChoice(
        name: 'Satan',
        source: 'bandcamp',
        city: 'Newcastle upon Tyne',
        country: 'United Kingdom',
        logoUrl: 'https://f4.bcbits.com/img/album.jpg',
        bandcampUrl: 'https://satanuk.bandcamp.com',
      );
      const newcastleMb = BandDiscoverChoice(
        name: 'Satan',
        source: 'musicbrainz',
        city: 'Newcastle upon Tyne',
        country: 'United Kingdom',
        musicBrainzUrl:
            'https://musicbrainz.org/artist/ee2c4239-6a04-492a-a157-1382837962db',
      );
      final linked = applyDiscoverCoverUpdate([bandcamp], newcastleMb);
      expect(linked, hasLength(1));
      expect(linked.single.source, 'bandcamp');
      expect(linked.single.musicBrainzUrl, newcastleMb.musicBrainzUrl);
      expect(linked.single.logoUrl, contains('album.jpg'));
      expect(
        preferredBandcampLogo(
          'https://www.theaudiodb.com/images/logo.png',
          bandcamp.logoUrl,
        ),
        'https://www.theaudiodb.com/images/logo.png',
      );
      expect(
        preferredBandcampLogo('', bandcamp.logoUrl),
        bandcamp.logoUrl,
      );
      expect(
        bandcampLogoFromAudioDbSearch(
          bandName: 'GREEN JELLY',
          returnedName: 'Green Jelly',
          logoUrl: 'https://www.theaudiodb.com/images/media/artist/logo/g.png',
        ),
        contains('logo/g.png'),
      );
      expect(
        bandcampLogoFromAudioDbSearch(
          bandName: 'Satan',
          returnedName: "Satan's Hallow",
          logoUrl: 'https://www.theaudiodb.com/images/media/artist/logo/s.png',
        ),
        isEmpty,
      );
      expect(
        bandcampLogoFromAudioDbSearch(
          bandName: 'Green Jelly',
          returnedName: 'Green Jelly',
          logoUrl: '',
        ),
        isEmpty,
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
        expect(
          shown.first.musicBrainzUrl,
          contains('a75acf59-b46f-4529-b650-fa862f8f2944'),
        );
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
          shown.first.musicBrainzUrl,
          contains('11111111-1111-1111-1111-111111111111'),
        );
        expect(shown[1].musicBrainzUrl, isEmpty);
        expect(
          shown.where((choice) => choice.source == 'musicbrainz'),
          hasLength(1),
        );
        expect(shown.last.country, 'Costa Rica');
        expect(shown.last.city, 'San José');
      },
    );
  });

  group('coverArtFrontUrl', () {
    const payload = {
      'images': [
        {'front': false, 'image': 'https://coverartarchive.org/back.jpg'},
        {
          'front': true,
          'image': 'https://coverartarchive.org/front.jpg',
          'thumbnails': {
            '250': 'https://coverartarchive.org/front-250.jpg',
            'large': 'https://coverartarchive.org/front-large.jpg',
          },
        },
      ],
    };

    test('chooser preview uses the small front thumbnail', () {
      expect(
        coverArtFrontUrl(payload, preview: true),
        'https://coverartarchive.org/front-250.jpg',
      );
    });

    test('stored image uses the full front cover', () {
      expect(
        coverArtFrontUrl(payload),
        'https://coverartarchive.org/front.jpg',
      );
    });

    test('Windows cover request uses the system stack, not Metal Archives', () {
      expect(
        isCoverArtHost('https://coverartarchive.org/release-group/abc'),
        isTrue,
      );
      expect(isCoverArtHost('https://ia801.archive.org/front-250.jpg'), isTrue);
      expect(
        isCoverArtHost('https://www.metal-archives.com/images/logo.png'),
        isFalse,
      );
      final script = WindowsSystemHttp.script(
        url: 'https://coverartarchive.org/release-group/abc',
        bodyPath: r'C:\temp\body.bin',
        headerPath: r'C:\temp\headers.txt',
        userAgent: kSafariUserAgent,
        accept: 'application/json',
        binary: false,
      );
      expect(script, contains('https://coverartarchive.org/release-group/abc'));
      expect(script, contains(kSafariUserAgent));
      expect(script, contains('AllowAutoRedirect = \$true'));
      expect(script, isNot(contains('70000tons')));
      expect(script, isNot(contains('metal-archives.com')));
    });
  });

  group('discover lookup concurrency', () {
    test('runs at most three lookups at once and keeps order', () async {
      var inFlight = 0;
      var maxInFlight = 0;
      final values = await mapWithConcurrency(
        List<int>.generate(7, (index) => index),
        (n) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          inFlight--;
          return n;
        },
      );
      expect(maxInFlight, kDiscoverLookupConcurrency);
      expect(values, [0, 1, 2, 3, 4, 5, 6]);
    });

    test('two lists share one cap of three', () async {
      var inFlight = 0;
      var maxInFlight = 0;
      final slots = AsyncSlots(kDiscoverLookupConcurrency);
      Future<int> work(int n) async {
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 40));
        inFlight--;
        return n;
      }

      final both = await Future.wait([
        mapWithConcurrency([1, 2, 3, 4], work, slots: slots),
        mapWithConcurrency([5, 6, 7, 8], work, slots: slots),
      ]);
      expect(maxInFlight, lessThanOrEqualTo(kDiscoverLookupConcurrency));
      expect(maxInFlight, greaterThan(1));
      expect(both[0], [1, 2, 3, 4]);
      expect(both[1], [5, 6, 7, 8]);
    });

    test('MusicBrainz calls stay spaced when several run together', () async {
      final pacer = RequestPacer(const Duration(milliseconds: 40));
      final started = DateTime.now();
      await Future.wait([pacer.waitTurn(), pacer.waitTurn(), pacer.waitTurn()]);
      final elapsed = DateTime.now().difference(started);
      expect(elapsed.inMilliseconds, greaterThanOrEqualTo(70));
    });

    test('a MusicBrainz 503 holds the next call for Retry-After', () async {
      final pacer = RequestPacer(const Duration(milliseconds: 20));
      await pacer.waitTurn();
      pacer.holdFor(const Duration(milliseconds: 80));
      final started = DateTime.now();
      await pacer.waitTurn();
      expect(
        DateTime.now().difference(started).inMilliseconds,
        greaterThanOrEqualTo(70),
      );
    });
  });
}
