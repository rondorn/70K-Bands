import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:promoter_admin/src/branding.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';

const desktopUpdateRepo = 'rondorn/70K-Bands';
const _userAgent = 'OpenMetalFestAdmin';
const macAppBundleName = 'Open Metal Fest Admin.app';
const macApplicationsDestination = '/Applications/$macAppBundleName';

/// Installed or published app version (`1.0.29` + build `1`).
///
/// `1.0.28` < `1.0.29`, and a higher build number is newer at the same name.
/// A churn letter is newer than the bare number and older than the next
/// number: `1.0.39` < `1.0.39A` < `1.0.39B` < `1.0.40`. The pubspec writes
/// the letter as `1.0.39-A`; the zip and the about line show `1.0.39A`.
class DesktopAppVersion implements Comparable<DesktopAppVersion> {
  const DesktopAppVersion(this.parts, this.build, [this.letter = '']);

  final List<int> parts;
  final int build;

  /// Empty, or one letter `A`–`Z`.
  final String letter;

  /// Numeric name, optional churn letter (`1.0.39`, `1.0.39A`, `1.0.39-A`).
  static const versionNamePattern = r'\d+(?:\.\d+)*(?:-?[A-Za-z])?';

  static final _nameParts = RegExp(r'^(\d+(?:\.\d+)*)(?:-?([A-Za-z]))?$');

  factory DesktopAppVersion.parse(String name, [String build = '0']) {
    final match = _nameParts.firstMatch(name.trim());
    final pieces = match == null
        ? const <int>[0]
        : match.group(1)!.split('.').map((part) => int.parse(part)).toList();
    final letter = (match?.group(2) ?? '').toUpperCase();
    return DesktopAppVersion(pieces, int.tryParse(build.trim()) ?? 0, letter);
  }

  int part(int index) => index < parts.length ? parts[index] : 0;

  String get label {
    final suffix = letter.isEmpty ? '' : letter;
    return '${parts.join('.')}$suffix ($build)';
  }

  static int _letterRank(String letter) {
    if (letter.isEmpty) return 0;
    final code = letter.toUpperCase().codeUnitAt(0);
    if (code < 65 || code > 90) return 0;
    return code - 64;
  }

  @override
  int compareTo(DesktopAppVersion other) {
    final count = parts.length > other.parts.length
        ? parts.length
        : other.parts.length;
    for (var i = 0; i < count; i++) {
      final delta = part(i) - other.part(i);
      if (delta != 0) return delta;
    }
    final letterDelta = _letterRank(letter) - _letterRank(other.letter);
    if (letterDelta != 0) return letterDelta;
    return build - other.build;
  }

  bool operator >(DesktopAppVersion other) => compareTo(other) > 0;
}

class DesktopUpdateOffer {
  const DesktopUpdateOffer({
    required this.version,
    required this.assetName,
    required this.downloadUrl,
  });

  final DesktopAppVersion version;
  final String assetName;
  final String downloadUrl;
}

class PreparedDesktopUpdate {
  const PreparedDesktopUpdate({
    required this.version,
    required this.payloadPath,
    required this.installPath,
  });

  /// macOS: the unpacked `.app`. Windows: the folder that contains the exe.
  final DesktopAppVersion version;
  final String payloadPath;

  /// macOS: destination `.app`. Windows: folder to copy into.
  final String installPath;
}

bool get desktopUpdatesSupported {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
  return Platform.isMacOS || Platform.isWindows;
}

String? macBundlePathFromExecutable(String executable) {
  const marker = '.app/Contents/MacOS/';
  final index = executable.indexOf(marker);
  if (index < 0) return null;
  return executable.substring(0, index + 4);
}

bool macBundleIsTranslocated(String bundlePath) {
  return bundlePath.contains('AppTranslocation');
}

/// Where a Mac update is installed. A translocated Downloads launch cannot
/// be replaced in place, so those installs go to Applications.
String macUpdateDestination(String executable) {
  final bundle = macBundlePathFromExecutable(executable);
  if (bundle == null || macBundleIsTranslocated(bundle)) {
    return macApplicationsDestination;
  }
  return bundle;
}

