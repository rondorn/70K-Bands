import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Cover Art Archive and the Internet Archive hosts it redirects to.
///
/// MusicBrainz has no logo. The chooser picture is a cover on one of these.
bool isCoverArtHost(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return host == 'coverartarchive.org' ||
      host.endsWith('.coverartarchive.org') ||
      host == 'archive.org' ||
      host.endsWith('.archive.org');
}

/// Windows system HTTP for Cover Art Archive.
///
/// Dart's TLS stack on Windows rejects the certificate Cover Art Archive
/// uses. HttpWebRequest uses the operating system's trust store, the same
/// way a browser does. Metal Archives keeps its own request path.
class WindowsSystemHttp {
  static int _seq = 0;

  static String script({
    required String url,
    required String bodyPath,
    required String headerPath,
    required String userAgent,
    required String accept,
    required bool binary,
    int timeoutMs = 20000,
  }) {
    final quotedUrl = url.replaceAll("'", "''");
    final quotedBody = bodyPath.replaceAll("'", "''");
    final quotedHeaders = headerPath.replaceAll("'", "''");
    final quotedAgent = userAgent.replaceAll("'", "''");
    final quotedAccept = accept.replaceAll("'", "''");
    final saveBody = binary
        ? '''
  \$stream = \$resp.GetResponseStream()
  \$ms = New-Object System.IO.MemoryStream
  \$stream.CopyTo(\$ms)
  \$stream.Close()
  [System.IO.File]::WriteAllBytes('$quotedBody', \$ms.ToArray())
  \$ms.Close()'''
        : '''
  \$reader = New-Object System.IO.StreamReader(\$resp.GetResponseStream(), [System.Text.Encoding]::UTF8)
  [System.IO.File]::WriteAllText('$quotedBody', \$reader.ReadToEnd())
  \$reader.Close()''';
    return '''
\$ProgressPreference = 'SilentlyContinue'
\$protocols = [Net.SecurityProtocolType]::Tls12
if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
  \$protocols = \$protocols -bor [Net.SecurityProtocolType]::Tls13
}
[Net.ServicePointManager]::SecurityProtocol = \$protocols
\$req = [System.Net.HttpWebRequest]::Create('$quotedUrl')
\$req.Method = 'GET'
\$req.UserAgent = '$quotedAgent'
\$req.Accept = '$quotedAccept'
\$req.AllowAutoRedirect = \$true
\$req.MaximumAutomaticRedirections = 10
\$req.Timeout = $timeoutMs
\$req.ReadWriteTimeout = $timeoutMs
\$req.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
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
$saveBody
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
  fetchText(
    String url, {
    required String userAgent,
    required String accept,
  }) async {
    final saved = await _run(
      url,
      userAgent: userAgent,
      accept: accept,
      binary: false,
    );
    final body = saved.bytes == null
        ? ''
        : utf8.decode(saved.bytes!, allowMalformed: true);
    return (
      status: saved.status,
      body: body,
      headers: saved.headers,
      error: saved.error,
    );
  }

  static Future<({int? status, Uint8List bytes, String? error})> fetchBytes(
    String url, {
    required String userAgent,
    required String accept,
  }) async {
    final saved = await _run(
      url,
      userAgent: userAgent,
      accept: accept,
      binary: true,
    );
    return (
      status: saved.status,
      bytes: saved.bytes ?? Uint8List(0),
      error: saved.error,
    );
  }

  static Future<
    ({
      int? status,
      Uint8List? bytes,
      Map<String, String> headers,
      String? error,
    })
  >
  _run(
    String url, {
    required String userAgent,
    required String accept,
    required bool binary,
  }) async {
    final stamp = '${DateTime.now().microsecondsSinceEpoch}-${pid}-${_seq++}';
    final dir = Directory.systemTemp.path;
    final sep = Platform.pathSeparator;
    final bodyFile = File('$dir${sep}omf-caa-$stamp.bin');
    final headerFile = File('$dir${sep}omf-caa-$stamp.hdr');
    final scriptFile = File('$dir${sep}omf-caa-$stamp.ps1');
    try {
      await scriptFile.writeAsString(
        script(
          url: url,
          bodyPath: bodyFile.path,
          headerPath: headerFile.path,
          userAgent: userAgent,
          accept: accept,
          binary: binary,
        ),
      );
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        scriptFile.path,
      ]);
      final bytes = await bodyFile.exists()
          ? await bodyFile.readAsBytes()
          : null;
      final headers = await _readHeaders(headerFile);
      final status = result.exitCode;
      if (status == 1 && (bytes == null || bytes.isEmpty)) {
        return (
          status: null,
          bytes: bytes,
          headers: headers,
          error: '${result.stderr}'.trim(),
        );
      }
      return (status: status, bytes: bytes, headers: headers, error: null);
    } catch (e) {
      return (
        status: null,
        bytes: null,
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
