import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/csv_util.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/schedule_service.dart';

void main() {
  test('mapsToCsv writes blank fields as empty, not a space', () {
    final csv = mapsToCsv(
      ['Band', 'Notes', 'ImageURL'],
      [
        {'Band': 'Tyr', 'Notes': ' ', 'ImageURL': ''},
      ],
    );
    expect(csv, 'Band,Notes,ImageURL\nTyr,,\n');
    expect(csv, isNot(contains(', ,')));
  });

  test('ScheduleService.toCsv leaves empty Notes blank', () {
    final csv = ScheduleService.toCsv([
      ScheduleEvent(
        band: 'Tyr',
        location: 'Pool',
        date: '2/1/2026',
        day: 'Day 4',
        startTime: '11:30',
        endTime: '12:15',
        type: 'Show',
      ),
    ]);
    expect(
      csv,
      contains('Tyr,Pool,2/1/2026,Day 4,11:30,12:15,Show,,,'),
    );
    expect(csv, isNot(contains(', ,')));
  });

  test('ScheduleService.parseEvents still treats legacy space placeholders as empty', () {
    const raw = '''
Band,Location,Date,Day,Start Time,End Time,Type,Description URL,Notes,ImageURL
Tyr,Pool,2/1/2026,Day 4,11:30,12:15,Show, , , 
''';
    final event = ScheduleService.parseEvents(raw).single;
    expect(event.descriptionUrl, '');
    expect(event.notes, '');
    expect(event.imageUrl, '');
  });

  test('LineupService.toCsv leaves empty optional band fields blank', () {
    final csv = LineupService.toCsv([
      BandRow({
        'bandName': 'Battlelore',
        'officalSite': 'battlelore.bandcamp.com/',
        'imageUrl': 'img.png',
        'youtube': '',
        'metalArchives': '',
        'wikipedia': ' ',
        'country': 'Finland',
        'genre': 'Epic Symphonic Metal',
        'noteworthy': ' ',
        'priorYears': 'Never',
        'Day': '',
      }),
    ]);
    expect(csv, contains('Epic Symphonic Metal,,Never,'));
    expect(csv, isNot(contains(', ,')));
  });
}