/// Pick the newest matching zip from a GitHub release JSON body.
DesktopUpdateOffer? desktopUpdateOfferFromReleaseJson(
  String body, {
  required bool windows,
  required DesktopAppVersion current,
}) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final assets = decoded['assets'];
  if (assets is! List) return null;

  final name = DesktopAppVersion.versionNamePattern;
  final pattern = windows
      ? RegExp('^omf-admin-windows-($name)_(\\d+)\\.zip\$')
      : RegExp('^omf-admin-macos-($name)_(\\d+)\\.zip\$');

  DesktopUpdateOffer? best;
  for (final asset in assets) {
    if (asset is! Map) continue;
    final name = '${asset['name'] ?? ''}';
    final match = pattern.firstMatch(name);
    if (match == null) continue;
    final url = '${asset['browser_download_url'] ?? ''}'.trim();
    if (url.isEmpty) continue;
    final version = DesktopAppVersion.parse(match.group(1)!, match.group(2)!);
    if (!(version > current)) continue;
    if (best == null || version > best.version) {
      best = DesktopUpdateOffer(
        version: version,
        assetName: name,
        downloadUrl: url,
      );
    }
  }
  return best;
}

/// Zip links found on a public release page.
class ReleasePageAssets {
  const ReleasePageAssets({this.offer, required this.sawZip});

  /// Newest zip newer than the running app, if one was linked.
  final DesktopUpdateOffer? offer;

  /// True when the page linked a platform zip at any version.
  final bool sawZip;
}

/// Same choice as [desktopUpdateOfferFromReleaseJson], read from public
/// release HTML. The tag page lazy-loads assets, so the zip link is on
/// `/releases/expanded_assets/<tag>`, not in the first HTML response.
ReleasePageAssets readReleasePageAssets(
  String html, {
  required bool windows,
  required DesktopAppVersion current,
  String repo = desktopUpdateRepo,
}) {
  final platform = windows ? 'windows' : 'macos';
  final pattern = RegExp(
    'releases/download/omf-admin-$platform/'
    '(omf-admin-$platform-(${DesktopAppVersion.versionNamePattern})_(\\d+)\\.zip)',
  );
  DesktopUpdateOffer? best;
  var sawZip = false;
  for (final match in pattern.allMatches(html)) {
    sawZip = true;
    final name = match.group(1)!;
    final version = DesktopAppVersion.parse(match.group(2)!, match.group(3)!);
    final url =
        'https://github.com/$repo/releases/download/'
        'omf-admin-$platform/$name';
    if (!(version > current)) continue;
    if (best == null || version > best.version) {
      best = DesktopUpdateOffer(
        version: version,
        assetName: name,
        downloadUrl: url,
      );
    }
  }
  return ReleasePageAssets(offer: best, sawZip: sawZip);
}

/// @nodoc
DesktopUpdateOffer? desktopUpdateOfferFromReleasePage(
  String html, {
  required bool windows,
  required DesktopAppVersion current,
  String repo = desktopUpdateRepo,
}) => readReleasePageAssets(
  html,
  windows: windows,
  current: current,
  repo: repo,
).offer;

Uri _releasePageUri(String tag) {
  return Uri.parse('https://github.com/$desktopUpdateRepo/releases/tag/$tag');
}

/// Asset list the Releases screen loads. Not counted against the anonymous
/// api.github.com limit of 60 requests per hour.
Uri _expandedAssetsUri(String tag) {
  return Uri.parse(
    'https://github.com/$desktopUpdateRepo/releases/expanded_assets/$tag',
  );
}

class DesktopUpdateRateLimited implements Exception {
  const DesktopUpdateRateLimited();
}

