import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:path/path.dart' as p;

import '../../core/constants/formats.dart';
import '../../core/services/ffmpeg_service.dart';
import '../../shared/models/convert_job.dart';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../features/player/player_controller.dart';

/// LAN transport with application-layer AES-256-GCM encryption.
/// The 256-bit pairing key is delivered only in the locally displayed QR code.
class CompanionServer {
  CompanionServer(this._playback);

  final PlaybackController _playback;
  final _cipher = AesGcm.with256bits();
  final List<HttpServer> _servers = <HttpServer>[];
  Uint8List? _pairingKey;
  Timer? _pairingExpiry;
  final Set<String> _usedNonces = <String>{};
  List<String> _localAddresses = <String>[];
  String? _deviceToken;
  final Map<String, Map<String, dynamic>> _conversionJobs = {};
  final Map<String, StreamSubscription<ConvertJob>> _conversionSubscriptions = {};
  final Map<String, Directory> _conversionDirectories = {};
  final FfmpegService _ffmpeg = FfmpegService();

  bool get isRunning => _servers.isNotEmpty;
  int get port => _servers.isNotEmpty ? _servers.first.port : 47831;

  List<String> get localAddresses => List.unmodifiable(_localAddresses);

  String get pairingPayload {
    final host = localAddresses.first;
    final key = base64UrlEncode(_pairingKey!).replaceAll('=', '');
    return 'playit://pair?host=$host&port=$port&key=$key';
  }

