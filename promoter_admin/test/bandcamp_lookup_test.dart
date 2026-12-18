import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/band_discover_service.dart';
import 'package:promoter_admin/src/services/bandcamp_lookup.dart';

void main() {
  const searchJson = '''
{"auto":{"results":[
  {"type":"b","name":"KNIFEBACK","item_url_root":"https://knifeback.bandcamp.com","location":"Milwaukee, Wisconsin","is_label":false,"tag_names":["Metal","Deathcore"],"img":"https://f4.bcbits.com/img/2692363190_23.jpg"},
  {"type":"t","name":"knifeback","band_name":"Phixel","item_url_root":"https://phixel.bandcamp.com"},
  {"type":"b","name":"KnifeTank","item_url_root":"https://knifetank.bandcamp.com","location":"San Francisco, California","is_label":false,"genre_name":"Soundtrack"}
]}}
''';

  const artistHtml = '''
<meta property="og:title" content="“Confessions”, by KNIFEBACK">
<meta property="og:site_name" content="KNIFEBACK">
<p id="band-name-location">
  <span class="title">KNIFEBACK</span>
  <span class="location secondaryText">Milwaukee, Wisconsin</span>
</p>
<div class="genre">
  See All Results No Matching Results Try A Different Filter Or A New Search Keyword.
</div>
<div class="tralbum-tags">
  <a class="tag" href="https://bandcamp.com/discover/deathcore">deathcore</a>
  <a class="tag" href="https://bandcamp.com/discover/metal">metal</a>
</div>
<script type="application/ld+json">
{"@type":"MusicRecording","name":"“Confessions”"}
</script>
''';

  const musicHtml = '''
<ol>
<li class="music-grid-item">
  <a href="/track/single">
    <p class="title">A Single <span class="art-type">track</span></p>
  </a>
</li>
<li class="music-grid-item">
  <a href="/album/horror">
    <p class="title">Horror <span class="art-type">album</span></p>
  </a>
</li>
</ol>
''';

  test('autocomplete keeps artists and skips tracks', () {
    final hits = parseBandcampAutocomplete(searchJson);
    expect(hits, hasLength(2));
    expect(hits.first.name, 'KNIFEBACK');
    expect(hits.first.url, 'https://knifeback.bandcamp.com');
    expect(hits.first.location, 'Milwaukee, Wisconsin');
    expect(hits.first.genre, 'Deathcore');
    expect(hits.last.name, 'KnifeTank');
    expect(hits.last.genre, isEmpty);
  });

  test('genre keeps the highest style word, not the first tag', () {
    expect(
      bandcampGenreFromTags(['Metal', 'thrash', 'Death Metal', 'Milwaukee']),
      'Death Metal',
    );
    expect(
      bandcampGenreFromTags(['country', 'Tashkent', 'death metal']),
      'Death Metal',
    );
    expect(bandcampGenreFromTags(['metal', 'sludge', 'doom']), 'Doom');
    expect(bandcampGenreFromTags(['metal', 'grindcore']), 'Grindcore');
    expect(bandcampGenreFromTags(['metal', 'stoner']), 'Stoner');
    expect(bandcampGenreFromTags(['hardcore', 'metalcore']), 'Metalcore');
    expect(bandcampGenreFromTags(['hardcore', 'punk']), 'Hardcore');
    expect(bandcampGenreFromTags(['country', 'Tashkent']), isEmpty);
    expect(bandcampGenreFromTags(['Soundtrack']), isEmpty);
  });

  test('track page header is the band, not the song title', () {
    final info = parseBandcampArtistPage(
      artistHtml,
      'https://knifeback.bandcamp.com/track/confessions',
    );
    expect(info.url, 'https://knifeback.bandcamp.com');
    expect(info.name, 'KNIFEBACK');
    expect(info.location, 'Milwaukee, Wisconsin');
    expect(info.genre, 'Deathcore');
    expect(info.officialSite, isEmpty);
    expect(parseBandcampLatestAlbum(musicHtml), 'Horror');
  });

  test('location splits US state and country', () {
    final us = parseBandcampLocation('from San Jose, California');
    expect(us.city, 'San Jose');
    expect(us.state, 'CA');
    expect(us.country, 'United States');
    final no = parseBandcampLocation('Oslo, Norway');
    expect(no.city, 'Oslo');
    expect(no.state, isEmpty);
    expect(no.country, 'Norway');
    final uk = parseBandcampLocation('London, UK');
    expect(uk.city, 'London');
    expect(uk.state, isEmpty);
    expect(uk.country, 'United Kingdom');
    expect(canonicalBandcampArtistUrl('https://daily.bandcamp.com'), isNull);
    expect(
      canonicalBandcampArtistUrl('https://bandcamp.com/search?q=exhumed'),
      isNull,
    );
  });

  test('chooser order is Metal Archives, Bandcamp, then MusicBrainz', () {
    final shown = combineBandDiscoverChoices(
      metalArchives: [
        bandDiscoverChoiceFromMetalArchives(
          hit: const MaBandSearchHit(
            name: 'Exhumed',
            url: 'https://www.metal-archives.com/bands/Exhumed/143',
            country: 'United States',
          ),
          page: const {'city': 'San Jose', 'state': 'CA'},
        ),
      ],
      bandcamp: [
        bandDiscoverChoiceFromBandcamp(
          const BandcampSearchHit(
            name: 'Exhumed',
            url: 'https://exhumed.bandcamp.com',
            location: 'San Jose, California',
            genre: 'Death Metal',
          ),
        ),
        bandDiscoverChoiceFromBandcamp(
          const BandcampSearchHit(
            name: 'Exhumed',
            url: 'https://exhumeduk.bandcamp.com',
            location: 'London, UK',
            genre: 'Grindcore',
          ),
        ),
      ],
      musicBrainz: [
        bandDiscoverChoiceFromMusicBrainz({
          'id': '11111111-1111-1111-1111-111111111111',
          'name': 'Exhumed',
          'country': 'GB',
          'begin-area': {'name': 'London', 'type': 'City'},
        }),
        bandDiscoverChoiceFromMusicBrainz({
          'id': '22222222-2222-2222-2222-222222222222',
          'name': 'Exhumed',
          'country': 'US',
          'begin-area': {'name': 'San Jose', 'type': 'City'},
        }),
      ],
    );
    expect(shown.map((choice) => choice.source), [
      'metal_archives',
      'bandcamp',
    ]);
    expect(shown.first.musicBrainzUrl, contains('22222222'));
    expect(shown.last.bandcampUrl, 'https://exhumeduk.bandcamp.com');
    expect(shown.last.country, 'United Kingdom');
    expect(shown.last.musicBrainzUrl, contains('11111111'));
    expect(
      bandDiscoverChoiceSummary(shown),
      'Metal Archives 1, Bandcamp 1, MusicBrainz 0. Pick the booked band.',
    );
  });
}