Future<DesktopUpdateOffer?> lookupDesktopUpdate({
  http.Client? client,
  DesktopAppVersion? current,
}) async {
  if (!desktopUpdatesSupported && current == null) return null;
  final info = current ?? await _currentVersion();
  final tag = Platform.isWindows ? 'omf-admin-windows' : 'omf-admin-macos';
  final windows = Platform.isWindows;
  if (client == null && windows) {
    return _lookupWindowsDesktopUpdate(tag, info);
  }
  final httpClient = client ?? http.Client();
  final closeClient = client == null;
  try {
    return await _lookupDesktopUpdateWithClient(
      httpClient,
      tag: tag,
      windows: windows,
      current: info,
    );
  } on StateError {
    rethrow;
  } catch (e) {
    throw StateError('Could not check GitHub for an update. $e');
  } finally {
    if (closeClient) httpClient.close();
  }
}

Future<DesktopUpdateOffer?> _lookupDesktopUpdateWithClient(
  http.Client httpClient, {
  required String tag,
  required bool windows,
  required DesktopAppVersion current,
}) async {
  final expanded = await _githubGet(httpClient, _expandedAssetsUri(tag));
  if (expanded.statusCode == 200) {
    final read = readReleasePageAssets(
      expanded.body,
      windows: windows,
      current: current,
    );
    if (read.sawZip) return read.offer;
  }

  final apiUri = Uri.parse(
    'https://api.github.com/repos/$desktopUpdateRepo/releases/tags/$tag',
  );
  final response = await _githubGet(
    httpClient,
    apiUri,
    accept: 'application/vnd.github+json',
  );
  if (response.statusCode == 200) {
    return desktopUpdateOfferFromReleaseJson(
      response.body,
      windows: windows,
      current: current,
    );
  }
  if (response.statusCode == 404) return null;
  if (response.statusCode == 403 || response.statusCode == 429) {
    final page = await _githubGet(httpClient, _releasePageUri(tag));
    if (page.statusCode == 200) {
      final read = readReleasePageAssets(
        page.body,
        windows: windows,
        current: current,
      );
      if (read.sawZip) return read.offer;
    }
    throw StateError(
      'GitHub update check is rate limited (HTTP ${response.statusCode}) '
      'and the release zip link could not be read.',
    );
  }
  throw StateError(
    'Could not check GitHub for an update (HTTP ${response.statusCode}).',
  );
}

Future<http.Response> _githubGet(
  http.Client client,
  Uri uri, {
  String accept = 'text/html',
}) {
  return client
      .get(uri, headers: {'Accept': accept, 'User-Agent': _userAgent})
      .timeout(const Duration(seconds: 20));
}

Future<DesktopUpdateOffer?> _lookupWindowsDesktopUpdate(
  String tag,
  DesktopAppVersion current,
) async {
  final expanded = await _windowsReleaseBody(_expandedAssetsUri(tag));
  if (expanded != null) {
    final read = readReleasePageAssets(
      expanded,
      windows: true,
      current: current,
    );
    if (read.sawZip) return read.offer;
  }
  final apiUri = Uri.parse(
    'https://api.github.com/repos/$desktopUpdateRepo/releases/tags/$tag',
  );
  try {
    final body = await _windowsReleaseBody(apiUri);
    if (body == null) return null;
    return desktopUpdateOfferFromReleaseJson(
      body,
      windows: true,
      current: current,
    );
  } on DesktopUpdateRateLimited {
    final html = await _windowsReleaseBody(_releasePageUri(tag));
    if (html != null) {
      final read = readReleasePageAssets(html, windows: true, current: current);
      if (read.sawZip) return read.offer;
    }
    throw StateError(
      'GitHub update check is rate limited and the release zip link '
      'could not be read.',
    );
  }
}

