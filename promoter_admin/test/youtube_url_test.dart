import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/services/youtube_url.dart';

void main() {
  group('normalizeYoutubeUrlForInstalledIos', () {
    test('adds a query string to channel URLs', () {
      expect(
        normalizeYoutubeUrlForInstalledIos(
          'https://www.youtube.com/user/SireniaOfficial',
        ),
        'https://www.youtube.com/user/SireniaOfficial?hl=en',
      );
      expect(
        normalizeYoutubeUrlForInstalledIos('https://www.youtube.com/@SireniaOfficial'),
        'https://www.youtube.com/@SireniaOfficial?hl=en',
      );
      expect(
        normalizeYoutubeUrlForInstalledIos(
          'https://www.youtube.com/channel/UCxxxxxxxx',
        ),
        'https://www.youtube.com/channel/UCxxxxxxxx?hl=en',
      );
      expect(
        normalizeYoutubeUrlForInstalledIos('https://youtu.be/dQw4w9WgXcQ'),
        'https://youtu.be/dQw4w9WgXcQ?hl=en',
      );
    });

    test('leaves search URLs and blanks unchanged', () {
      const search =
          'https://www.youtube.com/results?search_query=official+music+video+Sirenia';
      expect(normalizeYoutubeUrlForInstalledIos(search), search);
      expect(
        normalizeYoutubeUrlForInstalledIos(
          'https://www.youtube.com/user/SireniaOfficial?hl=en',
        ),
        'https://www.youtube.com/user/SireniaOfficial?hl=en',
      );
      expect(normalizeYoutubeUrlForInstalledIos(''), '');
      expect(normalizeYoutubeUrlForInstalledIos(' '), ' ');
    });
  });

  test('LineupService.toCsv rewrites channel YouTube URLs for installed iOS apps', () {
    final csv = LineupService.toCsv([
      BandRow({
        'bandName': 'Sirenia',
        'officalSite': 'sirenia.example',
        'imageUrl': 'img.example/sirenia.png',
        'youtube': 'https://www.youtube.com/user/SireniaOfficial',
        'metalArchives': '',
        'wikipedia': '',
        'country': 'Norway',
        'genre': 'Gothic Metal',
        'noteworthy': '',
        'priorYears': '',
        'Day': '',
      }),
    ]);

    expect(csv, contains('https://www.youtube.com/user/SireniaOfficial?hl=en'));
    expect(csv, isNot(contains('SireniaOfficial,')));
  });

  test('save CSV rewrite fixes affected YouTube URLs and leaves search URLs alone', () {
    const csv = '''
bandName,officalSite,imageUrl,youtube,metalArchives,wikipedia,country,genre,noteworthy,priorYears,Day
Moonspell,moonspell.com/,img.png,https://www.youtube.com/user/MoonspellYT,ma,wiki,Portugal,Gothic Metal,,2016,
Arch Enemy,archenemy.net/,img.png,https://www.youtube.com/results?search_query=official+music+video+Arch+Enemy,ma,wiki,Sweden,Melodic Death Metal,,2017,
''';

    final fixed = normalizeYoutubeUrlsInLineupCsv(csv);
    expect(fixed, contains('https://www.youtube.com/user/MoonspellYT?hl=en'));
    expect(
      fixed,
      contains(
        'https://www.youtube.com/results?search_query=official+music+video+Arch+Enemy',
      ),
    );
    expect(fixed, isNot(contains('https://www.youtube.com/user/MoonspellYT,')));
  });

  test('unaffected lineup CSV is returned unchanged', () {
    const csv = '''
bandName,officalSite,imageUrl,youtube,metalArchives,wikipedia,country,genre,noteworthy,priorYears,Day
Sirenia,sirenia.no/,img.png,https://www.youtube.com/user/SireniaOfficial?hl=en,ma,wiki,Norway,Symphonic Gothic Metal,,2023,
''';
    expect(normalizeYoutubeUrlsInLineupCsv(csv), csv);
  });
}
