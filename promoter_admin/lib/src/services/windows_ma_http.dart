import 'dart:io';

import 'package:promoter_admin/src/services/platform_http.dart';

/// Metal Archives fetch through Windows `HttpWebRequest`.
///
/// This is the Windows counterpart of the Mac URLSession client: the operating
/// system's TLS stack, with the same allowlisted agent and headers. Dart's
/// own client is a different stack and Metal Archives answers it with HTTP 403.
class WindowsMaHttp {
  static String script({
    required String url,
    required String bodyPath,
    required String headerPath,
    int timeoutMs = 20000,
  }) {
    final quotedUrl = url.replaceAll("'", "''");
    final quotedBody = bodyPath.replaceAll("'", "''");
    final quotedHeaders = headerPath.replaceAll("'", "''");
    final userAgent = kMetalArchivesUserAgent.replaceAll("'", "''");
    final accept = kMetalArchivesHtmlHeaders['Accept']!.replaceAll("'", "''");
    final language = kMetalArchivesHtmlHeaders['Accept-Language']!.replaceAll(
      "'",
      "''",
    );
    final referer = kMetalArchivesReferer.replaceAll("'", "''");
    return '''
\$ProgressPreference = 'SilentlyContinue'
\$protocols = [Net.SecurityProtocolType]::Tls12
if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
  \$protocols = \$protocols -bor [Net.SecurityProtocolType]::Tls13
}
[Net.ServicePointManager]::SecurityProtocol = \$protocols
\$req = [System.Net.HttpWebRequest]::Create('$quotedUrl')
\$req.Method = 'GET'
\$req.UserAgent = '$userAgent'
\$req.Accept = '$accept'
\$req.Referer = '$referer'
\$req.Timeout = $timeoutMs
\$req.ReadWriteTimeout = $timeoutMs
\$req.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
\$req.Headers.Add('Accept-Language', '$language')
\$resp = \$null
try {
  \$resp = \$req.GetResponse()
} catch [System.Net.WebException] {
  \$resp = \$_.Exception.Response
  if (\$null -eq \$resp) {
    [Console]::Error.WriteLine(\$_.Exception.Message)
    exit 1
  }
}
try {
  \$code = [int]\$resp.StatusCode
  \$reader = New-Object System.IO.StreamReader(\$resp.GetResponseStream())
  [System.IO.File]::WriteAllText('$quotedBody', \$reader.ReadToEnd())
  \$reader.Close()
  \$lines = New-Object System.Collections.Generic.List[string]
  foreach (\$key in \$resp.Headers.AllKeys) {
    \$lines.Add("\$key=\$(\$resp.Headers[\$key])")
  }
  [System.IO.File]::WriteAllText('$quotedHeaders', (\$lines -join "`n"))
  \$resp.Close()
  exit \$code
} catch {
  [Console]::Error.WriteLine(\$_.Exception.Message)
  exit 1
}
''';
  }

  static Future<
    ({int? status, String body, Map<String, String> headers, String? error})
  >
  fetch(String url) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final dir = Directory.systemTemp.path;
    final sep = Platform.pathSeparator;
    final bodyFile = File('$dir${sep}omf-ma-$pid-$stamp.txt');
    final headerFile = File('$dir${sep}omf-ma-$pid-$stamp.hdr');
    final scriptFile = File('$dir${sep}omf-ma-$pid-$stamp.ps1');
    try {
      await scriptFile.writeAsString(
        script(url: url, bodyPath: bodyFile.path, headerPath: headerFile.path),
      );
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        scriptFile.path,
      ]);
      final body = await bodyFile.exists() ? await bodyFile.readAsString() : '';
      final headers = await _readHeaders(headerFile);
      final status = result.exitCode;
      if (status == 1 && body.isEmpty) {
        return (
          status: null,
          body: '',
          headers: headers,
          error: '${result.stderr}'.trim(),
        );
      }
      return (status: status, body: body, headers: headers, error: null);
    } catch (e) {
      return (
        status: null,
        body: '',
        headers: <String, String>{},
        error: e.toString(),
      );
    } finally {
      for (final file in [bodyFile, headerFile, scriptFile]) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    }
  }

  static Future<Map<String, String>> _readHeaders(File file) async {
    if (!await file.exists()) return const {};
    final headers = <String, String>{};
    for (final line in (await file.readAsString()).split('\n')) {
      final split = line.indexOf('=');
      if (split <= 0) continue;
      headers[line.substring(0, split).trim()] = line
          .substring(split + 1)
          .trim();
    }
    return headers;
  }
}