/// Windows Dart TLS does not use the certificate store the browser uses.
/// PowerShell does, so the update check follows the same trust as that browser.
Future<String?> _windowsReleaseBody(Uri uri) async {
  final file = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}omf-release-$pid.json',
  );
  if (await file.exists()) await file.delete();
  final saved = await _windowsSaveUrl(
    uri.toString(),
    file.path,
    timeoutSeconds: 25,
  );
  if (saved.exitCode == 404) return null;
  if (saved.exitCode == 403 || saved.exitCode == 429) {
    throw const DesktopUpdateRateLimited();
  }
  if (saved.exitCode != 0 || !await file.exists()) {
    final detail = saved.error.isEmpty ? 'code ${saved.exitCode}' : saved.error;
    throw StateError('Could not check GitHub for an update. $detail');
  }
  final body = (await file.readAsString()).trim();
  if (body.isEmpty) {
    throw StateError('Could not check GitHub for an update.');
  }
  return body.startsWith('\uFEFF') ? body.substring(1) : body;
}

class _WindowsUrlSave {
  const _WindowsUrlSave(this.exitCode, this.error);

  final int exitCode;
  final String error;
}

Future<_WindowsUrlSave> _windowsSaveUrl(
  String url,
  String outPath, {
  required int timeoutSeconds,
}) async {
  final script = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}omf-fetch-$pid.ps1',
  );
  final quotedUrl = url.replaceAll("'", "''");
  final quotedOut = outPath.replaceAll("'", "''");
  await script.writeAsString('''
\$ProgressPreference = 'SilentlyContinue'
\$protocols = [Net.SecurityProtocolType]::Tls12
if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
  \$protocols = \$protocols -bor [Net.SecurityProtocolType]::Tls13
}
[Net.ServicePointManager]::SecurityProtocol = \$protocols
\$headers = @{ Accept = 'application/vnd.github+json'; 'User-Agent' = '$_userAgent' }
try {
  Invoke-WebRequest -UseBasicParsing -TimeoutSec $timeoutSeconds -Headers \$headers -Uri '$quotedUrl' -OutFile '$quotedOut'
  exit 0
} catch {
  \$response = \$_.Exception.Response
  if (\$null -ne \$response) {
    [Console]::Error.WriteLine(\$_.Exception.Message)
    exit [int]\$response.StatusCode
  }
  [Console]::Error.WriteLine(\$_.Exception.Message)
  exit 1
}
''');
  final result = await Process.run('powershell', [
    '-NoProfile',
    '-NonInteractive',
    '-ExecutionPolicy',
    'Bypass',
    '-File',
    script.path,
  ]);
  return _WindowsUrlSave(result.exitCode, '${result.stderr}'.trim());
}

Future<DesktopAppVersion> _currentVersion() async {
  final info = await PackageInfo.fromPlatform();
  return DesktopAppVersion.parse(info.version, info.buildNumber);
}

/// Download the zip and unpack it. Throws on failure. [onProgress] receives
/// 0..1, or null when the server omits the size.
Future<PreparedDesktopUpdate> prepareDesktopUpdate(
  DesktopUpdateOffer offer, {
  void Function(double? progress)? onProgress,
  bool Function()? isCancelled,
}) async {
  final root = await Directory.systemTemp.createTemp('omf-update-');
  final zip = File('${root.path}/${offer.assetName}');
  await _download(
    offer.downloadUrl,
    zip,
    onProgress: onProgress,
    isCancelled: isCancelled,
  );
  if (isCancelled?.call() == true) {
    throw const DesktopUpdateCancelled();
  }
  final unpacked = Directory('${root.path}/unpacked');
  await unpacked.create();
  await _unzip(zip.path, unpacked.path);
  if (isCancelled?.call() == true) {
    throw const DesktopUpdateCancelled();
  }
  if (Platform.isMacOS) {
    if (macBundlePathFromExecutable(Platform.resolvedExecutable) == null) {
      throw StateError(
        'Updates can only be installed from the downloaded app.',
      );
    }
    final app = Directory('${unpacked.path}/$macAppBundleName');
    if (!await app.exists()) {
      throw StateError('The update did not contain $macAppBundleName.');
    }
    return PreparedDesktopUpdate(
      version: offer.version,
      payloadPath: app.path,
      installPath: macUpdateDestination(Platform.resolvedExecutable),
    );
  }
  final exe = File('${unpacked.path}/promoter_admin.exe');
  if (!await exe.exists()) {
    throw StateError('The update did not contain promoter_admin.exe.');
  }
  final installDir = File(Platform.resolvedExecutable).parent.path;
  return PreparedDesktopUpdate(
    version: offer.version,
    payloadPath: unpacked.path,
    installPath: installDir,
  );
}

