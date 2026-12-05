import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:promoter_admin/src/services/ma_fetch_log.dart';

/// Times one Discover lookup and shows each step in Xcode.
///
/// Flutter [print] is buffered when Xcode launches the Mac app, so the lines
/// often never appear. These go out through NSLog, which the Xcode console
/// shows immediately. The same lines are appended to `discover_timing.log`
/// beside the Metal Archives fetch log.
class DiscoverTiming {
  static DiscoverTiming? active;

  DiscoverTiming() {
    active = this;
    unawaited(_announceFile());
  }

  /// A step from Windows Metal Archives or another helper in this session.
  static void note(String message, {Duration? took}) {
    active?.event(message, took: took);
  }

  static const _channel = MethodChannel(
    'com.rdorn.open-metal-fest-admin/discover_timing',
  );

  final DateTime _started = DateTime.now();
  Future<void> _fileChain = Future<void>.value();

  /// [took] is how long this step itself ran. The leading number is time
  /// since this Discover started, so overlapping steps can be told apart.
  void event(String message, {Duration? took}) {
    try {
      final at = DateTime.now().difference(_started).inMilliseconds;
      final step = took == null ? '' : ' took ${took.inMilliseconds}ms';
      final line = '[DiscoverTiming] +${at}ms$step $message';
      // Do not write stderr or stdout. Flutter already owns those sinks on
      // the Mac app, and another write throws "StreamSink is bound to a stream",
      // which aborts the Discover request.
      developer.log(line, name: 'DiscoverTiming');
      if (Platform.isMacOS) {
        unawaited(
          _channel
              .invokeMethod<void>('log', line)
              .then<void>((_) {}, onError: (Object _) {}),
        );
      }
      _fileChain = _fileChain.then((_) => _append(line));
    } catch (_) {}
  }

  Future<T> track<T>(String label, Future<T> Function() work) async {
    final started = DateTime.now();
    event('start $label');
    try {
      final value = await work();
      event('end $label', took: DateTime.now().difference(started));
      return value;
    } catch (e) {
      event('fail $label ($e)', took: DateTime.now().difference(started));
      rethrow;
    }
  }

  Future<void> _announceFile() async {
    try {
      final path = (await _file()).path;
      event('writing $path');
    } catch (_) {}
  }

  Future<void> _append(String line) async {
    try {
      final target = await _file();
      await target.writeAsString('$line\n', mode: FileMode.append, flush: true);
    } catch (_) {}
  }

  static Future<File> _file() async {
    final sibling = await MaFetchLog.file();
    return File(
      '${sibling.parent.path}${Platform.pathSeparator}discover_timing.log',
    );
  }
}
