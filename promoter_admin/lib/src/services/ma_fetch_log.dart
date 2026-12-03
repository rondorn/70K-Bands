import 'dart:io';

import 'package:promoter_admin/src/services/app_data_paths.dart';

/// Append-only record of Metal Archives Discover requests.
///
/// Written under the app's local support folder as `ma_discover.log`.
/// A release build does not keep Flutter's debug console, so this file is
/// the record of status, response headers, and the body that was rejected.
class MaFetchLog {
  /// Test seam. When set, [file] uses this path and does not touch app data.
  static File? debugFileOverride;

  static const int _bodyLimit = 8000;

  static const _keptHeaders = {
    'content-type',
    'server',
    'cf-ray',
    'cf-mitigated',
    'www-authenticate',
    'retry-after',
    'location',
    'x-cache',
    'via',
  };

  static Future<File> file() async {
    final override = debugFileOverride;
    if (override != null) return override;
    final dir = await AppDataPaths.localRoot();
    return File('${dir.path}${Platform.pathSeparator}ma_discover.log');
  }

  static Future<void> append(String entry) async {
    try {
      final target = await file();
      await target.writeAsString(entry, mode: FileMode.append, flush: true);
    } catch (_) {
      // Logging must not change the lookup result.
    }
  }

  /// One lookup attempt. [body] is stored only when the response was rejected,
  /// capped so a full band page is not copied into the log.
  static String entry({
    required String transport,
    required String url,
    required bool expectJson,
    required Duration elapsed,
    required bool accepted,
    int? status,
    Map<String, String> sent = const {},
    Map<String, String> responseHeaders = const {},
    String body = '',
    String? error,
  }) {
    final when = DateTime.now().toUtc().toIso8601String();
    final buf = StringBuffer()
      ..writeln('--- $when $transport ${elapsed.inMilliseconds}ms')
      ..writeln('url: $url')
      ..writeln('expectJson: $expectJson')
      ..writeln('accepted: $accepted');
    if (status != null) buf.writeln('status: $status');
    if (sent.isNotEmpty) buf.writeln('sent: ${_pairs(sent)}');
    final headers = _responseHeaders(responseHeaders);
    if (headers.isNotEmpty) buf.writeln('response: $headers');
    if (error != null && error.isNotEmpty) buf.writeln('error: $error');
    buf.writeln('bodyBytes: ${body.length}');
    if (!accepted && body.isNotEmpty) {
      final shown = body.length <= _bodyLimit
          ? body
          : '${body.substring(0, _bodyLimit)}\n… truncated ${body.length} bytes';
      buf
        ..writeln('body:')
        ..writeln(shown);
    }
    buf.writeln();
    return buf.toString();
  }

  static String _pairs(Map<String, String> headers) {
    return headers.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  static String _responseHeaders(Map<String, String> headers) {
    final parts = <String>[];
    for (final entry in headers.entries) {
      final key = entry.key.toLowerCase();
      if (_keptHeaders.contains(key)) {
        parts.add('$key=${entry.value}');
      } else if (key == 'set-cookie') {
        parts.add('set-cookie=${_cookieNames(entry.value)}');
      }
    }
    return parts.join('; ');
  }

  /// Cookie values are session material. Keep the names only.
  static String _cookieNames(String header) {
    final names = <String>[];
    for (final piece in header.split(',')) {
      final name = piece.split(';').first.split('=').first.trim();
      if (name.isNotEmpty) names.add(name);
    }
    return names.join(',');
  }
}