const macDragInstallFolderName = 'Open Metal Fest Admin Update';

String macDragInstallDirectory(String home) {
  return '$home/Downloads/$macDragInstallFolderName';
}

const macDragInstallNoteName = 'Drag onto Applications.txt';

const macDragInstallSteps =
    'This app has closed so macOS can replace it.\n\n'
    '1. Drag Open Metal Fest Admin onto Applications.\n'
    '2. If macOS asks to replace the app, choose Replace.\n'
    '3. Open Open Metal Fest Admin from Applications.\n\n'
    'Do not open the copy that is still in Downloads.';

/// Expand the downloaded app into Downloads and open that folder in Finder.
/// Sandbox sets HOME to the app container. The real Downloads folder is elsewhere.
String? homeDirectoryFromIdP(String line) {
  final parts = line.trim().split(':');
  if (parts.length < 9) return null;
  final home = parts[8].trim();
  if (!home.startsWith('/')) return null;
  return home;
}

Future<String> macRealHomeDirectory() async {
  try {
    const channel = MethodChannel(
      'com.rdorn.open-metal-fest-admin/desktop_update',
    );
    final home = await channel.invokeMethod<String>('realHomeDirectory');
    if (home != null && home.startsWith('/Users/')) return home;
  } catch (_) {}
  final id = await Process.run('/usr/bin/id', ['-P']);
  final home = homeDirectoryFromIdP('${id.stdout}');
  if (id.exitCode == 0 && home != null) return home;
  throw StateError('Could not find your Downloads folder.');
}

Future<String> stageMacDragInstall(String sourceApp) async {
  final home = await macRealHomeDirectory();
  final folder = macDragInstallDirectory(home);
  final appDest = '$folder/$macAppBundleName';
  await Process.run('/bin/rm', ['-rf', folder]);
  await Directory(folder).create(recursive: true);
  final copied = await Process.run('/usr/bin/ditto', [
    '--norsrc',
    '--noextattr',
    sourceApp,
    appDest,
  ]);
  if (copied.exitCode != 0) {
    throw StateError('Could not prepare the update in Downloads.');
  }
  if (!await Directory('$appDest/Contents/MacOS').exists()) {
    throw StateError('The update did not contain an app.');
  }
  await Process.run('/usr/bin/xattr', ['-cr', appDest]);
  await File(
    '$folder/$macDragInstallNoteName',
  ).writeAsString(macDragInstallSteps);
  final link = await Process.run('/bin/ln', [
    '-sfn',
    '/Applications',
    '$folder/Applications',
  ]);
  await revealInFinder(folder);
  if (link.exitCode != 0) {
    await revealInFinder('/Applications');
  }
  return folder;
}

Future<void> revealInFinder(String folder) async {
  try {
    const channel = MethodChannel(
      'com.rdorn.open-metal-fest-admin/desktop_update',
    );
    await channel.invokeMethod<void>('revealFolder', folder);
    return;
  } on MissingPluginException {
    // Fall through to the open command.
  } on PlatformException catch (error) {
    final message = error.message?.trim() ?? '';
    throw StateError(
      message.isEmpty ? 'Could not open the update in Finder.' : message,
    );
  }
  final opened = await Process.run('/usr/bin/open', [folder]);
  if (opened.exitCode != 0) {
    throw StateError(
      'The update is in $folder. Drag the app onto Applications.',
    );
  }
}

/// Leave the .app bundle so Finder can replace it. A running app cannot be replaced.
Future<void> quitMacApp() async {
  try {
    const channel = MethodChannel(
      'com.rdorn.open-metal-fest-admin/desktop_update',
    );
    await channel.invokeMethod<void>('quitApp');
  } catch (_) {}
  exit(0);
}

