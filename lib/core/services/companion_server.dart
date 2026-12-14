import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../features/player/player_controller.dart';

/// LAN transport with application-layer AES-256-GCM encryption.
/// The 256-bit pairing key is delivered only in the locally displayed QR code.
class CompanionServer {
  CompanionServer(this._playback);

  final PlaybackController _playback;
  final _cipher = AesGcm.with256bits();
  HttpServer? _server;
  Uint8List? _pairingKey;
  Timer? _pairingExpiry;
  final Set<String> _usedNonces = <String>{};
  String? _deviceToken;
  final Map<String, Map<String, dynamic>> _conversionJobs = {};

  bool get isRunning => _server != null;
  int get port => _server?.port ?? 47831;

  List<String> get localAddresses => NetworkInterface.listSync(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      ).expand((interface) => interface.addresses)
          .where((address) => !address.isLoopback)
          .map((address) => address.address)
          .toSet()
          .toList();

  String get pairingPayload {
    final host = localAddresses.first;
    final key = base64UrlEncode(_pairingKey!).replaceAll('=', '');
    return 'playit://pair?host=$host&port=$port&key=$key';
  }

  Future<void> start() async {
    if (_server != null) return;
    final addresses = localAddresses;
    if (addresses.isEmpty) {
      throw StateError('Connect this PC to a network before starting pairing.');
    }
    final random = Random.secure();
    _pairingKey = Uint8List.fromList(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );
    _usedNonces.clear();
    _deviceToken = null;
    _pairingExpiry = Timer(const Duration(minutes: 2), () {
      _pairingKey = null;
    });
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 47831, shared: false);
    _server!.listen(_handle, onError: (_) {});
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _pairingExpiry?.cancel();
    _pairingExpiry = null;
    _pairingKey = null;
    _usedNonces.clear();
    _deviceToken = null;
  }

  void revokeAllDevices() {
    _deviceToken = null;
  }

  Future<void> _handle(HttpRequest request) async {
    request.response.headers
      ..contentType = ContentType.json
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..set('X-Content-Type-Options', 'nosniff');

    try {
      if (request.method != 'POST' ||
          !const {'/api/pair', '/api/state', '/api/control', '/api/revoke'}
              .contains(request.uri.path)) {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'error': 'Not found'}));
        return;
      }

      final envelope = jsonDecode(await utf8.decoder.bind(request).join())
          as Map<String, dynamic>;
      final nonceText = envelope['nonce']?.toString() ?? '';
      if (nonceText.isEmpty || !_usedNonces.add(nonceText)) {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.write(jsonEncode({'error': 'Invalid or replayed request'}));
        return;
      }
      if (_usedNonces.length > 4096) _usedNonces.remove(_usedNonces.first);

      final key = _pairingKey;
      if (key == null) {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.write(jsonEncode({'error': 'Pairing session expired'}));
        return;
      }
      final body = await _decrypt(envelope, key);
      if (request.uri.path == '/api/pair') {
        if (_deviceToken != null || body['type'] != 'pair') {
          request.response.statusCode = HttpStatus.unauthorized;
          request.response.write(jsonEncode({'error': 'Pairing is unavailable'}));
          return;
        }
        _pairingExpiry?.cancel();
        _pairingKey = key;
        _deviceToken = _randomToken();
        await _writeEncrypted(request, {
          'token': _deviceToken,
          'name': 'Playit Desktop',
        }, key);
        return;
      }

      if (_deviceToken == null || body['token'] != _deviceToken) {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.write(jsonEncode({'error': 'Authentication required'}));
        return;
      }

      if (request.uri.path == '/api/state') {
        final state = _playback.state;
        await _writeEncrypted(request, {
          'connected': true,
          'playing': state.playing,
          'title': state.current?.title,
          'positionMs': state.position.inMilliseconds,
          'durationMs': state.duration.inMilliseconds,
          'volume': state.volume,
          'conversionJobs': _conversionJobs.values.map((job) => Map<String, dynamic>.from(job)..remove('outputBase64')).toList(),
        }, key);
      } else if (request.uri.path == '/api/control') {
        await _runCommand(body);
        await _writeEncrypted(request, {'ok': true}, key);
      } else if (request.uri.path == '/api/revoke') {
        _deviceToken = null;
        _pairingKey = null;
        _pairingExpiry?.cancel();
        await _writeEncrypted(request, {'ok': true}, key);
      }
    } catch (_) {
      request.response.statusCode = HttpStatus.badRequest;
      request.response.write(jsonEncode({'error': 'Invalid encrypted request'}));
    } finally {
      await request.response.close();
    }
  }

  Future<Map<String, dynamic>> _decrypt(
    Map<String, dynamic> envelope,
    List<int> key,
  ) async {
    final nonce = base64Url.decode(base64Url.normalize(envelope['nonce'] as String));
    final combined = base64Url.decode(
      base64Url.normalize(envelope['ciphertext'] as String),
    );
    if (nonce.length != 12 || combined.length < 16) {
      throw const FormatException('Invalid encrypted envelope');
    }
    final box = SecretBox(
      combined.sublist(0, combined.length - 16),
      nonce: nonce,
      mac: Mac(combined.sublist(combined.length - 16)),
    );
    final clear = await _cipher.decrypt(box, secretKey: SecretKey(key));
    return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  }

  Future<void> _writeEncrypted(
    HttpRequest request,
    Map<String, dynamic> value,
    List<int> key,
  ) async {
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode(value)),
      secretKey: SecretKey(key),
    );
    final combined = <int>[...box.cipherText, ...box.mac.bytes];
    request.response.write(jsonEncode({
      'nonce': base64UrlEncode(box.nonce).replaceAll('=', ''),
      'ciphertext': base64UrlEncode(combined).replaceAll('=', ''),
    }));
  }

  Future<void> _runCommand(Map<String, dynamic> body) async {
    switch (body['action']?.toString()) {
      case 'play': await _playback.play(); break;
      case 'pause': await _playback.pause(); break;
      case 'toggle': await _playback.toggle(); break;
      case 'next': await _playback.next(); break;
      case 'previous': await _playback.previous(); break;
      case 'stop': await _playback.stop(); break;
      case 'seek':
        final ms = (body['positionMs'] as num?)?.toInt();
        if (ms != null) await _playback.seek(Duration(milliseconds: ms.clamp(0, 604800000).toInt()));
        break;
      case 'volume':
        final value = (body['value'] as num?)?.toDouble();
        if (value != null) await _playback.setVolume(value.clamp(0, 100).toDouble());
        break;
      case 'seek':
        final ms = (body['positionMs'] as num?)?.toInt();
        if (ms != null) {
          await _playback.seek(Duration(
            milliseconds: ms.clamp(0, 7 * 24 * 60 * 60 * 1000).toInt(),
          ));
        }
        break;
      case 'volume':
        final value = (body['value'] as num?)?.toDouble();
        if (value != null) {
          await _playback.setVolume(value.clamp(0, 100).toDouble());
        }
        break;
      default: throw const FormatException('Unknown command');
    }
  }

  String _randomToken() => List<int>.generate(32, (_) => Random.secure().nextInt(256))
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
}
