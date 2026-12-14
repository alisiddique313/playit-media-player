import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/services/companion_server.dart';
import '../player/player_controller.dart';

class CompanionView extends ConsumerStatefulWidget {
  const CompanionView({super.key});
  @override
  ConsumerState<CompanionView> createState() => _CompanionViewState();
}

class _CompanionViewState extends ConsumerState<CompanionView> {
  CompanionServer? _server;
  bool _busy = false;
  String? _error;

  Future<void> _start() async {
    setState(() { _busy = true; _error = null; });
    try {
      final server = CompanionServer(ref.read(playbackProvider.notifier));
      await server.start();
      if (!mounted) { await server.stop(); return; }
      setState(() => _server = server);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not start pairing: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    final server = _server;
    setState(() => _server = null);
    await server?.stop();
  }

  @override
  void dispose() {
    unawaited(_server?.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final server = _server;
    return ListView(
      padding: const EdgeInsets.all(30),
      children: [
        Text('Connect your phone', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text('Use Playit Mobile to control playback on this Windows PC.', style: TextStyle(color: colors.onSurfaceVariant)),
        const SizedBox(height: 24),
        Card(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.phonelink, color: colors.primary, size: 26),
              const SizedBox(width: 12),
              Expanded(child: Text(server == null ? 'Desktop pairing is off' : 'Ready to pair', style: Theme.of(context).textTheme.titleLarge)),
              if (server != null) const Chip(label: Text('Active')),
            ]),
            const SizedBox(height: 16),
            if (server == null) ...[
              const Text('Start a temporary pairing session. Scan the QR code from Playit Mobile while both devices are connected to the same trusted Wi-Fi network.'),
              const SizedBox(height: 18),
              FilledButton.icon(onPressed: _busy ? null : _start, icon: const Icon(Icons.qr_code_2_rounded), label: Text(_busy ? 'Starting…' : 'Show pairing QR')),
            ] else ...[
              Center(child: QrImageView(data: server.pairingPayload, size: 220, backgroundColor: Colors.white)),
              const SizedBox(height: 12),
              Center(child: Text('One-time pairing code', style: TextStyle(color: colors.onSurfaceVariant))),
              Center(child: SelectableText(server.pairingCode ?? '', style: Theme.of(context).textTheme.headlineMedium?.copyWith(letterSpacing: 5, fontWeight: FontWeight.w800))),
              const SizedBox(height: 14),
              Text('PC address: ${server.localAddresses.join(', ')}:${server.port}', textAlign: TextAlign.center),
              const SizedBox(height: 18),
              Center(child: OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_circle_outlined), label: const Text('Stop pairing and revoke devices'))),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: colors.error)),
            ],
          ]),
        )),
        const SizedBox(height: 16),
        Card(child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Security', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('Pairing is available only while this screen is active. The QR code contains a one-time code; paired devices receive a revocable access token. Stop the session to revoke every paired device.'),
            const SizedBox(height: 8),
            Text('Use only on a trusted private network. This first LAN version uses HTTP and does not protect against traffic interception by another device on the same network. Do not use it on public Wi-Fi.', style: TextStyle(color: colors.error)),
          ]),
        )),
      ],
    );
  }
}