/// Quit this process after the new Windows files are in place, then open them.
Future<void> relaunchIntoDesktopUpdate(PreparedDesktopUpdate update) async {
  if (Platform.isWindows) {
    if (!await _directoryIsWritable(update.installPath)) {
      throw StateError(
        'This folder is not writable, so the update cannot replace the app. '
        'Move the app to a folder you can write to and try again.',
      );
    }
    final script = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}omf-update-$pid.ps1',
    );
    await script.writeAsString(windowsInstallHelperScript());
    final result = await Process.run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-File',
      script.path,
      '-WaitPid',
      '$pid',
      '-Source',
      update.payloadPath,
      '-Dest',
      update.installPath,
    ]);
    if (result.exitCode != 0) {
      final detail = '${result.stderr}'.trim();
      throw StateError(detail.isEmpty ? 'The update did not install.' : detail);
    }
    exit(0);
  }

  throw StateError('This Mac update is installed from Finder.');
}

/// Moves the running files aside, copies the new tree in, then starts it.
///
/// Windows lets a running exe be renamed, so the swap happens before this
/// process exits. Copy-Item onto the live folder fails and leaves the old app.
String windowsInstallHelperScript() => r'''
param(
  [int]$WaitPid,
  [string]$Source,
  [string]$Dest
)
$ErrorActionPreference = 'Stop'
$log = Join-Path $env:TEMP 'omf-update-last.log'
function Log($message) {
  Add-Content -LiteralPath $log -Value ("{0} {1}" -f (Get-Date -Format o), $message)
}
$backup = Join-Path $env:TEMP "omf-previous-$WaitPid"
if (Test-Path -LiteralPath $backup) {
  Remove-Item -LiteralPath $backup -Recurse -Force
}
New-Item -ItemType Directory -Path $backup | Out-Null

function Move-Aside($from, $to) {
  New-Item -ItemType Directory -Force -Path $to | Out-Null
  Get-ChildItem -LiteralPath $from -Force | ForEach-Object {
    $target = Join-Path $to $_.Name
    if ($_.PSIsContainer) {
      Move-Aside $_.FullName $target
      if (Test-Path -LiteralPath $_.FullName) {
        Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
      }
    } else {
      $moved = $false
      for ($i = 0; $i -lt 20 -and -not $moved; $i++) {
        try {
          Move-Item -LiteralPath $_.FullName -Destination $target -Force -ErrorAction Stop
          $moved = $true
        } catch {
          Start-Sleep -Milliseconds 300
        }
      }
      if (-not $moved) { throw "Could not move $($_.Name)" }
    }
  }
}

function Restore-Backup {
  if (-not (Test-Path -LiteralPath $backup)) { return }
  Get-ChildItem -LiteralPath $Dest -Force -ErrorAction SilentlyContinue | ForEach-Object {
    Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
  }
  Move-Aside $backup $Dest
}

try {
  Log "move $Dest aside"
  Move-Aside $Dest $backup
  Log "copy $Source"
  & robocopy $Source $Dest /E /R:5 /W:1 /NFL /NDL /NJH /NJS /NP
  $code = $LASTEXITCODE
  if ($code -ge 8) { throw "Could not copy the update (robocopy $code)." }
  $exe = Join-Path $Dest 'promoter_admin.exe'
  if (-not (Test-Path -LiteralPath $exe)) {
    throw 'The update did not contain promoter_admin.exe.'
  }
  Log "start $exe"
  Start-Process -FilePath $exe -WorkingDirectory $Dest
  Log 'started'
  exit 0
} catch {
  Log "failed: $($_.Exception.Message)"
  try { Restore-Backup } catch { Log "restore failed: $($_.Exception.Message)" }
  [Console]::Error.WriteLine($_.Exception.Message)
  exit 1
}
''';

Future<void> _removeMacInstallLeftovers() async {
  if (!Platform.isMacOS) return;
  final bundle = macBundlePathFromExecutable(Platform.resolvedExecutable);
  if (bundle == null) return;
  for (final suffix in const ['.previous', '.updating']) {
    await Process.run('/bin/rm', ['-rf', '$bundle$suffix']);
  }
}

