import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../features/player/player_controller.dart';

/// LAN-only companion API. Pairing is enabled only while the user opens the
/// Companion screen. A one-time code is exchanged for a revocable bearer token.
class CompanionServer {
  CompanionServer(this._playback);

  final PlaybackController _playback;
  HttpServer? _server;
  String? _pairingCode;
  Timer? _pairingExpiry;
  final Map<String, int> _failedAttempts = <String, int>{};
  final Set<String> _tokens = <String>{};

  bool get isRunning => _server != null;
  String? get pairingCode => _pairingCode;
  int get port => _server?.port ?? 47831;

  List<String> get localAddresses => NetworkInterface.listSync(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      ).expand((interface) => interface.addresses).map((address) => address.address).toSet().toList();

  String get pairingPayload {
    final host = localAddresses.first;
    return 'playit://pair?host=$host&port=$port&code=$_pairingCode';
  }

  Future<void> start() async {
    if (_server != null) return;
    _pairingCode = (100000 + Random.secure().nextInt(900000)).toString();
    _failedAttempts.clear();
    if (localAddresses.isEmpty) {
      _pairingCode = null;
      throw StateError('Connect this PC to a network before starting pairing.');
    }
    _pairingExpiry = Timer(const Duration(minutes: 2), () => _pairingCode = null);
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 47831, shared: false);
    _server!.listen(_handle, onError: (_) {});
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _pairingExpiry?.cancel();
    _pairingExpiry = null;
    _pairingCode = null;
    _failedAttempts.clear();
    _tokens.clear();
  }

  void revokeAllDevices() => _tokens.clear();

  Future<void> _handle(HttpRequest request) async {
    request.response.headers.contentType = ContentType.json;
    request.response.headers
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..set('X-Content-Type-Options', 'nosniff');

    try {
      if (request.method == 'POST' && request.uri.path == '/api/pair') {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>;
        final supplied = body['code']?.toString() ?? '';
        final remote = request.connectionInfo?.remoteAddress.address ?? 'unknown';
        final attempts = _failedAttempts[remote] ?? 0;
        if (attempts >= 5) {
          request.response.statusCode = HttpStatus.tooManyRequests;
          request.response.write(jsonEncode({'error': 'Too many pairing attempts. Restart pairing on the PC.'}));
        } else if (_pairingCode == null || supplied != _pairingCode) {
          _failedAttempts[remote] = attempts + 1;
          request.response.statusCode = HttpStatus.unauthorized;
          request.response.write(jsonEncode({'error': 'Invalid or expired pairing code'}));
        } else {
          _pairingExpiry?.cancel();
          _pairingCode = null; // one-time use
          final token = _randomToken();
          _tokens.add(token);
          request.response.write(jsonEncode({'token': token, 'name': 'Playit Desktop'}));
        }
      } else if (!_authorized(request)) {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.write(jsonEncode({'error': 'Authentication required'}));
      } else if (request.method == 'GET' && request.uri.path == '/api/state') {
        final state = _playback.state;
        request.response.write(jsonEncode({
          'connected': true,
          'playing': state.playing,
          'title': state.current?.title,
          'positionMs': state.position.inMilliseconds,
          'durationMs': state.duration.inMilliseconds,
          'volume': state.volume,
        }));
      } else if (request.method == 'POST' && request.uri.path == '/api/control') {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>;
        await _runCommand(body);
        request.response.write(jsonEncode({'ok': true}));
      } else if (request.method == 'POST' && request.uri.path == '/api/revoke') {
        final auth = request.headers.value(HttpHeaders.authorizationHeader)!;
        _tokens.remove(auth.substring(7));
        request.response.write(jsonEncode({'ok': true}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'error': 'Not found'}));
      }
    } catch (_) {
      request.response.statusCode = HttpStatus.badRequest;
      request.response.write(jsonEncode({'error': 'Invalid request'}));
    } finally {
      await request.response.close();
    }
  }

  bool _authorized(HttpRequest request) {
    final value = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    if (!value.startsWith('Bearer ')) return false;
    return _tokens.contains(value.substring(7));
  }

  Future<void> _runCommand(Map<String, dynamic> body) async {
    final action = body['action']?.toString();
    switch (action) {
      case 'play': await _playback.play(); break;
      case 'pause': await _playback.pause(); break;
      case 'toggle': await _playback.toggle(); break;
      case 'next': await _playback.next(); break;
      case 'previous': await _playback.previous(); break;
      case 'stop': await _playback.stop(); break;
      case 'seek':
        final ms = (body['positionMs'] as num?)?.toInt();
        if (ms != null) await _playback.seek(Duration(milliseconds: ms.clamp(0, 7 * 24 * 60 * 60 * 1000).toInt()));
        break;
      case 'volume':
        final value = (body['value'] as num?)?.toDouble();
        if (value != null) await _playback.setVolume(value.clamp(0, 100).toDouble());
        break;
      default: throw const FormatException('Unknown command');
    }
  }

  String _randomToken() {
    final random = Random.secure();
    return List<int>.generate(32, (_) => random.nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  }
}
