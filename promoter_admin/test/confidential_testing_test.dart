import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/confidential_testing.dart';
import 'package:promoter_admin/src/services/promote_service.dart';

void main() {
  test('confidential path inserts confidential before _test.csv', () {
    expect(
      confidentialTestingApiPath('/Fest/mdf_artistLineup_2027_test.csv'),
      '/Fest/mdf_artistLineup_2027_confidential_test.csv',
    );
    expect(
      confidentialTestingApiPath('Fest/schedule_2027_test.csv'),
      '/Fest/schedule_2027_confidential_test.csv',
    );
  });

  test('confidential path of a shared production file stays a sibling', () {
    expect(
      confidentialTestingApiPath('/Fest/mdf_artistLineup_2027.csv'),
      '/Fest/mdf_artistLineup_2027_confidential.csv',
    );
  });

  test('confidential path is not nested when the name already has it', () {
    const path = '/Fest/mdf_artistLineup_2027_confidential_test.csv';
    expect(confidentialTestingApiPath(path), path);
  });

  test(
    'deriving production from the public testing name ignores confidential',
    () {
      const testing = '/Fest/mdf_artistLineup_2027_test.csv';
      final confidential = confidentialTestingApiPath(testing);
      expect(
        PromoteService.productionPathFromTestingPath(testing),
        '/Fest/mdf_artistLineup_2027.csv',
      );
      expect(confidential, isNot(contains('/Fest/mdf_artistLineup_2027.csv')));
      expect(confidential, contains('confidential'));
    },
  );

  test('confidential testing is promoter-only and survives prefs', () {
    const promoter = FestivalWorkspace(
      canEditPointers: true,
      confidentialTesting: true,
    );
    expect(promoter.usesConfidentialTesting, isTrue);

    const volunteer = FestivalWorkspace(
      canEditPointers: false,
      confidentialTesting: true,
    );
    expect(volunteer.usesConfidentialTesting, isFalse);

    final restored = FestivalWorkspace.fromPrefs(promoter.toPrefs());
    expect(restored.confidentialTesting, isTrue);
    expect(restored.usesConfidentialTesting, isTrue);

    final omitted = FestivalWorkspace.fromPrefs(const {});
    expect(omitted.confidentialTesting, isFalse);
  });
}
