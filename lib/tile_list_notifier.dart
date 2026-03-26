import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'operation_queue.dart';
import 'sync_status_notifier.dart';
import 'package:reviz/api_client.dart';

// ---------------------------------------------------------------------------
// Back-end client
// ---------------------------------------------------------------------------

Future<List<Map<String, dynamic>>> _loadTilesFromServer() async {
  final res = await dio.get('/tasks');
  print("res: ${res}");
  print("res.data: ${res.data}");
  return (res.data as List)
    .map((t) => Map<String, dynamic>.from(t))
    .toList();
}

Future<void> _sendToServer(PendingOp op) async {
  switch (op.type) {
    case OpType.add:
      final res = await dio.post('/tasks/add', data: op.payload);
      if (res.statusCode != 201) throw Exception('add failed: ${res.data}');

    case OpType.delete:
      final id = op.payload['id'];
      final res = await dio.delete('/tasks/$id');
      if (res.statusCode != 200) throw Exception('delete failed: ${res.data}');

    case OpType.update:
      final id = op.payload['id'];
      final res = await dio.put('/tasks/$id', data: op.payload);
      if (res.statusCode != 200) throw Exception('update failed: ${res.data}');

    case OpType.reorder:
      final res = await dio.post('/tasks/reorder', data: op.payload);
      if (res.statusCode != 200) throw Exception('reorder failed: ${res.data}');
  }
}

// ---------------------------------------------------------------------------
// TileListNotifier
// ---------------------------------------------------------------------------

class TileListNotifier extends ChangeNotifier
    implements ValueListenable<List<Map<String, dynamic>>> {
  List<Map<String, dynamic>> _tiles = [];
  bool _isLoading = true;
  bool get isLoading => _isLoading;

  @override
  List<Map<String, dynamic>> get value => _tiles;

  late final OperationQueue _queue;
  final SyncStatusNotifier syncStatus;

  static const _uuid = Uuid();

  TileListNotifier({SyncStatusNotifier? syncStatusNotifier})
      : syncStatus = syncStatusNotifier ?? SyncStatusNotifier() {
    _queue = OperationQueue(sendOp: _sendToServer, syncStatus: syncStatus);
    _init();
  }

  Future<void> _init() async {
    _isLoading = true;
    notifyListeners();

    _tiles = await _loadTilesFromServer();
    // 1. Restore local snapshot (instant, from SharedPreferences)
    // await _loadLocal();

    // 2. Resume any queued ops that survived a previous session
    await _queue.loadAndResume();

    _isLoading = false;
    notifyListeners();
  }

  // ── Local snapshot (fast cache) ────────────────────────────────────────────

  static const _tilesKey = 'tiles';

  Future<void> _loadLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_tilesKey);
    // _tiles = [];
    if (raw != null) {
      _tiles = raw
          .map((j) => Map<String, dynamic>.from(jsonDecode(j)))
          .toList();
    }
  }

  Future<void> _saveLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _tilesKey, _tiles.map((t) => jsonEncode(t)).toList());
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Ensure every tile has a stable server-side id.  Call after mutating
  /// _tiles so the queue op can reference the correct record.
  String _idOf(Map<String, dynamic> tile) {
    if (tile['id'] == null) tile['id'] = _uuid.v4();
    return tile['id'] as String;
  }

  void _commitLocal(PendingOp op) {
    // _saveLocal();
    notifyListeners();
    _queue.enqueue(op);
  }

  // ── Public mutations ───────────────────────────────────────────────────────

  void addTile(String text, String pageNumber) {
    final tile = {
      'id': _uuid.v4(),
      'name': text,
      'date': DateTime.now().toIso8601String(),
      'page': pageNumber,
    };
    _tiles.add(tile);
    _commitLocal(PendingOp(
      id: _uuid.v4(),
      type: OpType.add,
      payload: Map.from(tile),
    ));
  }

  void moveTile(int oldIndex, int newIndex) {
    final tile = _tiles.removeAt(oldIndex);
    _tiles.insert(newIndex, tile);
    _commitLocal(PendingOp(
      id: _uuid.v4(),
      type: OpType.reorder,
      payload: {
        'orderedIds': _tiles.map(_idOf).toList(),
      },
    ));
  }

  void resetTileDate(int? tileIndex) {
    if (tileIndex == null) return;
    _tiles[tileIndex]['date'] = DateTime.now().toIso8601String();
    _commitLocal(PendingOp(
      id: _uuid.v4(),
      type: OpType.update,
      payload: {
        'id': _idOf(_tiles[tileIndex]),
        'date': _tiles[tileIndex]['date'],
      },
    ));
  }

  void updateTileData(int tileIndex, String text, String pageNumber) {
    _tiles[tileIndex]['name'] = text;
    _tiles[tileIndex]['page'] = pageNumber;
    _commitLocal(PendingOp(
      id: _uuid.v4(),
      type: OpType.update,
      payload: {
        'id': _idOf(_tiles[tileIndex]),
        'name': text,
        'page': pageNumber,
      },
    ));
  }

  void deleteTile(int tileIndex) {
    final tile = _tiles.removeAt(tileIndex);
    _commitLocal(PendingOp(
      id: _uuid.v4(),
      type: OpType.delete,
      payload: {'id': _idOf(tile)},
    ));
  }

  void sortTilesByDate() {
    _tiles.sort((a, b) => a['date'].compareTo(b['date']));
    _commitLocal(PendingOp(
      id: _uuid.v4(),
      type: OpType.reorder,
      payload: {'orderedIds': _tiles.map(_idOf).toList()},
    ));
  }

  void sortTilesByPage() {
    _tiles.sort((a, b) {
      final pageA = a.containsKey('page') ? int.tryParse(a['page']) ?? 0 : 0;
      final pageB = b.containsKey('page') ? int.tryParse(b['page']) ?? 0 : 0;
      return pageA.compareTo(pageB);
    });
    _commitLocal(PendingOp(
      id: _uuid.v4(),
      type: OpType.reorder,
      payload: {'orderedIds': _tiles.map(_idOf).toList()},
    ));
  }

  dynamic getTileData(int? tileIndex) {
    if (tileIndex == null) return null;
    return _tiles[tileIndex];
  }

  @override
  void dispose() {
    _queue.dispose();
    super.dispose();
  }
}
