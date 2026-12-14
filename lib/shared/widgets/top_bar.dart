import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/formats.dart';
import '../../core/state/providers.dart';
import '../../features/player/player_controller.dart';
import '../../features/player/player_screen.dart';
import '../../shared/models/media_item.dart';

class AppTopBar extends ConsumerStatefulWidget {
  const AppTopBar({super.key});

  @override
  ConsumerState<AppTopBar> createState() => _AppTopBarState();
}

class _AppTopBarState extends ConsumerState<AppTopBar> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(searchQueryProvider);
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(bottom: BorderSide(color: colors.onSurface.withValues(alpha: .07))),
      ),
      child: Row(
        children: [
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: TextField(
                controller: _search,
                onChanged: (value) => ref.read(searchQueryProvider.notifier).state = value,
                decoration: InputDecoration(
                  hintText: 'Search your library',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _search.clear();
                            ref.read(searchQueryProvider.notifier).state = '';
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                      : const Padding(
                          padding: EdgeInsets.all(10),
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Color(0x16111111), borderRadius: BorderRadius.all(Radius.circular(6))),
                            child: Padding(padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4), child: Text('Ctrl K', style: TextStyle(fontSize: 11))),
                          ),
                        ),
                ),
              ),
            ),
          ),
          const Spacer(),
          // Browsers cannot hand out a folder path to scan.
          if (!kIsWeb) ...[
            OutlinedButton.icon(
              onPressed: _openFolder,
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('Add folder'),
            ),
            const SizedBox(width: 10),
          ],
          FilledButton.icon(
            onPressed: _openFile,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Open media'),
          ),
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'stream') _showStreamDialog();
              if (value == 'subtitle') _openSubtitle();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'stream', child: ListTile(leading: Icon(Icons.wifi_tethering_rounded), title: Text('Open network stream'), contentPadding: EdgeInsets.zero)),
              PopupMenuItem(value: 'subtitle', child: ListTile(leading: Icon(Icons.closed_caption_rounded), title: Text('Load subtitle'), contentPadding: EdgeInsets.zero)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openFile() async {
final result = await FilePicker.pickFiles(
        dialogTitle: 'Open media',
      type: FileType.custom,
      allowedExtensions: [...MediaFormats.video, ...MediaFormats.audio],
    );
    if (result == null) return;

    final path = result.files.single.path;
    if (path == null) {
      // On web the picker returns bytes without a file path, which the library
      // and player both need.
      if (kIsWeb && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Browsers do not expose file paths. Use "Open network stream" to play a URL.',
            ),
          ),
        );
      }
      return;
    }

    final item = await ref.read(libraryProvider.notifier).addSingleFile(path);
    await ref.read(playbackProvider.notifier).open(item);
    if (item.kind == MediaKind.video && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const PlayerScreen()),
      );
    }
  }

  Future<void> _openFolder() async {
    final path = await FilePicker.getDirectoryPath(dialogTitle: 'Add a media folder');
    if (path != null) await ref.read(libraryProvider.notifier).addFolder(path);
  }

  Future<void> _openSubtitle() async {
    final result = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: MediaFormats.subtitles.toList());
    final path = result?.files.single.path;
    if (path != null) await ref.read(playbackProvider.notifier).addSubtitle(path);
  }

  Future<void> _showStreamDialog() async {
    final controller = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open network stream'),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: 'https:// or rtsp:// URL')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Open')),
        ],
      ),
    );
    controller.dispose();
    if (url != null && url.isNotEmpty) await ref.read(playbackProvider.notifier).openUrl(url);
  }
}
