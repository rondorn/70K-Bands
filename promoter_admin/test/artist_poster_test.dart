import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/widgets/artist_poster_board.dart';
import 'package:promoter_admin/src/models/emergency_local_paths.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/artists_export/artist_poster.dart';
import 'package:promoter_admin/src/services/artists_export/artist_poster_store.dart';
import 'package:promoter_admin/src/services/artists_export/poster_html_exporter.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/dropbox_auth.dart';
import 'package:promoter_admin/src/services/emergency_local_mode_support.dart';

void main() {
  test('poster file sits beside the lineup csv', () {
    expect(
      artistPosterPathForLineup('/Fest/mdf_artistLineup_2027_test.csv'),
      '/Fest/mdf_artistLineup_2027_test.poster.json',
    );
    expect(
      artistPosterPathForLineup(
        '/Fest/mdf_artistLineup_2027_confidential_test.csv',
      ),
      '/Fest/mdf_artistLineup_2027_confidential_test.poster.json',
    );
    expect(
      artistPosterPathForLineup('~/Fest/artists.csv'),
      '~/Fest/artists.poster.json',
    );
    expect(
      artistPosterPathForLineup(r'C:\Fest\artists.csv'),
      'C:/Fest/artists.poster.json',
    );
  });

  test('local file mode saves the poster beside the artists csv', () async {
    final dir = await Directory.systemTemp.createTemp('omf-poster');
    addTearDown(() => dir.delete(recursive: true));
    final workspace = FestivalWorkspace(
      emergencyLocalMode: true,
      emergencyLocalPaths: EmergencyLocalPaths(
        artistsCsv: '${dir.path}/artists.csv',
      ),
    );
    expect(workspace.usesEmergencyLocalMode, isTrue);
    const meta = ArtistPosterMeta(
      layout: ArtistPosterLayout.dayCustom,
      days: {
        'Friday': [
          ArtistPosterPlacement(
            name: 'Acid Bath',
            tier: ArtistPosterTier.headliner,
          ),
        ],
      },
    );
    final store = ArtistPosterStore(DropboxApi(DropboxAuth()));
    await store.save(workspace, meta);
    expect(File('${dir.path}/artists.poster.json').existsSync(), isTrue);
    final loaded = await store.load(workspace);
    expect(loaded.layout, ArtistPosterLayout.dayCustom);
    expect(loaded.days['Friday']!.single.name, 'Acid Bath');
    expect(loaded.days['Friday']!.single.tier, ArtistPosterTier.headliner);
  });

  test('meta round-trips layout, order, and tier', () {
    const meta = ArtistPosterMeta(
      layout: ArtistPosterLayout.dayCustom,
      days: {
        'Friday': [
          ArtistPosterPlacement(
            name: 'Acid Bath',
            tier: ArtistPosterTier.headliner,
          ),
          ArtistPosterPlacement(
            name: 'Obituary',
            tier: ArtistPosterTier.support,
          ),
        ],
      },
    );
    final restored = ArtistPosterMeta.parse(meta.toPrettyJson());
    expect(restored.layout, ArtistPosterLayout.dayCustom);
    expect(restored.days['Friday']!.map((p) => p.name), [
      'Acid Bath',
      'Obituary',
    ]);
    expect(restored.days['Friday']!.first.tier, ArtistPosterTier.headliner);
    expect(restored.days['Friday']!.last.tier, ArtistPosterTier.support);
  });

  test('new bands are appended with no size and removed bands drop', () {
    const saved = ArtistPosterMeta(
      layout: ArtistPosterLayout.dayCustom,
      days: {
        'Friday': [
          ArtistPosterPlacement(
            name: 'Acid Bath',
            tier: ArtistPosterTier.headliner,
          ),
          ArtistPosterPlacement(
            name: 'Gone Band',
            tier: ArtistPosterTier.support,
          ),
        ],
      },
    );
    final plan = ArtistPosterPlan.build(
      saved: saved,
      layout: ArtistPosterLayout.dayCustom,
      settingsDays: const ['Friday', 'Saturday'],
      bands: [
        BandRow({'bandName': 'Acid Bath', 'Day': 'Friday'}),
        BandRow({'bandName': 'Zetra', 'Day': 'Friday'}),
        BandRow({'bandName': 'Abbath', 'Day': 'Friday'}),
      ],
    );
    final friday = plan.meta.days['Friday']!;
    expect(friday.map((p) => p.name), ['Acid Bath', 'Abbath', 'Zetra']);
    expect(friday.first.tier, ArtistPosterTier.headliner);
    expect(friday[1].tier, isNull);
    expect(friday[2].tier, isNull);
  });

  test('a blank size is kept blank and prints as an opener', () {
    const saved = ArtistPosterMeta(
      layout: ArtistPosterLayout.dayCustom,
      days: {
        'Friday': [ArtistPosterPlacement(name: 'Dirt')],
      },
    );
    final restored = ArtistPosterMeta.parse(saved.toPrettyJson());
    expect(restored.days['Friday']!.single.tier, isNull);

    final plan = ArtistPosterPlan.build(
      saved: saved,
      layout: ArtistPosterLayout.dayCustom,
      settingsDays: const ['Friday'],
      bands: [
        BandRow({'bandName': 'Dirt', 'Day': 'Friday'}),
      ],
    );
    expect(plan.meta.days['Friday']!.single.tier, isNull);
    expect(plan.sections.single.lines.single.tier, ArtistPosterTier.opener);
  });

  test('a band on two days has a place on each day', () {
    final plan = ArtistPosterPlan.build(
      saved: ArtistPosterMeta.empty,
      layout: ArtistPosterLayout.dayCustom,
      settingsDays: const ['Friday', 'Saturday'],
      bands: [
        BandRow({'bandName': 'Agalloch', 'Day': 'Saturday;Friday'}),
      ],
    );
    expect(plan.meta.days.keys, ['Friday', 'Saturday']);
    expect(plan.meta.days['Friday']!.single.name, 'Agalloch');
    expect(plan.meta.days['Saturday']!.single.name, 'Agalloch');
    expect(plan.sections.map((s) => s.title), ['Friday', 'Saturday']);
  });

  test('undated bands land in No day', () {
    final plan = ArtistPosterPlan.build(
      saved: ArtistPosterMeta.empty,
      layout: ArtistPosterLayout.dayAlphabetical,
      settingsDays: const ['Friday'],
      bands: [
        BandRow({'bandName': 'Acid Bath', 'Day': 'Friday'}),
        BandRow({'bandName': 'Mystery'}),
      ],
    );
    expect(plan.sections.map((s) => s.title), ['Friday', 'No day']);
    expect(plan.sections.last.lines.single.name, 'Mystery');
  });

  test('alphabetical export is one list and ignores day order', () {
    final plan = ArtistPosterPlan.build(
      saved: ArtistPosterMeta.empty,
      layout: ArtistPosterLayout.alphabetical,
      settingsDays: const ['Friday'],
      bands: [
        BandRow({'bandName': 'Zetra', 'Day': 'Friday'}),
        BandRow({'bandName': 'Acid Bath', 'Day': 'Friday'}),
      ],
    );
    expect(plan.sections.single.title, isNull);
    expect(plan.sections.single.lines.map((l) => l.name), [
      'Acid Bath',
      'Zetra',
    ]);
    expect(plan.sections.single.lines.every((l) => l.tier == null), isTrue);
  });

  test('day alphabetical sorts within the day', () {
    final plan = ArtistPosterPlan.build(
      saved: const ArtistPosterMeta(
        days: {
          'Friday': [
            ArtistPosterPlacement(name: 'Zetra'),
            ArtistPosterPlacement(name: 'Acid Bath'),
          ],
        },
      ),
      layout: ArtistPosterLayout.dayAlphabetical,
      settingsDays: const ['Friday'],
      bands: [
        BandRow({'bandName': 'Zetra', 'Day': 'Friday'}),
        BandRow({'bandName': 'Acid Bath', 'Day': 'Friday'}),
      ],
    );
    expect(plan.sections.single.lines.map((l) => l.name), [
      'Acid Bath',
      'Zetra',
    ]);
    expect(plan.meta.days['Friday']!.map((p) => p.name), [
      'Zetra',
      'Acid Bath',
    ]);
  });

  test('custom html uses three sizes and no band images', () {
    final bytes = PosterHtmlExporter.build(
      festivalName: 'Milwaukee Metal Fest',
      year: '2027',
      sections: const [
        ArtistPosterSection(
          title: 'Friday',
          lines: [
            ArtistPosterLine(
              name: 'Acid Bath',
              officialUrl: 'https://acid.example',
              tier: ArtistPosterTier.headliner,
            ),
            ArtistPosterLine(
              name: 'Obituary',
              officialUrl: '',
              tier: ArtistPosterTier.support,
            ),
            ArtistPosterLine(
              name: 'Dirt',
              officialUrl: '',
              tier: ArtistPosterTier.opener,
            ),
          ],
        ),
      ],
    );
    final html = utf8.decode(bytes);
    expect(html, contains('class="band headliner"'));
    expect(html, contains('class="band support"'));
    expect(html, contains('class="band opener"'));
    expect(html, contains('>Friday</h2>'));
    expect(html, contains('href="https://acid.example"'));
    expect(html, isNot(contains('<img src="data:')));
    expect(html, contains('Milwaukee Metal Fest'));
  });

  test('every printed band keeps its logo url', () {
    final plan = ArtistPosterPlan.build(
      saved: const ArtistPosterMeta(
        days: {
          'Friday': [
            ArtistPosterPlacement(
              name: 'Acid Bath',
              tier: ArtistPosterTier.headliner,
            ),
            ArtistPosterPlacement(name: 'Dirt', tier: ArtistPosterTier.opener),
          ],
        },
      ),
      layout: ArtistPosterLayout.dayCustom,
      settingsDays: const ['Friday'],
      bands: [
        BandRow({
          'bandName': 'Acid Bath',
          'Day': 'Friday',
          'imageUrl': 'https://cdn.example/acid.png',
        }),
        BandRow({
          'bandName': 'Dirt',
          'Day': 'Friday',
          'imageUrl': 'https://cdn.example/dirt.png',
        }),
      ],
    );
    final lines = plan.sections.single.lines;
    expect(lines.first.imageUrl, 'https://cdn.example/acid.png');
    expect(lines.last.imageUrl, 'https://cdn.example/dirt.png');
  });

  test('each tier pairs a logo with a name that scales with it', () {
    final bytes = PosterHtmlExporter.build(
      festivalName: 'Fest',
      sections: [
        ArtistPosterSection(
          title: 'Friday',
          lines: [
            ArtistPosterLine(
              name: 'Acid Bath',
              officialUrl: 'https://acid.example',
              tier: ArtistPosterTier.headliner,
              imageUrl: 'https://cdn.example/acid.png',
              imageBytes: Uint8List.fromList(const [1, 2, 3]),
            ),
            ArtistPosterLine(
              name: 'Obituary',
              officialUrl: '',
              tier: ArtistPosterTier.support,
              imageUrl: 'https://cdn.example/obituary.png',
              imageBytes: Uint8List.fromList(const [4, 5]),
            ),
            ArtistPosterLine(
              name: 'Dirt',
              officialUrl: '',
              tier: ArtistPosterTier.opener,
              imageUrl: 'https://cdn.example/dirt.png',
              imageBytes: Uint8List.fromList(const [6]),
            ),
          ],
        ),
      ],
    );
    final html = utf8.decode(bytes);
    expect(html, contains('.band.headliner { --logo: 320px;'));
    expect(html, contains('.band.support { --logo: 240px;'));
    expect(html, contains('.band.opener, .band.single { --logo: 160px;'));
    expect(html, contains('width: var(--logo)'));
    expect(html, contains('.band-logo {\n  display: block;\n  width: var(--logo);\n  height: auto;'));
    expect('class="band-logo"'.allMatches(html), hasLength(3));
    expect(
      html.indexOf('class="band-logo"'),
      lessThan(html.indexOf('class="band-name"')),
    );
    expect(html, contains('>Acid Bath</span>'));
    expect(html, contains('>Obituary</span>'));
    expect(html, contains('>Dirt</span>'));
  });

  testWidgets('name, logo, and size sit together in the center', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ArtistPosterBoard(
          meta: const ArtistPosterMeta(
            layout: ArtistPosterLayout.dayCustom,
            days: {
              'Day 1': [ArtistPosterPlacement(name: 'Abbath')],
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Logo'), findsOneWidget);
    expect(find.text('Size'), findsOneWidget);

    expect(find.text('Opener'), findsNothing);
    expect(find.text('Headliner'), findsNothing);
    final name = tester.getRect(find.text('Abbath'));
    final menu = tester.getRect(find.byType(DropdownButton<ArtistPosterTier?>));
    expect(menu.left - name.right, lessThan(220));
    expect(name.center.dx, greaterThan(400));
    expect(menu.center.dx, lessThan(1000));
  });
}