  Future<void> start() async {
    if (_servers.isNotEmpty) return;
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    final addresses = interfaces
        .expand((interface) => interface.addresses)
        .where((address) => _isPrivateIpv4(address.address))
        .toList();
    if (addresses.isEmpty) {
      throw StateError('Connect this PC to a private IPv4 network before starting pairing.');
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
    try {
      for (final address in addresses) {
        try {
          final server = await HttpServer.bind(address, 47831, shared: false);
          _servers.add(server);
          _localAddresses.add(address.address);
          server.listen(_handle, onError: (_) {});
        } on SocketException {
          // Another local service may already own this address/port. Keep other
          // private interfaces available rather than binding to all interfaces.
        }
      }
      if (_servers.isEmpty) {
        throw StateError('Could not bind the pairing service to a private network interface.');
      }
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  Future<void> stop() async {
    final servers = List<HttpServer>.from(_servers);
    _servers.clear();
    await Future.wait(servers.map((server) => server.close(force: true)));
    _pairingExpiry?.cancel();
    _pairingExpiry = null;
    _pairingKey = null;
    _localAddresses = <String>[];
    _usedNonces.clear();
    _deviceToken = null;
    _cleanupConversions();
  }

  void revokeAllDevices() {
    _deviceToken = null;
    _pairingKey = null;
    _pairingExpiry?.cancel();
    _pairingExpiry = null;
    _cleanupConversions();
  }

  void _cleanupConversions() {
    for (final subscription in _conversionSubscriptions.values) {
      unawaited(subscription.cancel());
    }
    for (final id in _conversionSubscriptions.keys.toList()) {
      _ffmpeg.cancel(id);
    }
    _conversionSubscriptions.clear();
    _conversionJobs.clear();
    for (final directory in _conversionDirectories.values) {
      unawaited(directory.delete(recursive: true).then<void>((_) {}).catchError((_) {}));
    }
    _conversionDirectories.clear();
  }

  Future<void> _handle(HttpRequest request) async {
    request.response.headers
      ..contentType = ContentType.json
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..set('X-Content-Type-Options', 'nosniff');

    try {
      final remoteAddress = request.connectionInfo?.remoteAddress.address ?? '';
      if (!_isPrivateIpv4(remoteAddress)) {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.write(jsonEncode({'error': 'Private network access only'}));
        return;
      }
      if (request.contentLength > 80 * 1024 * 1024) {
        request.response.statusCode = 413;
        request.response.write(jsonEncode({'error': 'Request exceeds the transfer limit'}));
        return;
      }
      if (request.method != 'POST' ||
          !const {'/api/pair', '/api/state', '/api/control', '/api/revoke', '/api/convert/start', '/api/convert/status', '/api/convert/cancel', '/api/convert/result'}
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
      } else if (request.uri.path == '/api/convert/start') {
        final result = await _startRemoteConversion(body);
        await _writeEncrypted(request, result, key);
      } else if (request.uri.path == '/api/convert/status') {
        final id = body['jobId']?.toString() ?? '';
        final job = _conversionJobs[id];
        if (job == null) throw const FormatException('Conversion job not found');
        await _writeEncrypted(request, Map<String, dynamic>.from(job)..remove('outputPath'), key);
      } else if (request.uri.path == '/api/convert/cancel') {
        final id = body['jobId']?.toString() ?? '';
        _ffmpeg.cancel(id);
        await _conversionSubscriptions.remove(id)?.cancel();
        _conversionJobs[id] = {...?_conversionJobs[id], 'status': 'cancelled', 'message': 'Cancelled'};
        await _writeEncrypted(request, {'ok': true}, key);
      } else if (request.uri.path == '/api/convert/result') {
        final id = body['jobId']?.toString() ?? '';
        final job = _conversionJobs[id];
        final outputPath = job?['outputPath']?.toString();
        if (job == null || job['status'] != 'completed' || outputPath == null) {
          throw const FormatException('Converted file is not ready');
        }
        final outputFile = File(outputPath);
        if (!await outputFile.exists()) throw const FormatException('Converted file is missing');
        final outputBytes = await outputFile.readAsBytes();
        if (outputBytes.length > 36 * 1024 * 1024) {
          throw const FormatException('Converted output exceeds 36 MB');
        }
        await _writeEncrypted(request, {
          'filename': p.basename(outputPath),
          'dataBase64': base64Encode(outputBytes),
          'sizeBytes': outputBytes.length,
        }, key);
        await _conversionSubscriptions.remove(id)?.cancel();
        await _conversionDirectories.remove(id)?.delete(recursive: true);
        _conversionJobs.remove(id);
      } else if (request.uri.path == '/api/revoke') {
        _deviceToken = null;
        _pairingKey = null;
        _pairingExpiry?.cancel();
        _cleanupConversions();
        await _writeEncrypted(request, {'ok': true}, key);
      }
    } catch (_) {
      request.response.statusCode = HttpStatus.badRequest;
      request.response.write(jsonEncode({'error': 'Invalid encrypted request'}));
    } finally {
      await request.response.close();
    }
  }

  Future<Map<String, dynamic>> _startRemoteConversion(Map<String, dynamic> body) async {
    final activeJobs = _conversionJobs.values.where((job) => job['status'] == 'queued' || job['status'] == 'running').length;
    if (activeJobs >= 2) throw const FormatException('Only two remote conversions can run at once');
    final filename = body['filename']?.toString() ?? 'mobile_media';
    final extension = p.extension(filename).replaceFirst('.', '').toLowerCase();
    final format = body['format']?.toString().toLowerCase() ?? '';
    final codec = body['codec']?.toString() ?? 'H.264';
    final encoded = body['dataBase64']?.toString() ?? '';
    if (!MediaFormats.isMedia(filename) ||
        (!MediaFormats.conversionAudio.contains(format) && !MediaFormats.conversionVideo.contains(format)) ||
        !MediaFormats.videoCodecs.contains(codec) ||
        encoded.isEmpty || encoded.length > 48 * 1024 * 1024) {
      throw const FormatException('Unsupported media or conversion settings');
    }
    final bytes = base64Decode(encoded);
    if (bytes.isEmpty || bytes.length > 36 * 1024 * 1024) {
      throw const FormatException('Input file must be 36 MB or smaller');
    }
    final id = _randomToken().substring(0, 24);
    final directory = await Directory.systemTemp.createTemp('playit-remote-convert-');
    _conversionDirectories[id] = directory;
    final input = File(p.join(directory.path, 'input.$extension'));
    final output = p.join(directory.path, 'output.$format');
    await input.writeAsBytes(bytes, flush: true);
    final job = ConvertJob(
      id: id,
      inputPath: input.path,
      outputPath: output,
      format: format,
      codec: codec,
      status: ConvertStatus.queued,
    );
    _conversionJobs[id] = {
      'jobId': id,
      'filename': p.basenameWithoutExtension(filename),
      'format': format,
      'status': 'queued',
      'progress': 0.0,
      'message': 'Queued on Windows',
      'outputPath': output,
    };
    final subscription = _ffmpeg.convert(job).listen((updated) {
      _conversionJobs[id] = {
        ...?_conversionJobs[id],
        'status': updated.status.name,
        'progress': updated.progress,
        'message': updated.message ?? updated.status.name,
      };
    }, onError: (Object error) {
      _conversionJobs[id] = {
        ...?_conversionJobs[id],
        'status': 'failed',
        'message': error.toString(),
      };
    });
    _conversionSubscriptions[id] = subscription;
    return {'jobId': id, 'status': 'queued'};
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

  bool _isPrivateIpv4(String value) {
    final parts = value.split('.');
    if (parts.length != 4) return false;
    final octets = parts.map(int.tryParse).toList();
    if (octets.any((part) => part == null || part < 0 || part > 255)) return false;
    final a = octets[0]!;
    final b = octets[1]!;
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168);
  }

  String _randomToken() => List<int>.generate(32, (_) => Random.secure().nextInt(256))
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
}
