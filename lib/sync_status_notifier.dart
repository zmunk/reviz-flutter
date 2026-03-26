import 'package:flutter/foundation.dart';

enum SyncState { idle, syncing, retrying }

class SyncStatus {
  final SyncState state;
  final Duration? retryIn; // non-null only when state == retrying
  final int failureCount;

  const SyncStatus({
    required this.state,
    this.retryIn,
    this.failureCount = 0,
  });

  static const SyncStatus idle = SyncStatus(state: SyncState.idle);
  static const SyncStatus syncing = SyncStatus(state: SyncState.syncing);

  SyncStatus retrying(Duration waitTime, int failures) => SyncStatus(
        state: SyncState.retrying,
        retryIn: waitTime,
        failureCount: failures,
      );

  @override
  String toString() =>
      'SyncStatus(state: $state, retryIn: $retryIn, failures: $failureCount)';
}

/// A notifier that exposes the current background-sync status to the UI.
/// Widgets can listen to this to show a sync indicator.
class SyncStatusNotifier extends ChangeNotifier
    implements ValueListenable<SyncStatus> {
  SyncStatus _status = SyncStatus.idle;

  @override
  SyncStatus get value => _status;

  void setIdle() => _set(SyncStatus.idle);
  void setSyncing() => _set(SyncStatus.syncing);
  void setRetrying(Duration waitTime, int failureCount) =>
      _set(SyncStatus(
        state: SyncState.retrying,
        retryIn: waitTime,
        failureCount: failureCount,
      ));

  void _set(SyncStatus next) {
    if (_status.state == next.state &&
        _status.retryIn == next.retryIn &&
        _status.failureCount == next.failureCount) return;
    _status = next;
    notifyListeners();
  }
}
