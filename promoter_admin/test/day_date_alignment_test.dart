import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/day_date_alignment.dart';
import 'package:promoter_admin/src/services/schedule_service.dart';

void main() {
  group('normalizeDate', () {
    test('strips leading zeros from M/D/Y', () {
      expect(DayDateAlignment.normalizeDate('06/05/2026'), '6/5/2026');
      expect(DayDateAlignment.normalizeDate('6/5/2026'), '6/5/2026');
    });

    test('preserves blank values', () {
      expect(DayDateAlignment.normalizeDate(' '), ' ');
      expect(DayDateAlignment.normalizeDate(''), '');
    });
  });

  group('ScheduleService.toCsv', () {
    test('writes dates without leading zeros', () {
      final csv = ScheduleService.toCsv([
        ScheduleEvent(
          band: 'Dirt',
          location: 'Blue Grape Music Stage',
          date: '06/05/2026',
          day: 'Day 1',
          startTime: '14:10',
          endTime: '14:35',
          type: 'Show',
        ),
      ]);
      expect(csv, contains('6/5/2026'));
      expect(csv, isNot(contains('06/05/2026')));
      expect(csv, contains('Show,,,'));
      expect(csv, isNot(contains(', ,')));
    });

    test('parseEvents normalizes loaded dates', () {
      const raw = '''
Band,Location,Date,Day,Start Time,End Time,Type,Description URL,Notes,ImageURL
Dirt,Blue Grape Music Stage,06/05/2026,Day 1,14:10,14:35,Show, , , 
''';
      final events = ScheduleService.parseEvents(raw);
      expect(events.single.date, '6/5/2026');
    });
  });

  group('normalizeDates', () {
    test('uses single-digit month/day and drops padded duplicates', () {
      final out = DayDateAlignment.normalizeDates([
        '01/13/2027',
        '1/13/2027',
        '1/14/2027',
        '01/15/2027',
      ]);
      expect(out, ['1/13/2027', '1/14/2027', '1/15/2027']);
    });

    test('sorts chronologically', () {
      final out = DayDateAlignment.normalizeDates([
        '1/15/2027',
        '1/13/2027',
        '1/14/2027',
      ]);
      expect(out, ['1/13/2027', '1/14/2027', '1/15/2027']);
    });
  });

  group('validateLists', () {
    test('requires one more date than days', () {
      final errors = DayDateAlignment.validateLists(
        days: ['Day 1', 'Day 2'],
        dates: ['1/13/2027', '1/14/2027'],
      );
      expect(errors, isNotEmpty);
      expect(errors.first, contains('1:1 with one extra Date'));
      expect(errors.first, contains('need exactly 3 Dates'));
    });

    test('requireAlignedLists throws when counts do not match', () {
      expect(
        () => DayDateAlignment.requireAlignedLists(
          days: ['Day 1'],
          dates: ['1/13/2027'],
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('1:1 with one extra Date'),
          ),
        ),
      );
    });

    test('accepts N days and N+1 consecutive dates', () {
      final errors = DayDateAlignment.validateLists(
        days: ['Day 1', 'Day 2'],
        dates: ['1/13/2027', '1/14/2027', '1/15/2027'],
      );
      expect(errors, isEmpty);
      expect(
        () => DayDateAlignment.requireAlignedLists(
          days: ['Day 1', 'Day 2'],
          dates: ['1/13/2027', '1/14/2027', '1/15/2027'],
        ),
        returnsNormally,
      );
    });

    test('rejects non-consecutive dates', () {
      final errors = DayDateAlignment.validateLists(
        days: ['Day 1'],
        dates: ['1/13/2027', '1/15/2027'],
      );
      expect(errors.any((e) => e.contains('consecutive')), isTrue);
    });

    test('rejects days without dates', () {
      final errors = DayDateAlignment.validateLists(
        days: ['Day 1', 'Day 2'],
        dates: const [],
      );
      expect(errors.first, contains('no Dates'));
    });
  });

  group('resolveDate', () {
    const days = ['Pre', 'Day 1', 'Day 2'];
    const dates = ['1/12/2027', '1/13/2027', '1/14/2027', '1/15/2027'];

    test('daytime uses base date', () {
      expect(
        DayDateAlignment.resolveDate(
          days: days,
          dates: dates,
          day: 'Day 2',
          startHour: '22',
          startMin: '00',
          rolloverTime: '8:00',
        ),
        '1/14/2027',
      );
    });

    test('before rollover uses next date', () {
      expect(
        DayDateAlignment.resolveDate(
          days: days,
          dates: dates,
          day: 'Day 2',
          startHour: '02',
          startMin: '30',
          rolloverTime: '8:00',
        ),
        '1/15/2027',
      );
    });

    test('at rollover uses base date', () {
      expect(
        DayDateAlignment.resolveDate(
          days: days,
          dates: dates,
          day: 'Day 2',
          startHour: '8',
          startMin: '00',
          rolloverTime: '8:00',
        ),
        '1/14/2027',
      );
    });
  });

  group('ensureOvernightBuffer', () {
    test('appends next day when counts are equal', () {
      final dates = DayDateAlignment.ensureOvernightBuffer(
        days: ['Day 1', 'Day 2'],
        dates: ['1/13/2027', '1/14/2027'],
      );
      expect(dates, ['1/13/2027', '1/14/2027', '1/15/2027']);
    });

    test('leaves already aligned lists unchanged', () {
      final dates = DayDateAlignment.appendMissingOvernightDate(
        days: ['Day 1', 'Day 2'],
        dates: ['1/13/2027', '1/14/2027', '1/15/2027'],
      );
      expect(dates, ['1/13/2027', '1/14/2027', '1/15/2027']);
    });

    test('does not invent a date when stored dates are not consecutive', () {
      final dates = DayDateAlignment.appendMissingOvernightDate(
        days: ['Day 1', 'Day 2'],
        dates: ['1/13/2027', '1/15/2027'],
      );
      expect(dates, ['1/13/2027', '1/15/2027']);
    });

    test('older configs with one Date per Day get the overnight Date', () {
      const stored = FestivalWorkspace(
        days: ['Pre', 'Day 1', 'Day 2', 'Day 3', 'Day 4'],
        dates: [
          '1/13/2026',
          '1/14/2026',
          '1/15/2026',
          '1/16/2026',
          '1/17/2026',
        ],
      );
      final repaired = stored.withMissingOvernightDate();
      expect(repaired.days, hasLength(5));
      expect(repaired.dates, [
        '1/13/2026',
        '1/14/2026',
        '1/15/2026',
        '1/16/2026',
        '1/17/2026',
        '1/18/2026',
      ]);
    });
  });

  test('hintsFromEvents orders days by earliest date and pads overnight', () {
    final hints = ScheduleService.hintsFromEvents([
      ScheduleEvent(
        band: 'A',
        location: 'Pool',
        date: '01/14/2027',
        day: 'Day 2',
        startTime: '12:00',
        endTime: '13:00',
        type: 'Show',
      ),
      ScheduleEvent(
        band: 'B',
        location: 'Pool',
        date: '1/13/2027',
        day: 'Day 1',
        startTime: '12:00',
        endTime: '13:00',
        type: 'Show',
      ),
    ]);
    expect(hints.days, ['Day 1', 'Day 2']);
    expect(hints.dates, ['1/13/2027', '1/14/2027', '1/15/2027']);
  });

  group('artist Day tokens', () {
    test('parseDayTokens splits on semicolon', () {
      expect(DayDateAlignment.parseDayTokens('Day 1;Day 2;'), [
        'Day 1',
        'Day 2',
      ]);
      expect(DayDateAlignment.parseDayTokens(''), isEmpty);
      expect(DayDateAlignment.parseDayTokens('Pre'), ['Pre']);
    });

    test('joinDayTokens drops blanks and can follow Settings order', () {
      expect(
        DayDateAlignment.joinDayTokens(['Day 2', '', 'Pre', 'Day 1']),
        'Day 2;Pre;Day 1',
      );
      expect(
        DayDateAlignment.joinDayTokens(
          ['Day 2', 'Pre', 'Day 1'],
          preferredOrder: const ['Pre', 'Day 1', 'Day 2', 'Post'],
        ),
        'Pre;Day 1;Day 2',
      );
    });

    test('displayDayTokens uses comma separation', () {
      expect(DayDateAlignment.displayDayTokens('Day 1;Day 2'), 'Day 1, Day 2');
    });

    test('order follows Settings → Days preference list', () {
      const prefs = ['Pre', 'Day 1', 'Day 2', 'Day 3'];
      expect(
        DayDateAlignment.joinDayTokens(['Day 1', 'Pre'], preferredOrder: prefs),
        'Pre;Day 1',
      );
      expect(
        DayDateAlignment.displayDayTokens('Day 1;Pre', preferredOrder: prefs),
        'Pre, Day 1',
      );
      expect(
        DayDateAlignment.orderDayTokens([
          'Day 2',
          'Pre',
          'Day 1',
        ], preferredOrder: prefs),
        ['Pre', 'Day 1', 'Day 2'],
      );
    });
  });

  group('schedule day and date edits', () {
    test('shifting one date moves the whole consecutive list', () {
      final shifted = DayDateAlignment.shiftDatesKeepingConsecutive(
        dates: ['1/13/2026', '1/14/2026', '1/15/2026'],
        index: 0,
        nextDate: '1/13/2027',
      );
      expect(shifted, ['1/13/2027', '1/14/2027', '1/15/2027']);
    });

    test('adding a day appends the next overnight date', () {
      final next = DayDateAlignment.appendDayDate(
        days: ['Day 1'],
        dates: ['1/13/2027', '1/14/2027'],
        day: 'Day 2',
      );
      expect(next?.days, ['Day 1', 'Day 2']);
      expect(next?.dates, ['1/13/2027', '1/14/2027', '1/15/2027']);
    });

    test('adding a day at the start uses the previous calendar date', () {
      final next = DayDateAlignment.appendDayDate(
        days: ['Day 1'],
        dates: ['1/13/2027', '1/14/2027'],
        day: 'Pre',
        atStart: true,
      );
      expect(next?.days, ['Pre', 'Day 1']);
      expect(next?.dates, ['1/12/2027', '1/13/2027', '1/14/2027']);
    });

    test('rollover picklist snaps to hourly choices from 00:00 to 11:00', () {
      expect(DayDateAlignment.rolloverHourChoices.first, '00:00');
      expect(DayDateAlignment.rolloverHourChoices.last, '11:00');
      expect(DayDateAlignment.rolloverHourChoices, hasLength(12));
      expect(DayDateAlignment.normalizeRolloverChoice('8:00'), '08:00');
      expect(DayDateAlignment.normalizeRolloverChoice('08:00'), '08:00');
      expect(DayDateAlignment.normalizeRolloverChoice('8:30'), '08:00');
      expect(DayDateAlignment.normalizeRolloverChoice('14:00'), '11:00');
      expect(DayDateAlignment.normalizeRolloverChoice(''), '08:00');
    });

    test('removing a middle day repacks consecutive dates', () {
      final next = DayDateAlignment.removeDayDate(
        days: ['Day 1', 'Day 2', 'Day 3'],
        dates: ['1/13/2027', '1/14/2027', '1/15/2027', '1/16/2027'],
        index: 1,
      );
      expect(next?.days, ['Day 1', 'Day 3']);
      expect(next?.dates, ['1/13/2027', '1/14/2027', '1/15/2027']);
    });
  });
}
