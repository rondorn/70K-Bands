import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/band_discover_service.dart';
import 'package:promoter_admin/src/widgets/band_discover_choice_dialog.dart';

void main() {
  testWidgets('chooser lists logo, city, country, and genre from both sites', (
    tester,
  ) async {
    BandDiscoverChoice? picked;
    const industrial = BandDiscoverChoice(
      name: 'Lockjaw',
      source: 'musicbrainz',
      city: 'Milwaukee',
      genre: 'Industrial / Gothic Rock',
      musicBrainzUrl:
          'https://musicbrainz.org/artist/2cd0a0f6-cde2-44eb-8431-b0995460d03c',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  picked = await showBandDiscoverChoiceDialog(
                    context: context,
                    bandName: 'Lockjaw',
                    choices: const [
                      BandDiscoverChoice(
                        name: 'Lockjaw',
                        source: 'metal_archives',
                        city: 'Fort Worth, TX',
                        country: 'United States',
                        genre: 'Melodic Groove Metal/Metalcore',
                        metalArchivesUrl:
                            'https://www.metal-archives.com/bands/Lockjaw/3540502393',
                      ),
                      industrial,
                    ],
                    warning: 'MusicBrainz search failed.',
                  );
                },
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Which Lockjaw?'), findsOneWidget);
    expect(find.text('MusicBrainz search failed.'), findsOneWidget);
    expect(
      find.text(
        'Metal Archives 1, Bandcamp 0, MusicBrainz 1. Pick the booked band.',
      ),
      findsOneWidget,
    );
    expect(find.text('No logo'), findsNWidgets(2));
    expect(find.textContaining('Fort Worth, TX'), findsOneWidget);
    expect(find.textContaining('United States'), findsOneWidget);
    expect(
      find.textContaining('Melodic Groove Metal/Metalcore'),
      findsOneWidget,
    );
    expect(find.textContaining('Milwaukee'), findsOneWidget);
    expect(find.textContaining('Unknown'), findsOneWidget);
    expect(find.textContaining('Industrial / Gothic Rock'), findsOneWidget);
    expect(find.text('None of the above'), findsOneWidget);

    await tester.tap(find.textContaining('Industrial / Gothic Rock'));
    await tester.pumpAndSettle();

    expect(picked, industrial);
    expect(find.text('Which Lockjaw?'), findsNothing);
  });

  testWidgets('None of the above leaves the form unchanged', (tester) async {
    BandDiscoverChoice? picked;
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  picked = await showBandDiscoverChoiceDialog(
                    context: context,
                    bandName: 'Lockjaw',
                    choices: const [
                      BandDiscoverChoice(
                        name: 'Lockjaw',
                        source: 'metal_archives',
                        city: 'Celle',
                        country: 'Germany',
                        genre: 'Thrash Metal/Hardcore',
                      ),
                    ],
                  );
                  closed = true;
                },
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('None of the above'));
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(picked, isNull);
  });

  testWidgets('MusicBrainz row updates after the chooser is open', (
    tester,
  ) async {
    final covers = StreamController<BandDiscoverChoice>(sync: true);
    addTearDown(covers.close);
    const industrial = BandDiscoverChoice(
      name: 'Lockjaw',
      source: 'musicbrainz',
      city: 'Milwaukee',
      genre: 'Industrial / Gothic Rock',
      musicBrainzUrl:
          'https://musicbrainz.org/artist/2cd0a0f6-cde2-44eb-8431-b0995460d03c',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showBandDiscoverChoiceDialog(
                    context: context,
                    bandName: 'Lockjaw',
                    choices: const [industrial],
                    coverUpdates: covers.stream,
                  );
                },
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Milwaukee'), findsOneWidget);
    expect(find.textContaining('Chicago'), findsNothing);

    covers.add(
      const BandDiscoverChoice(
        name: 'Lockjaw',
        source: 'musicbrainz',
        city: 'Chicago',
        genre: 'Industrial / Gothic Rock',
        musicBrainzUrl:
            'https://musicbrainz.org/artist/2cd0a0f6-cde2-44eb-8431-b0995460d03c',
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Chicago'), findsOneWidget);
    expect(find.textContaining('Milwaukee'), findsNothing);
    expect(find.text('No logo'), findsOneWidget);
  });

  testWidgets('artwork spinner stays until lookup attempts finish', (
    tester,
  ) async {
    final covers = StreamController<BandDiscoverChoice>(sync: true);
    addTearDown(covers.close);
    const pending = BandDiscoverChoice(
      name: 'Lockjaw',
      source: 'musicbrainz',
      city: 'Milwaukee',
      musicBrainzUrl:
          'https://musicbrainz.org/artist/2cd0a0f6-cde2-44eb-8431-b0995460d03c',
      artworkPending: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showBandDiscoverChoiceDialog(
                    context: context,
                    bandName: 'Lockjaw',
                    choices: const [pending],
                    coverUpdates: covers.stream,
                  );
                },
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('No logo'), findsNothing);

    covers.add(pending.copyWith(artworkPending: false));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('No logo'), findsOneWidget);
  });

  testWidgets('Bandcamp spinner stays until that artwork lookup finishes', (
    tester,
  ) async {
    final covers = StreamController<BandDiscoverChoice>(sync: true);
    addTearDown(covers.close);
    const pending = BandDiscoverChoice(
      name: 'Lockjaw',
      source: 'bandcamp',
      bandcampUrl: 'https://lockjaw.bandcamp.com',
      artworkPending: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showBandDiscoverChoiceDialog(
                    context: context,
                    bandName: 'Lockjaw',
                    choices: const [pending],
                    coverUpdates: covers.stream,
                  );
                },
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('No logo'), findsNothing);

    covers.add(pending.copyWith(artworkPending: false));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('No logo'), findsOneWidget);
  });

  testWidgets('a loaded logo stays after it scrolls off and back', (
    tester,
  ) async {
    final png = Uint8List.fromList(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
    );
    var fetches = 0;
    Future<Uint8List?> load(String url) async {
      fetches++;
      return png;
    }

    final choices = [
      for (var i = 0; i < 24; i++)
        BandDiscoverChoice(
          name: 'Band $i',
          source: 'musicbrainz',
          logoUrl: i == 0
              ? 'https://coverartarchive.org/release-group/abc/front-250'
              : '',
          musicBrainzUrl: 'https://musicbrainz.org/artist/band-$i',
        ),
    ];

    Future<void> open() {
      return showDialog<void>(
        context: tester.element(find.text('open')),
        builder: (context) => BandDiscoverChoiceDialog(
          bandName: 'Satan',
          choices: choices,
          loadLogo: load,
        ),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) =>
                TextButton(onPressed: open, child: const Text('open')),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    expect(fetches, 1);
    expect(find.byType(Image), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Band 23'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Band 0'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Band 0'),
      -300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(fetches, 1);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.text('None of the above'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    expect(fetches, 2);
  });
}
