import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';

void main() {
  final bands = [
    BandRow({'bandName': 'Absolute Darkness'}),
    BandRow({'bandName': 'Exhumed'}),
  ];

  test('finds an existing lineup name regardless of case', () {
    expect(
      LineupService.bandNamed(bands, 'absolute darkness')?.name,
      'Absolute Darkness',
    );
    expect(LineupService.bandNamed(bands, '  EXHUMED ')?.name, 'Exhumed');
  });

  test('does not treat the row being edited as a duplicate of itself', () {
    expect(
      LineupService.bandNamed(bands, 'Absolute Darkness', exceptIndex: 0),
      isNull,
    );
  });

  test('still finds a different row when editing', () {
    expect(
      LineupService.bandNamed(bands, 'Exhumed', exceptIndex: 0)?.name,
      'Exhumed',
    );
  });

  test('returns null when the name is new', () {
    expect(LineupService.bandNamed(bands, 'Ghoul'), isNull);
  });
}
