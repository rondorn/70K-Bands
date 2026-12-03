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
      find.text('Metal Archives 1, MusicBrainz 1. Pick the booked band.'),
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
}
