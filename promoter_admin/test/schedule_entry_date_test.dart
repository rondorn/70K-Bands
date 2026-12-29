import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/screens/sections/schedule_section.dart';
import 'package:promoter_admin/src/services/csv_staging.dart';
import 'package:promoter_admin/src/services/description_map_service.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/dropbox_auth.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/services/pointer_service.dart';
import 'package:promoter_admin/src/services/schedule_service.dart';
import 'package:promoter_admin/src/services/schedule_staging.dart';
import 'package:promoter_admin/src/widgets/app_navigation.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('schedule_entry_date_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'Schedule Entry Date follows Day and start time and is not editable',
    (tester) async {
      final dropbox = DropboxApi(DropboxAuth());
      final pointer = PointerService(dropboxApi: dropbox);
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScheduleSection(
              workspace: const FestivalWorkspace(
                scheduleUrl: 'https://example.com/schedule.csv',
                bandListUrl: 'https://example.com/artists.csv',
                venues: ['Main Stage'],
                days: ['Day 1', 'Day 2'],
                dates: ['1/13/2026', '1/14/2026', '1/15/2026'],
                dateRolloverTime: '8:00',
                eventTypes: ['Show'],
              ),
              scheduleService: ScheduleService(
                pointerService: pointer,
                dropboxApi: dropbox,
                staging: ScheduleStagingCoordinator(
                  pointerService: pointer,
                  dropboxApi: dropbox,
                  stagingRoot: tempDir,
                  fetchPublishedOverride: (_) async =>
                      'Band,Location,Date,Day,Start Time,End Time,Type,Description URL,Notes,ImageURL\n',
                ),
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
              tab: ScheduleTab.entry,
              onTabChanged: (_) {},
              dropboxConnected: true,
              onConnectDropbox: () async {},
              onWorkspaceChanged: (_) async {},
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

      expect(find.text('Edit days'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('schedule-entry-date')),
          matching: find.text('—'),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('schedule-entry-day')));
      await tester.tap(find.byKey(const Key('schedule-entry-day')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 1').last);
      await tester.pumpAndSettle();
      while (tester.takeException() != null) {}

      expect(
        find.descendant(
          of: find.byKey(const Key('schedule-entry-date')),
          matching: find.text('1/13/2026'),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('schedule-entry-start-hour')),
      );
      await tester.tap(find.byKey(const Key('schedule-entry-start-hour')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0, character: '0');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      while (tester.takeException() != null) {}

      expect(
        find.descendant(
          of: find.byKey(const Key('schedule-entry-date')),
          matching: find.text('1/14/2026'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('schedule-entry-date')));
      await tester.pumpAndSettle();
      expect(find.text('1/15/2026'), findsNothing);
    },
  );
}
