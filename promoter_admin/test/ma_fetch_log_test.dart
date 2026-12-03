import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/services/ma_fetch_log.dart';

void main() {
  test('rejected responses keep status, headers, and the body', () {
    final text = MaFetchLog.entry(
      transport: 'http',
      url: 'https://www.metal-archives.com/bands/Lockjaw/1',
      expectJson: false,
      elapsed: const Duration(milliseconds: 420),
      accepted: false,
      status: 403,
      sent: const {'User-Agent': '70000tons'},
      responseHeaders: const {
        'content-type': 'text/html',
        'server': 'cloudflare',
        'cf-ray': 'abc',
        'set-cookie': 'cf_clearance=secret; Path=/, __cf_bm=other; Path=/',
      },
      body: '<html>blocked</html>',
    );

    expect(text, contains('http 420ms'));
    expect(text, contains('status: 403'));
    expect(text, contains('User-Agent=70000tons'));
    expect(text, contains('server=cloudflare'));
    expect(text, contains('cf-ray=abc'));
    expect(text, contains('set-cookie=cf_clearance,__cf_bm'));
    expect(text, isNot(contains('secret')));
    expect(text, contains('<html>blocked</html>'));
  });

  test('an accepted response records the length and omits the page', () {
    final text = MaFetchLog.entry(
      transport: 'http',
      url: 'https://www.metal-archives.com/bands/Lockjaw/1',
      expectJson: false,
      elapsed: const Duration(milliseconds: 80),
      accepted: true,
      status: 200,
      body: 'hello-page',
    );
    expect(text, contains('accepted: true'));
    expect(text, contains('bodyBytes: 10'));
    expect(text, isNot(contains('hello-page')));
  });

  test('append writes the entry to the override file', () async {
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}ma-discover-log-test.txt',
    );
    if (await file.exists()) await file.delete();
    MaFetchLog.debugFileOverride = file;
    try {
      await MaFetchLog.append('one\n');
      await MaFetchLog.append('two\n');
      expect(await file.readAsString(), 'one\ntwo\n');
    } finally {
      MaFetchLog.debugFileOverride = null;
      if (await file.exists()) await file.delete();
    }
  });
}
