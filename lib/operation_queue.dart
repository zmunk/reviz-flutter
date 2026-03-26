import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'sync_status_notifier.dart';

/// The type of operation to perform on the back-end.
enum OpType { add, update, delete, reorder }

/// A single queued operation.  Must be JSON-serialisable so we can persist
/// the queue across app restarts.
class PendingOp {
  final String id; // UUID so we can de-duplicate / identify in the queue
  final OpType type;
  final Map<String, dynamic> payload;

  PendingOp({required this.id, required this.type, required this.payload});

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'payload': payload,
      };

  factory PendingOp.fromJson(Map<String, dynamic> json) => PendingOp(
        id: json['id'] as String,
        type: OpType.values.byName(json['type'] as String),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
      );
}

/// Signature for the function that actually sends one operation to the server.
/// Should throw on any non-recoverable or network error.
typedef SendOpFn = Future<void> Function(PendingOp op);

/// Processes [PendingOp]s one at a time, retrying failed ops with
/// exponential back-off.  Persists the queue to SharedPreferences so
/// operations are not lost on app restart.
class OperationQueue {
  static const _prefsKey = 'pending_ops_queue';

  final SendOpFn _sendOp;
  final SyncStatusNotifier syncStatus;

  final List<PendingOp> _queue = [];
  bool _processing = false;
  int _consecutiveFailures = 0;
  Timer? _retryTimer;
  Timer? _countdownTimer;
  Duration _nextRetryDelay = const Duration(seconds: 5);

  OperationQueue({required SendOpFn sendOp, required this.syncStatus})
      : _sendOp = sendOp;

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Enqueue an operation. Starts processing immediately if not already running.
  Future<void> enqueue(PendingOp op) async {
    _queue.add(op);
    await _persist();
    _startProcessing();
  }

  /// Load any ops that were persisted during a previous session and resume.
  Future<void> loadAndResume() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      _queue.addAll(raw.map(
          (s) => PendingOp.fromJson(Map<String, dynamic>.from(jsonDecode(s)))));

      print("_queue: ${_queue}");
      _queue.clear(); // DEBUGGING

      _startProcessing();
    }
  }

  // ---------------------------------------------------------------------------
  // Internal processing loop
  // ---------------------------------------------------------------------------

  void _startProcessing() {
    if (_processing || _retryTimer != null) return; // already running / waiting
    _process();
  }

  Future<void> _process() async {
    _processing = true;

    while (_queue.isNotEmpty) {
      final op = _queue.first;
      syncStatus.setSyncing();

      try {
        await _sendOp(op);
        // Success ✓
        _queue.removeAt(0);
        await _persist();
        _consecutiveFailures = 0;
        _nextRetryDelay = const Duration(seconds: 5); // reset back-off
      } catch (e) {
        // Failure – schedule a retry with exponential back-off
        _consecutiveFailures++;
        final waitTime = _nextRetryDelay;
        _nextRetryDelay = _nextRetryDelay * 2; // double for next failure

        print(
            '[OperationQueue] op ${op.id} failed (attempt $_consecutiveFailures). '
            'Retrying in ${waitTime.inSeconds}s. Error: $e');

        _processing = false;
        _scheduleRetry(waitTime);
        return; // exit the loop; _scheduleRetry will restart it
      }
    }

    // Queue drained
    syncStatus.setIdle();
    _processing = false;
  }

  void _scheduleRetry(Duration wait) {
    _startCountdown(wait);

    _retryTimer = Timer(wait, () {
      _retryTimer = null;
      _countdownTimer?.cancel();
      _countdownTimer = null;
      _process();
    });
  }

  /// Ticks every second to keep the UI countdown accurate.
  void _startCountdown(Duration total) {
    var remaining = total;
    syncStatus.setRetrying(remaining, _consecutiveFailures);

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      remaining -= const Duration(seconds: 1);
      if (remaining.isNegative || remaining == Duration.zero) {
        t.cancel();
        return;
      }
      syncStatus.setRetrying(remaining, _consecutiveFailures);
    });
  }

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _prefsKey, _queue.map((op) => jsonEncode(op.toJson())).toList());
  }

  void dispose() {
    _retryTimer?.cancel();
    _countdownTimer?.cancel();
  }
}
