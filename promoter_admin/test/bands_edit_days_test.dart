import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/screens/sections/bands_section.dart';
import 'package:promoter_admin/src/services/csv_staging.dart';
import 'package:promoter_admin/src/services/description_map_service.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/dropbox_auth.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/services/pointer_service.dart';
import 'package:promoter_admin/src/widgets/app_navigation.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bands_edit_days_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('Artists Day field opens the shared Day/Date editor', (
    tester,
  ) async {
    FestivalWorkspace? saved;
    final dropbox = DropboxApi(DropboxAuth());
    final pointer = PointerService(dropboxApi: dropbox);
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BandsSection(
            workspace: const FestivalWorkspace(
              days: ['Day 1'],
              dates: ['1/13/2026', '1/14/2026'],
            ),
            lineupService: LineupService(
              pointerService: pointer,
              dropboxApi: dropbox,
              staging: CsvStagingCoordinator(
                dropboxApi: dropbox,
                channelSuffix: 'artists',
                displayName: 'Artists',
                stagingRoot: tempDir,
                resolveUrl: (_) async => 'https://example.com/artists.csv',
                fetchPublishedOverride: (_) async => 'Band\n',
              ),
            ),
            descriptionMapService: DescriptionMapService(
              pointerService: pointer,
              dropboxApi: dropbox,
            ),
            dropboxApi: dropbox,
            tab: BandsTab.add,
            onTabChanged: (_) {},
            onFormModeChanged: (_) {},
            dropboxConnected: true,
            onConnectDropbox: () async {},
            onWorkspaceChanged: (workspace) async {
              saved = workspace;
            },
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      if (find.text('Edit days').evaluate().isNotEmpty) break;
    }
    while (tester.takeException() != null) {}

    await tester.ensureVisible(find.text('Edit days'));
    await tester.tap(find.text('Edit days'));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    expect(find.text('Days and Dates'), findsOneWidget);
    expect(find.text('Day Label'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextField, 'Day Label').last,
      'Day 2',
    );
    await tester.tap(find.text('Add Day after'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    expect(saved?.days, ['Day 1', 'Day 2']);
    expect(saved?.dates, ['1/13/2026', '1/14/2026', '1/15/2026']);
    expect(find.text('Days saved to preferences.'), findsOneWidget);
  });
}
