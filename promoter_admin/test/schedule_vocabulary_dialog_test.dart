import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/widgets/schedule_vocabulary_dialog.dart';

void main() {
  testWidgets('saves a new location', (tester) async {
    List<String>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  saved = await showScheduleLocationsDialog(
                    context: context,
                    venues: const ['Pool Stage'],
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

    expect(find.text('Locations'), findsOneWidget);
    expect(find.text('Days and Dates'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'New location'),
      'Deck',
    );
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('Deck'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Locations'), findsNothing);

    expect(saved, ['Pool Stage', 'Deck']);
  });

  testWidgets('saves a shifted Day/Date year', (tester) async {
    ScheduleDaysEdit? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  saved = await showScheduleDaysDialog(
                    context: context,
                    days: const ['Day 1', 'Day 2'],
                    dates: const ['1/13/2026', '1/14/2026', '1/15/2026'],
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

    expect(find.text('Days and Dates'), findsOneWidget);
    expect(find.text('Locations'), findsNothing);
    expect(find.text('Day Label'), findsWidgets);
    expect(find.text('Day 1'), findsOneWidget);
    expect(find.text('1/13/2026'), findsOneWidget);
    expect(find.text('Overnight'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, '1/13/2026'),
      '1/13/2027',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Days and Dates'), findsNothing);

    expect(saved?.days, ['Day 1', 'Day 2']);
    expect(saved?.dates, ['1/13/2027', '1/14/2027', '1/15/2027']);
  });

  testWidgets('adds the missing overnight Date for an older Day/Date list', (
    tester,
  ) async {
    ScheduleDaysEdit? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  saved = await showScheduleDaysDialog(
                    context: context,
                    days: const ['Day 1', 'Day 2'],
                    dates: const ['1/13/2026', '1/14/2026'],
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

    expect(find.text('Overnight'), findsOneWidget);
    expect(find.widgetWithText(TextField, '1/15/2026'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved?.days, ['Day 1', 'Day 2']);
    expect(saved?.dates, ['1/13/2026', '1/14/2026', '1/15/2026']);
  });

  testWidgets('creates the first Day and Date from a blank list', (
    tester,
  ) async {
    ScheduleDaysEdit? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  saved = await showScheduleDaysDialog(
                    context: context,
                    days: const [],
                    dates: const [],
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

    expect(
      find.text(
        'No Days yet. Enter the first Day Label and Date, then Add Day.',
      ),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Day Label'),
      'Day 1',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Date'), '1/13/2026');
    await tester.tap(find.text('Add Day'));
    await tester.pump();
    expect(find.text('Overnight'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved?.days, ['Day 1']);
    expect(saved?.dates, ['1/13/2026', '1/14/2026']);
  });
}
