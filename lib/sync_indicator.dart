import 'package:flutter/material.dart';
import 'sync_status_notifier.dart';

/// A compact status chip that sits in your AppBar (or anywhere) and shows
/// the current sync state.
///
/// Usage – in your Scaffold:
///
///   AppBar(
///     title: const Text('My App'),
///     actions: [
///       SyncIndicator(syncStatus: tileListNotifier.syncStatus),
///       const SizedBox(width: 8),
///     ],
///   )
///
class SyncIndicator extends StatelessWidget {
  final SyncStatusNotifier syncStatus;

  const SyncIndicator({super.key, required this.syncStatus});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: syncStatus,
      builder: (context, status, _) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.3),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: switch (status.state) {
            SyncState.idle => const SizedBox.shrink(key: ValueKey('idle')),
            SyncState.syncing => _SyncChip(
                key: const ValueKey('syncing'),
                icon: _SpinningIcon(
                  icon: Icons.sync,
                  color: Colors.blue.shade300,
                ),
                label: 'Syncing…',
                color: Colors.blue.shade700,
              ),
            SyncState.retrying => _SyncChip(
                key: ValueKey('retrying-${status.retryIn?.inSeconds}'),
                icon: Icon(Icons.sync_problem,
                    size: 15, color: Colors.orange.shade300),
                label: 'Retry in ${status.retryIn?.inSeconds ?? 0}s',
                color: Colors.orange.shade800,
              ),
          },
        );
      },
    );
  }
}

// ── Internal widgets ──────────────────────────────────────────────────────────

class _SyncChip extends StatelessWidget {
  final Widget icon;
  final String label;
  final Color color;

  const _SyncChip({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          border: Border.all(color: color.withOpacity(0.4)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpinningIcon extends StatefulWidget {
  final IconData icon;
  final Color color;

  const _SpinningIcon({required this.icon, required this.color});

  @override
  State<_SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<_SpinningIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: Icon(widget.icon, size: 15, color: widget.color),
    );
  }
}
