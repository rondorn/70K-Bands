import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/theaudiodb.dart';

void main() {
  test('logo prefers the artist logo, then clearart', () {
    expect(
      theAudioDbLogoUrl({
        'artists': [
          {
            'strArtistLogo':
                'https://r2.theaudiodb.com/images/media/artist/logo/band.png',
            'strArtistClearart':
                'https://r2.theaudiodb.com/images/media/artist/clearart/band.png',
            'strArtistThumb':
                'https://r2.theaudiodb.com/images/media/artist/thumb/band.jpg',
          },
        ],
      }),
      'https://r2.theaudiodb.com/images/media/artist/logo/band.png',
    );
    expect(
      theAudioDbLogoUrl({
        'artists': [
          {
            'strArtistLogo': '',
            'strArtistClearart':
                'http://r2.theaudiodb.com/images/media/artist/clearart/band.png',
          },
        ],
      }),
      'https://r2.theaudiodb.com/images/media/artist/clearart/band.png',
    );
  });

  test('a miss or a foreign image yields no logo', () {
    expect(theAudioDbLogoUrl({'artists': null}), isEmpty);
    expect(theAudioDbLogoUrl({'artists': []}), isEmpty);
    expect(
      theAudioDbLogoUrl({
        'artists': [
          {'strArtistLogo': 'https://evil.example/logo.png'},
        ],
      }),
      isEmpty,
    );
  });

  test('a non-uuid does not call TheAudioDB', () async {
    expect(await TheAudioDb.logoUrl(''), isEmpty);
    expect(await TheAudioDb.logoUrl('not-an-id'), isEmpty);
  });

  test('name search reads the first artist logo', () {
    expect(
      theAudioDbSearchArtist({
        'artists': [
          {
            'strArtist': 'Green Jelly',
            'strArtistLogo':
                'https://www.theaudiodb.com/images/media/artist/logo/green.png',
            'strArtistThumb':
                'https://www.theaudiodb.com/images/media/artist/thumb/green.jpg',
          },
        ],
      }),
      (
        name: 'Green Jelly',
        logoUrl:
            'https://www.theaudiodb.com/images/media/artist/logo/green.png',
      ),
    );
    expect(theAudioDbSearchArtist({'artists': null}), isNull);
    expect(
      theAudioDbSearchArtist({
        'artists': [
          {'strArtist': 'Green Jelly', 'strArtistLogo': ''},
        ],
      })?.logoUrl,
      isEmpty,
    );
  });

  test('a blank name does not call TheAudioDB', () async {
    expect(await TheAudioDb.searchArtist(''), isNull);
    expect(await TheAudioDb.searchArtist('   '), isNull);
  });
}
