import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/promote_service.dart';

void main() {
  test('countCsvRows ignores header', () {
    expect(PromoteService.countCsvRows(''), 0);
    expect(PromoteService.countCsvRows('Band,URL,Date\n'), 0);
    expect(
      PromoteService.countCsvRows('Band,URL,Date\nFoo,http://x,2026-01-01\n'),
      1,
    );
  });

  test('productionPathFromTestingPath strips _test before .csv', () {
    expect(
      PromoteService.productionPathFromTestingPath(
        '/Fest/mmf-artistFile-2027_test.csv',
      ),
      '/Fest/mmf-artistFile-2027.csv',
    );
    expect(
      PromoteService.productionPathFromTestingPath(
        'Fest/mdf_artistLineup_2027_test.csv',
      ),
      '/Fest/mdf_artistLineup_2027.csv',
    );
  });

  test('isTestingCsvPath detects _test.csv suffix', () {
    expect(
      PromoteService.isTestingCsvPath('/Fest/lineup_2027_test.csv'),
      isTrue,
    );
    expect(PromoteService.isTestingCsvPath('/Fest/lineup_2027.csv'), isFalse);
  });

  test('sameShareUrl ignores trivial Dropbox url noise via normalize', () {
    expect(
      PromoteService.sameShareUrl(
        'https://www.dropbox.com/s/abc/file.csv?dl=0',
        'https://www.dropbox.com/s/abc/file.csv?dl=0',
      ),
      isTrue,
    );
    expect(
      PromoteService.sameShareUrl(
        'https://www.dropbox.com/s/abc/file.csv?dl=0',
        'https://www.dropbox.com/s/xyz/other.csv?dl=0',
      ),
      isFalse,
    );
  });

  test(
    'productionPathFromTestingPath never equals a prior-year production path',
    () {
      const testing2027 = '/Fest/mmf-artistFile-2027_test.csv';
      const archived2026 = '/Fest/mmf-artistFile-2026.csv';
      final dest2027 = PromoteService.productionPathFromTestingPath(
        testing2027,
      );
      expect(dest2027, '/Fest/mmf-artistFile-2027.csv');
      expect(dest2027, isNot(archived2026));
    },
  );

  test(
    'PromoteDiff year-roll summary mentions leaving prior year files alone',
    () {
      final roll = PromoteDiff(
        testingYear: '2027',
        productionYear: '2026',
        messages: [
          'Data is written only to 2027 production files; '
              '2026 production files are left unchanged.',
        ],
      );
      expect(
        roll.summaryLines.any(
          (l) => l.contains('2026 production files are left unchanged'),
        ),
        isTrue,
      );
    },
  );

  test('PromoteDiff.hasPublishableChanges is true for year roll', () {
    expect(
      PromoteDiff(
        testingYear: '2027',
        productionYear: '2026',
      ).hasPublishableChanges,
      isTrue,
    );
  });

  test('PromoteDiff.hasPublishableChanges follows content-differ flags', () {
    expect(PromoteDiff(bandsContentDiffer: true).hasPublishableChanges, isTrue);
    expect(
      PromoteDiff(eventsContentDiffer: true).hasPublishableChanges,
      isTrue,
    );
    expect(PromoteDiff(mapContentDiffer: true).hasPublishableChanges, isTrue);
    expect(PromoteDiff().hasPublishableChanges, isFalse);
    expect(
      PromoteDiff(attendeePromptDiffer: true).hasPublishableChanges,
      isTrue,
    );
  });

  test('addedBandsFromCsv returns names only in testing', () {
    const production = 'bandName,country\nAlpha,US\nBeta,DE\n';
    const testing = 'bandName,country\nAlpha,US\nBeta,DE\nGamma,SE\ndelta,NO\n';
    expect(
      PromoteService.addedBandsFromCsv(
        testingCsv: testing,
        productionCsv: production,
      ),
      ['delta', 'Gamma'],
    );
  });

  test('bandAnnouncementText leads with the band for a single add', () {
    expect(
      PromoteService.bandAnnouncementText(
        festivalName: 'Milwaukee Metalfest',
        bands: ['Overkill'],
      ),
      'Overkill has just been added to Milwaukee Metalfest',
    );
  });

  test('bandAnnouncementText lists bands first for multiple adds', () {
    expect(
      PromoteService.bandAnnouncementText(
        festivalName: 'MDF',
        bands: ['Band A', 'Band B'],
      ),
      'Band A\n'
      'Band B\n'
      'have just been added to MDF',
    );
  });

  test('bandAnnouncementPendingFileName uses datetime stamp', () {
    expect(
      PromoteService.bandAnnouncementPendingFileName(
        DateTime(2026, 7, 14, 8, 45, 3),
      ),
      'bandAnnouncements-2026-07-14-08-45-03.pending',
    );
  });

  test('customAlertPendingFileName uses datetime stamp', () {
    expect(
      PromoteService.customAlertPendingFileName(DateTime(2026, 7, 14, 9, 1, 2)),
      'customAlert-2026-07-14-09-01-02.pending',
    );
  });

  test('scheduleChangeDetailLines lists removed and edited events', () {
    const production = '''
Band,Location,Date,Day,Start Time,End Time,Type,Description URL,Notes,ImageURL
Alpha,Venue A,7/25/2026,Friday,20:00,21:00,Show, , , 
Beta,Venue B,7/25/2026,Friday,22:00,23:00,Show, , , 
''';
    const testing = '''
Band,Location,Date,Day,Start Time,End Time,Type,Description URL,Notes,ImageURL
Alpha,Venue A,7/25/2026,Friday,20:30,21:30,Show, , , 
''';
    final lines = PromoteService.scheduleChangeDetailLines(
      testingCsv: testing,
      productionCsv: production,
    );
    expect(lines.any((l) => l.contains('removed from Testing')), isTrue);
    expect(lines.any((l) => l.contains('Beta')), isTrue);
    expect(lines.any((l) => l.contains('added in Testing')), isTrue);
    expect(lines.any((l) => l.contains('Alpha')), isTrue);
  });

  test('bandChangeDetailLines lists removed bands', () {
    const production = 'bandName,country\nAlpha,US\nBeta,DE\n';
    const testing = 'bandName,country\nAlpha,US\n';
    final lines = PromoteService.bandChangeDetailLines(
      testingCsv: testing,
      productionCsv: production,
    );
    expect(lines.single, contains('Beta'));
    expect(lines.single, contains('removed from Testing'));
  });

  test('bandsCsvEquivalent ignores trailing comma on empty last column', () {
    const production =
        'bandName,country,genre,noteworthy,priorYears\n'
        'Onslaught,UK,Thrash Metal (later)\n'
        'Panopticon,US,Atmospheric Black/Folk Metal\n';
    const testing =
        'bandName,country,genre,noteworthy,priorYears\n'
        'Onslaught,UK,Thrash Metal (later),\n'
        'Panopticon,US,Atmospheric Black/Folk Metal,\n';
    expect(
      PromoteService.bandsCsvEquivalent(
        testingCsv: testing,
        productionCsv: production,
      ),
      isTrue,
    );
  });

  test('bandsCsvEquivalent detects real field edits', () {
    const production = 'bandName,country\nAlpha,US\n';
    const testing = 'bandName,country\nAlpha,CA\n';
    expect(
      PromoteService.bandsCsvEquivalent(
        testingCsv: testing,
        productionCsv: production,
      ),
      isFalse,
    );
  });

  test('scheduleCsvEquivalent treats header-only CRLF vs LF as equal', () {
    const production =
        'Band,Location,Date,Day,Start Time,End Time,Type,Description URL,Notes,ImageURL\r\n';
    const testing =
        'Band,Location,Date,Day,Start Time,End Time,Type,Description URL,Notes,ImageURL\n';
    expect(
      PromoteService.scheduleCsvEquivalent(
        testingCsv: testing,
        productionCsv: production,
      ),
      isTrue,
    );
  });
}
