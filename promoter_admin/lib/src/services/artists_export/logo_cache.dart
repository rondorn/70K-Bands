import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:promoter_admin/src/services/app_data_paths.dart';

/// On-device copies of logo images, keyed by the logo URL.
///
/// A URL is downloaded only when this cache has no file for it. A changed
/// URL is a different key, so the new address is fetched once. An existing
/// file is left as-is.
class LogoCache {
  const LogoCache._();

  /// When set, cache files live here instead of Application Support.
  static Directory? debugRoot;

  /// When set, overrides the automatic test-mode disable.
  static bool? debugEnabled;

  static int _epoch = 0;
  static Future<void> _queue = Future<void>.value();
  static final List<void Function()> _flushListeners = [];

  static bool get isEnabled {
    final override = debugEnabled;
    if (override != null) return override;
    return Platform.environment['FLUTTER_TEST'] != 'true';
  }

  static void addFlushListener(void Function() listener) {
    _flushListeners.add(listener);
  }

  static void removeFlushListener(void Function() listener) {
    _flushListeners.remove(listener);
  }

  /// Bytes already stored for [normalizedUrl], or null when nothing is cached.
  static Future<Uint8List?> read(String normalizedUrl) {
    if (!isEnabled || normalizedUrl.trim().isEmpty) {
      return Future<Uint8List?>.value();
    }
    return _locked(() => _read(normalizedUrl));
  }

  /// Saves [bytes] for [normalizedUrl] when that URL is not already cached.
  static Future<void> store(String normalizedUrl, Uint8List bytes) {
    if (!isEnabled || normalizedUrl.trim().isEmpty || bytes.isEmpty) {
      return Future<void>.value();
    }
    final epoch = _epoch;
    return _locked(() => _store(normalizedUrl, bytes, epoch));
  }

  /// Deletes every cached logo. The next use of a URL downloads it again.
  static Future<void> flush() {
    final epoch = ++_epoch;
    return _locked(() async {
      if (epoch != _epoch) return;
      final dir = await _directory(create: false);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }).whenComplete(() {
      for (final listener in List<void Function()>.of(_flushListeners)) {
        listener();
      }
    });
  }

  static Future<Uint8List?> _read(String normalizedUrl) async {
    final file = await _fileFor(normalizedUrl, create: false);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      await file.delete();
      return null;
    }
    return bytes;
  }

  static Future<void> _store(
    String normalizedUrl,
    Uint8List bytes,
    int epoch,
  ) async {
    if (epoch != _epoch) return;
    final file = await _fileFor(normalizedUrl, create: true);
    if (await file.exists()) {
      final length = await file.length();
      if (length > 0) return;
      await file.delete();
    }
    if (epoch != _epoch) return;
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (epoch != _epoch) {
      if (await tmp.exists()) await tmp.delete();
      return;
    }
    if (await file.exists() && await file.length() > 0) {
      await tmp.delete();
      return;
    }
    await tmp.rename(file.path);
  }

  static Future<File> _fileFor(String normalizedUrl, {required bool create}) async {
    final dir = await _directory(create: create);
    final digest = sha256.convert(utf8.encode(normalizedUrl)).toString();
    return File('${dir.path}/$digest.bin');
  }

  static Future<Directory> _directory({required bool create}) async {
    final override = debugRoot;
    final Directory dir;
    if (override != null) {
      dir = Directory('${override.path}/logo_cache');
    } else {
      final root = await AppDataPaths.localRoot();
      dir = Directory('${root.path}/logo_cache');
    }
    if (create && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<T> _locked<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }
}
