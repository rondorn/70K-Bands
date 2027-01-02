import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/models/publish_status.dart';
import 'package:promoter_admin/src/services/promote_service.dart';
import 'package:promoter_admin/src/services/publish_status_service.dart';

FestivalWorkspace _workspace({
  bool canEditBands = true,
  bool canEditSchedule = true,
  bool canEditDescriptions = true,
}) {
  return FestivalWorkspace(
    id: 'fest',
    festivalName: 'Test Fest',
    testingPointerUrl: 'https://dropbox.com/s/test/testing.txt?dl=0',
    productionPointerUrl: 'https://dropbox.com/s/prod/production.txt?dl=0',
    canEditBands: canEditBands,
    canEditSchedule: canEditSchedule,
    canEditDescriptions: canEditDescriptions,
  );
}

void main() {
  test('readyToPublish when CSV content differs', () {
    final diff = PromoteDiff(bandsContentDiffer: true);
    final status = PublishStatusSnapshot.fromCheckResult(
      workspace: _workspace(),
      dropboxConnected: true,
      diff: diff,
      csvSyncPendingLabels: const [],
      errorMessage: null,
    );
    expect(status.kind, PublishStatusKind.readyToPublish);
    expect(status.canPublish, isTrue);
    expect(status.headline, contains('Ready to publish'));
    expect(status.detail, contains('artists'));
  });

  test('readyToPublish when only the attendee prompt differs', () {
    final diff = PromoteDiff(
      attendeePromptDiffer: true,
      changeDetailLines: const [
        'Attendee schedule prompt: Prompt: Off → Prompt: new schedule',
      ],
    );
    final status = PublishStatusSnapshot.fromCheckResult(
      workspace: _workspace(),
      dropboxConnected: true,
      diff: diff,
      csvSyncPendingLabels: const [],
      errorMessage: null,
    );
    expect(status.kind, PublishStatusKind.readyToPublish);
    expect(status.canPublish, isTrue);
    expect(status.detail, contains('Attendee schedule prompt'));
  });

  test('upToDate when nothing differs', () {
    final status = PublishStatusSnapshot.fromCheckResult(
      workspace: _workspace(),
      dropboxConnected: true,
      diff: PromoteDiff(),
      csvSyncPendingLabels: const [],
      errorMessage: null,
    );
    expect(status.kind, PublishStatusKind.upToDate);
    expect(status.canPublish, isFalse);
  });

  test('csv sync pending blocks publish even when other data differs', () {
    final diff = PromoteDiff(bandsContentDiffer: true);
    final status = PublishStatusSnapshot.fromCheckResult(
      workspace: _workspace(),
      dropboxConnected: true,
      diff: diff,
      csvSyncPendingLabels: const ['Schedule'],
      errorMessage: null,
    );
    expect(status.kind, PublishStatusKind.scheduleSaving);
    expect(status.canPublish, isFalse);
    expect(status.headline, contains('Schedule still saving'));
  });

  test('year roll is ready to publish', () {
    final status = PublishStatusSnapshot.fromCheckResult(
      workspace: _workspace(),
      dropboxConnected: true,
      diff: PromoteDiff(testingYear: '2027', productionYear: '2026'),
      csvSyncPendingLabels: const [],
      errorMessage: null,
    );
    expect(status.kind, PublishStatusKind.yearRollReady);
    expect(status.canPublish, isTrue);
    expect(status.headline, contains('2027'));
  });

  test('demo year override blocks publish', () {
    final ws = _workspace().copyWith(dataSourceYearOverride: '2025');
    final status = PublishStatusSnapshot.fromCheckResult(
      workspace: ws,
      dropboxConnected: true,
      diff: PromoteDiff(bandsContentDiffer: true),
      csvSyncPendingLabels: const [],
      errorMessage: null,
    );
    expect(status.kind, PublishStatusKind.blocked);
    expect(status.canPublish, isFalse);
  });

  test('shared schedule file is blocked', () {
    final status = PublishStatusSnapshot.fromCheckResult(
      workspace: _workspace(),
      dropboxConnected: true,
      diff: PromoteDiff(scheduleShared: true),
      csvSyncPendingLabels: const [],
      errorMessage: null,
    );
    expect(status.kind, PublishStatusKind.blocked);
    expect(status.headline, contains('separate Testing file'));
  });

  test('first-launch setup rechecks publish when the same festival id is filled in', () {
    const blank = FestivalWorkspace(id: 'festival-1');
    final imported = _workspace().copyWith(id: 'festival-1');
    expect(
      publishStatusBindNeedsRecheck(
        previous: blank,
        next: imported,
        previousDropboxConnected: true,
        nextDropboxConnected: true,
      ),
      isTrue,
    );
    expect(
      publishStatusBindNeedsRecheck(
        previous: imported,
        next: imported.copyWith(festivalLogoUrl: 'https://example.com/logo.png'),
        previousDropboxConnected: true,
        nextDropboxConnected: true,
      ),
      isFalse,
    );
  });

  testWidgets('publish confirm Cancel closes the dialog', (tester) async {
    BandAnnouncementSelection? result = const BandAnnouncementSelection(
      addedNames: ['sentinel'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<BandAnnouncementSelection>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Confirm publish to Production'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              );
            },
            child: const Text('Publish'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm publish to Production'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm publish to Production'), findsNothing);
    expect(result, isNull);
  });
}
