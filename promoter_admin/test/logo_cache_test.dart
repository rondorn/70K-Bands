import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:promoter_admin/src/services/artists_export/artist_export_entry.dart';
import 'package:promoter_admin/src/services/artists_export/logo_cache.dart';
import 'package:promoter_admin/src/services/artists_export/logo_fetcher.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('logo-cache-test');
    LogoCache.debugRoot = root;
    LogoCache.debugEnabled = true;
  });

  tearDown(() async {
    LogoCache.debugRoot = null;
    LogoCache.debugEnabled = null;
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('a logo is stored once and reused until the url changes', () async {
    const url = 'https://cdn.example/acid.png';
    expect(await LogoCache.read(url), isNull);

    await LogoCache.store(url, Uint8List.fromList(const [1, 2, 3]));
    expect(await LogoCache.read(url), [1, 2, 3]);

    await LogoCache.store(url, Uint8List.fromList(const [9, 9, 9]));
    expect(await LogoCache.read(url), [1, 2, 3]);

    const changed = 'https://cdn.example/acid-v2.png';
    expect(await LogoCache.read(changed), isNull);
    await LogoCache.store(changed, Uint8List.fromList(const [4, 5]));
    expect(await LogoCache.read(changed), [4, 5]);
    expect(await LogoCache.read(url), [1, 2, 3]);
  });

  test('flush removes every cached logo', () async {
    await LogoCache.store(
      'https://cdn.example/a.png',
      Uint8List.fromList(const [1]),
    );
    await LogoCache.store(
      'https://cdn.example/b.png',
      Uint8List.fromList(const [2]),
    );
    var flushed = 0;
    void listener() => flushed++;
    LogoCache.addFlushListener(listener);
    addTearDown(() => LogoCache.removeFlushListener(listener));

    await LogoCache.flush();

    expect(flushed, 1);
    expect(await LogoCache.read('https://cdn.example/a.png'), isNull);
    expect(await LogoCache.read('https://cdn.example/b.png'), isNull);
  });

  test('fetch uses the cache and skips a second download', () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response.bytes(const [7, 8], 200);
    });
    const entry = ArtistExportEntry(
      name: 'Acid Bath',
      imageUrl: 'https://cdn.example/acid.png',
      officialUrl: '',
    );

    final first = await LogoFetcher.attachBandLogos(
      const [entry],
      client: client,
      concurrency: 1,
      backoff: (_) => Duration.zero,
      interRequestDelay: () => Duration.zero,
    );
    final second = await LogoFetcher.attachBandLogos(
      const [entry],
      client: client,
      concurrency: 1,
      backoff: (_) => Duration.zero,
      interRequestDelay: () => Duration.zero,
    );

    expect(requests, 1);
    expect(first.single.imageBytes, [7, 8]);
    expect(second.single.imageBytes, [7, 8]);

    var nextRequests = 0;
    final nextClient = MockClient((request) async {
      nextRequests++;
      return http.Response.bytes(const [3], 200);
    });
    final changed = await LogoFetcher.attachBandLogos(
      const [
        ArtistExportEntry(
          name: 'Acid Bath',
          imageUrl: 'https://cdn.example/acid-new.png',
          officialUrl: '',
        ),
      ],
      client: nextClient,
      concurrency: 1,
      backoff: (_) => Duration.zero,
      interRequestDelay: () => Duration.zero,
    );
    expect(nextRequests, 1);
    expect(changed.single.imageBytes, [3]);
  });
}
