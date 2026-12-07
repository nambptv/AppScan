import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:network_info_plus/network_info_plus.dart';
import '../models/scanned_document.dart';

class WifiTransferSession {
  const WifiTransferSession({
    required this.url,
    required this.port,
    required this.pin,
    required this.documents,
  });

  final String url;
  final int port;
  final String? pin;
  final List<ScannedDocument> documents;
}

/// 100% offline local HTTP server for sharing selected PDFs over LAN / Wi-Fi.
/// Supports optional random 4-digit PIN protection and auto-shuts down on stop().
class WifiTransferService {
  HttpServer? _server;
  String? _activePin;
  List<ScannedDocument> _documents = const [];

  bool get isRunning => _server != null;
  String? get activePin => _activePin;

  Future<WifiTransferSession> start({
    required List<ScannedDocument> documents,
    required bool requirePin,
  }) async {
    await stop();
    if (documents.isEmpty) {
      throw ArgumentError('At least one document is required for Wi-Fi transfer.');
    }

    final ip = await _resolveLanIp();
    if (ip == null || ip.isEmpty) {
      throw const SocketException('No local Wi-Fi IPv4 address available.');
    }

    _documents = List.unmodifiable(documents);
    _activePin = requirePin ? _generatePin() : null;

    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: false);
    _server = server;
    server.listen(_handleRequest);

    return WifiTransferSession(
      url: 'http://$ip:${server.port}',
      port: server.port,
      pin: _activePin,
      documents: _documents,
    );
  }

  String? togglePin(bool enabled) {
    _activePin = enabled ? (_activePin ?? _generatePin()) : null;
    return _activePin;
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    _activePin = null;
    _documents = const [];
    if (s != null) {
      await s.close(force: true);
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final providedPin = request.uri.queryParameters['pin'];
      final pinOk = _activePin == null || providedPin == _activePin;

      if (path == '/' || path.isEmpty) {
        if (!pinOk) {
          _writeHtml(request, _buildPinPage(error: providedPin != null));
          return;
        }
        _writeHtml(request, _buildDownloadListPage(pin: _activePin));
        return;
      }

      if (path.startsWith('/download/')) {
        if (!pinOk) {
          request.response.statusCode = HttpStatus.forbidden;
          request.response.write('Invalid PIN');
          await request.response.close();
          return;
        }
        final id = path.substring('/download/'.length);
        final doc = _documents.where((d) => d.id == id).firstOrNull;
        if (doc == null) {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write('Document not found');
          await request.response.close();
          return;
        }
        final file = File(doc.pdfPath);
        if (!await file.exists()) {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write('PDF missing on device');
          await request.response.close();
          return;
        }
        final safeFilename = Uri.encodeComponent(
          doc.title.toLowerCase().endsWith('.pdf') ? doc.title : '${doc.title}.pdf',
        );
        request.response.headers.contentType = ContentType('application', 'pdf');
        request.response.headers.set(
          'Content-Disposition',
          "attachment; filename*=UTF-8''$safeFilename",
        );
        request.response.contentLength = await file.length();
        await request.response.addStream(file.openRead());
        await request.response.close();
        return;
      }

      request.response.statusCode = HttpStatus.notFound;
      request.response.write('Not found');
      await request.response.close();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  void _writeHtml(HttpRequest request, String html) {
    request.response.headers.contentType = ContentType.html;
    request.response.write(html);
    request.response.close();
  }

  String _buildPinPage({required bool error}) {
    final errHtml = error
        ? '<p style="color:#dc2626;font-size:14px;margin-bottom:12px;">Incorrect PIN / Sai mã PIN</p>'
        : '';
    return '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>DocSnap Wi-Fi Transfer</title>
  <style>
    body{font-family:system-ui,-apple-system,sans-serif;background:#f8fafc;color:#0f172a;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;padding:16px}
    .card{background:#fff;border-radius:16px;padding:28px;max-width:380px;width:100%;box-shadow:0 8px 30px rgba(15,23,42,.08);text-align:center}
    input{width:100%;box-sizing:border-box;font-size:24px;letter-spacing:8px;text-align:center;padding:12px;border:1px solid #cbd5e1;border-radius:12px;margin:12px 0}
    button{width:100%;background:#1a56db;color:#fff;border:0;border-radius:12px;padding:12px;font-size:16px;font-weight:600;cursor:pointer}
  </style>
</head>
<body>
  <div class="card">
    <h2 style="margin-top:0">DocSnap LAN Transfer</h2>
    <p style="color:#475569;font-size:14px">Enter the 4-digit PIN shown on your phone / Nhập mã PIN 4 số trên điện thoại</p>
    $errHtml
    <form method="GET" action="/">
      <input name="pin" type="tel" maxlength="4" pattern="[0-9]{4}" placeholder="••••" autofocus required />
      <button type="submit">Unlock / Mở khóa</button>
    </form>
  </div>
</body>
</html>
''';
  }

  String _buildDownloadListPage({String? pin}) {
    final esc = const HtmlEscape();
    final pinQuery = pin != null ? '?pin=$pin' : '';
    final items = _documents.map((doc) {
      final title = esc.convert(doc.title);
      final meta = '${doc.pageCount} pages • ${doc.formattedSize}';
      return '''
      <div class="item">
        <div>
          <div class="title">$title.pdf</div>
          <div class="meta">$meta</div>
        </div>
        <a class="btn" href="/download/${doc.id}$pinQuery">Download PDF</a>
      </div>
      ''';
    }).join('\n');

    return '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>DocSnap Wi-Fi Transfer</title>
  <style>
    body{font-family:system-ui,-apple-system,sans-serif;background:#f8fafc;color:#0f172a;margin:0;padding:24px}
    .wrap{max-width:680px;margin:0 auto}
    .header{margin-bottom:20px}
    .badge{display:inline-block;background:#dbeafe;color:#1e40af;font-size:12px;font-weight:600;padding:4px 10px;border-radius:999px}
    .item{background:#fff;border-radius:14px;padding:16px 20px;margin-bottom:12px;display:flex;align-items:center;justify-content:space-between;gap:12px;box-shadow:0 2px 10px rgba(15,23,42,.05)}
    .title{font-weight:600;font-size:15px;word-break:break-word}
    .meta{color:#64748b;font-size:13px;margin-top:4px}
    .btn{background:#1a56db;color:#fff;text-decoration:none;padding:10px 16px;border-radius:10px;font-size:14px;font-weight:600;white-space:nowrap}
  </style>
</head>
<body>
  <div class="wrap">
    <div class="header">
      <span class="badge">100% Offline LAN</span>
      <h1 style="margin:8px 0 4px">DocSnap Transfer</h1>
      <p style="color:#475569;margin:0">Click any file below to download directly over your local Wi-Fi.</p>
    </div>
    $items
  </div>
</body>
</html>
''';
  }

  Future<String?> _resolveLanIp() async {
    try {
      final wifiIp = await NetworkInfo().getWifiIP();
      if (wifiIp != null && wifiIp.isNotEmpty && wifiIp != '0.0.0.0') {
        return wifiIp;
      }
    } catch (_) {}

    // Fallback via NetworkInterface scan
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && _isPrivateIpv4(addr.address)) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  bool _isPrivateIpv4(String ip) {
    return ip.startsWith('192.168.') ||
        ip.startsWith('10.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(ip);
  }

  String _generatePin() {
    final rng = Random.secure();
    return (1000 + rng.nextInt(9000)).toString();
  }
}
