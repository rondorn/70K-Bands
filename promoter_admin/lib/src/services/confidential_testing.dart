/// Dropbox path for a promoter's private testing copy.
///
/// The file sits next to the public testing file and is never written into
/// the pointer. `artistLineup_2027_test.csv` becomes
/// `artistLineup_2027_confidential_test.csv`. A production file that has no
/// separate testing sibling becomes `name_confidential.csv`.
String confidentialTestingApiPath(String apiPath) {
  var path = apiPath.trim().replaceAll('\\', '/');
  if (path.isEmpty) {
    throw ArgumentError('Expected a file path.');
  }
  if (!path.startsWith('/')) path = '/$path';
  final slash = path.lastIndexOf('/');
  final dir = path.substring(0, slash + 1);
  final name = path.substring(slash + 1);
  final lower = name.toLowerCase();
  if (lower.contains('confidential')) return path;
  const testSuffix = '_test.csv';
  if (lower.endsWith(testSuffix)) {
    final stem = name.substring(0, name.length - testSuffix.length);
    return '$dir${stem}_confidential_test.csv';
  }
  const csvSuffix = '.csv';
  if (lower.endsWith(csvSuffix)) {
    final stem = name.substring(0, name.length - csvSuffix.length);
    return '$dir${stem}_confidential.csv';
  }
  return '$dir${name}_confidential';
}
