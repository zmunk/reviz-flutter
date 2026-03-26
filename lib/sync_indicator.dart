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
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: SizedBox(
          width: 15,
          height: 15,
          child: ValueListenableBuilder<SyncStatus>(
            valueListenable: syncStatus,
            builder: (context, status, _) {
              return switch (status.state) {
                SyncState.idle => SizedBox.shrink(),
                SyncState.syncing => SpinningIcon(
                    icon: Icons.sync,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                SyncState.retrying => Icon(Icons.sync_problem,
                    size: 15, color: Colors.white.withValues(alpha: 0.5)),
              };
            },
          ),
        ),
      ),
    );
  }
}

// ── Internal widgets ──────────────────────────────────────────────────────────

class SyncStateIcon extends StatelessWidget {
  final Widget icon;
  final Color color;

  const SyncStateIcon({
    super.key,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: icon,
      ),
    );
  }
}

class SpinningIcon extends StatefulWidget {
  final IconData icon;
  final Color color;

  const SpinningIcon({super.key, required this.icon, required this.color});

  @override
  State<SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<SpinningIcon>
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
      turns: Tween(begin: 1.0, end: 0.0).animate(_controller),
      child: Icon(widget.icon, size: 15, color: widget.color),
    );
  }
}
