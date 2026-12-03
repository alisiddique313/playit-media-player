
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

class WindowTitleBar extends StatefulWidget {
  const WindowTitleBar({super.key});

  @override
  State<WindowTitleBar> createState() => _WindowTitleBarState();
}

class _WindowTitleBarState extends State<WindowTitleBar> {
  bool _maximized = false;
  bool _isToggling = false;

  @override
  void initState() {
    super.initState();
    _readWindowState();
  }

  Future<void> _readWindowState() async {
    if (kIsWeb) return;

    try {
      final value = await windowManager.isMaximized();

      if (mounted) {
        setState(() => _maximized = value);
      }
    } catch (e) {
      debugPrint('Window state error: $e');
    }
  }

  Future<void> _toggleMaximize() async {
    if (kIsWeb || _isToggling) return;

    _isToggling = true;

    try {
      final isCurrentlyMaximized =
          await windowManager.isMaximized();

      if (isCurrentlyMaximized) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }

      await Future.delayed(
        const Duration(milliseconds: 150),
      );

      await _readWindowState();
    } catch (e) {
      debugPrint('Window maximize error: $e');
    } finally {
      _isToggling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final barColor = isDark
        ? const Color(0xFF10272D)
        : colors.surface;

    final foreground = isDark
        ? const Color(0xFFEAF7F7)
        : colors.onSurface;

    return Container(
      height: 42,
      color: barColor,
      child: Row(
        children: [
          // Empty draggable title bar.
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: kIsWeb
                  ? null
                  : (_) => windowManager.startDragging(),
              onDoubleTap:
                  kIsWeb ? null : _toggleMaximize,
              child: const SizedBox.expand(),
            ),
          ),

          // Window controls.
          if (!kIsWeb) ...[
            _WindowButton(
              tooltip: 'Minimize',
              icon: Icons.remove_rounded,
              foreground: foreground,
              onPressed: () => windowManager.minimize(),
            ),

            _WindowButton(
              tooltip: _maximized ? 'Restore' : 'Maximize',
              icon: _maximized
                  ? Icons.filter_none_rounded
                  : Icons.crop_square_rounded,
              foreground: foreground,
              onPressed: _toggleMaximize,
            ),

            _WindowButton(
              tooltip: 'Close',
              icon: Icons.close_rounded,
              foreground: foreground,
              hoverColor: const Color(0xFFE81123),
              onPressed: () => windowManager.close(),
            ),

            const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.tooltip,
    required this.icon,
    required this.foreground,
    required this.onPressed,
    this.hoverColor,
  });

  final String tooltip;
  final IconData icon;
  final Color foreground;
  final Color? hoverColor;
  final VoidCallback onPressed;

  @override
  State<_WindowButton> createState() =>
      _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 500),
        child: Material(
          color: _hovered
              ? (widget.hoverColor ??
                  widget.foreground.withValues(alpha: .12))
              : Colors.transparent,
          child: InkWell(
            onTap: widget.onPressed,
            child: SizedBox(
              width: 46,
              height: 42,
              child: Icon(
                widget.icon,
                size: 17,
                color: _hovered &&
                        widget.hoverColor != null
                    ? Colors.white
                    : widget.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