Future<bool> _directoryIsWritable(String path) async {
  final probe = File('$path/.omf-update-probe-$pid');
  try {
    await probe.writeAsString('ok');
  } catch (_) {
    return false;
  }
  try {
    await probe.delete();
  } catch (_) {}
  return true;
}

Future<void> _download(
  String url,
  File dest, {
  void Function(double? progress)? onProgress,
  bool Function()? isCancelled,
}) async {
  if (Platform.isWindows) {
    final saved = await _windowsSaveUrl(url, dest.path, timeoutSeconds: 180);
    final size = await dest.exists() ? await dest.length() : 0;
    if (saved.exitCode == 0 && size > 0) {
      onProgress?.call(1);
      return;
    }
    final detail = saved.error.isEmpty ? 'code ${saved.exitCode}' : saved.error;
    throw StateError('Download failed. $detail');
  }
  final client = http.Client();
  IOSink? sink;
  try {
    final request = http.Request('GET', Uri.parse(url));
    request.headers['User-Agent'] = _userAgent;
    final response = await client
        .send(request)
        .timeout(const Duration(minutes: 2));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Download failed (HTTP ${response.statusCode}).');
    }
    final total = response.contentLength;
    var received = 0;
    sink = dest.openWrite();
    await for (final chunk in response.stream) {
      if (isCancelled?.call() == true) {
        throw const DesktopUpdateCancelled();
      }
      sink.add(chunk);
      received += chunk.length;
      if (total == null || total <= 0) {
        onProgress?.call(null);
      } else {
        onProgress?.call(received / total);
      }
    }
    await sink.flush();
    await sink.close();
    sink = null;
  } finally {
    if (sink != null) {
      await sink.close();
    }
    client.close();
  }
}

Future<void> _unzip(String zipPath, String destination) async {
  if (Platform.isMacOS) {
    final result = await Process.run('ditto', [
      '-x',
      '-k',
      zipPath,
      destination,
    ]);
    if (result.exitCode != 0) {
      throw StateError('Could not unpack the update.');
    }
    return;
  }
  final result = await Process.run('powershell', [
    '-NoProfile',
    '-Command',
    "Expand-Archive -LiteralPath '${zipPath.replaceAll("'", "''")}' "
        "-DestinationPath '${destination.replaceAll("'", "''")}' -Force",
  ]);
  if (result.exitCode != 0) {
    throw StateError('Could not unpack the update.');
  }
}

class DesktopUpdateCancelled implements Exception {
  const DesktopUpdateCancelled();
}

Future<void> promptForDesktopUpdate(
  GlobalKey<NavigatorState> navigatorKey,
) async {
  if (!desktopUpdatesSupported) return;
  if (Platform.isMacOS &&
      macBundlePathFromExecutable(Platform.resolvedExecutable) == null) {
    return;
  }
  unawaited(_removeMacInstallLeftovers());
  // Start the GitHub version lookup immediately so it overlaps first paint
  // and Dropbox/workspace bootstrap instead of waiting for them.
  final offerFuture = lookupDesktopUpdate();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_promptWhenReady(navigatorKey, offerFuture));
  });
}

/// Manual check from Settings. Shows a dialog when already up to date.
Future<void> checkDesktopUpdateNow(BuildContext context) async {
  if (!desktopUpdatesSupported) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Updates are only available on Mac and Windows desktop builds.',
          ),
        ),
      );
    }
    return;
  }
  if (Platform.isMacOS &&
      macBundlePathFromExecutable(Platform.resolvedExecutable) == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Open the installed app from Applications to check for updates.',
          ),
        ),
      );
    }
    return;
  }
  unawaited(_removeMacInstallLeftovers());
  await _runUpdatePrompt(context, lookupDesktopUpdate(), notifyIfCurrent: true);
}

