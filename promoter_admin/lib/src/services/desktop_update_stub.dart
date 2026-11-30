import 'package:flutter/widgets.dart';

bool get desktopUpdatesSupported => false;

/// Web and other non-IO targets do not self-update.
Future<void> promptForDesktopUpdate(
  GlobalKey<NavigatorState> navigatorKey,
) async {}

Future<void> checkDesktopUpdateNow(BuildContext context) async {}