Future<void> _promptWhenReady(
  GlobalKey<NavigatorState> navigatorKey,
  Future<DesktopUpdateOffer?> offerFuture,
) async {
  for (var attempt = 0; attempt < 40; attempt++) {
    final context = navigatorKey.currentContext;
    if (context != null && context.mounted) {
      await _runUpdatePrompt(context, offerFuture);
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

Future<void> _runUpdatePrompt(
  BuildContext context,
  Future<DesktopUpdateOffer?> offerFuture, {
  bool notifyIfCurrent = false,
}) async {
  final DesktopUpdateOffer? offer;
  try {
    offer = await offerFuture;
  } catch (e) {
    if (context.mounted) {
      await _showUpdateError(context, e, title: 'Update check failed');
    }
    return;
  }
  if (!context.mounted) return;
  if (offer == null) {
    if (notifyIfCurrent) {
      final current = await _currentVersion();
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.panel,
          title: const Text('Up to date'),
          content: Text(
            'You already have the latest version of ${AppBrand.name} '
            '(${current.label}).',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
    return;
  }
  final ready = offer;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.panel,
      title: const Text('Update available'),
      content: Text(
        'Version ${ready.version.label} of ${AppBrand.name} is ready to install.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Update'),
        ),
      ],
    ),
  );
  if (accepted != true || !context.mounted) return;

  final cancelled = ValueNotifier(false);
  final progress = ValueNotifier<double?>(null);
  final shown = Completer<void>();
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      if (!shown.isCompleted) shown.complete();
      return AlertDialog(
        backgroundColor: AppColors.panel,
        title: const Text('Downloading update'),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (context, value, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(value: value, color: AppColors.accent),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelled.value = true;
              Navigator.pop(dialogContext);
            },
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );
  await shown.future;

  PreparedDesktopUpdate prepared;
  try {
    prepared = await prepareDesktopUpdate(
      ready,
      onProgress: (value) => progress.value = value,
      isCancelled: () => cancelled.value,
    );
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await dialog;
  } on DesktopUpdateCancelled {
    return;
  } catch (e) {
    if (cancelled.value) return;
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      await dialog;
      if (context.mounted) await _showUpdateError(context, e);
    }
    return;
  }
  if (!context.mounted) return;

  if (Platform.isMacOS) {
    await _finishMacDragInstall(context, prepared);
    return;
  }

  final relaunch = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.panel,
      title: const Text('Update ready'),
      content: Text(
        'Relaunch ${AppBrand.name} to finish installing version ${ready.version.label}.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Relaunch'),
        ),
      ],
    ),
  );
  if (relaunch != true || !context.mounted) return;
  final installing = Completer<void>();
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        if (!installing.isCompleted) installing.complete();
        return AlertDialog(
          backgroundColor: AppColors.panel,
          title: const Text('Installing update'),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(color: AppColors.accent),
              SizedBox(height: 16),
              Text('The new version will open, then this copy will close.'),
            ],
          ),
        );
      },
    ),
  );
  await installing.future;
  try {
    await relaunchIntoDesktopUpdate(prepared);
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      await _showUpdateError(context, e);
    }
  }
}

Future<void> _finishMacDragInstall(
  BuildContext context,
  PreparedDesktopUpdate prepared,
) async {
  final preparing = Completer<void>();
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        if (!preparing.isCompleted) preparing.complete();
        return const AlertDialog(
          backgroundColor: AppColors.panel,
          title: Text('Preparing update'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(color: AppColors.accent),
              SizedBox(height: 16),
              Text(
                'Finder will open, then this app will close so you can replace it.',
              ),
            ],
          ),
        );
      },
    ),
  );
  await preparing.future;
  try {
    await stageMacDragInstall(prepared.payloadPath);
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      await _showUpdateError(context, e);
    }
    return;
  }
  await quitMacApp();
}

Future<void> _showUpdateError(
  BuildContext context,
  Object error, {
  String title = 'Update failed',
}) {
  var message = error is StateError ? error.message : '$error';
  message = message.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (message.length > 400) {
    message = '${message.substring(0, 400)}…';
  }
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.panel,
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
