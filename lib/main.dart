import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:async';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:google_sign_in_web/web_only.dart';
import 'package:dio/dio.dart';

// GoogleSignInPlatform is the low-level platform interface. It's the abstract
// class that each platform (web, Android, iOS) implements differently. When
// you use google_sign_in_web, you're getting the web-specific implementation
// of this interface. It exposes raw, platform-specific methods like
// signInSilently(), init(), and the authenticationEvents stream directly.
final GoogleSignInPlatform _platform = GoogleSignInPlatform.instance;

const apiBaseUrl = 'http://127.0.0.1:8000';
final dio =
    Dio(BaseOptions(baseUrl: apiBaseUrl, extra: {'withCredentials': true}));

Future<void> main() async {
  await _platform.init(
    const InitParameters(
        clientId:
            "735272798858-5ifo6j63pfbs0560s1qhe9tf1hvdjbk8.apps.googleusercontent.com"),
  );
  runApp(
    const MaterialApp(
      title: 'Sign in with Google button Tester',
      home: MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  GoogleSignInUserData? _userData;
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    _platform.authenticationEvents?.listen((AuthenticationEvent authEvent) {
      setState(() {
        switch (authEvent) {
          case AuthenticationEventSignIn():
            // authEvent: AuthenticationEventSignIn
            // authEvent.user: GoogleSignInUserData (https://github.com/flutter/packages/blob/8dcfd1186ef968be1398f80432f94bb0a36e6d9e/packages/google_sign_in/google_sign_in_platform_interface/lib/src/types.dart#L226)
            String userId = authEvent.user.id;
            print("userId: ${userId}");

            // authEvent.authenticationTokens: AuthenticationTokenData (https://github.com/flutter/packages/blob/8dcfd1186ef968be1398f80432f94bb0a36e6d9e/packages/google_sign_in/google_sign_in_platform_interface/lib/src/types.dart#L282)
            String? idToken = authEvent.authenticationTokens.idToken;
            print("idToken: ${idToken}");

            _createSession(idToken!);

            _userData = authEvent.user;

          case AuthenticationEventSignOut():
          case AuthenticationEventException():
            print("== authentication event exception");
            print("user data being set to null");
            _userData = null;
        }
      });
    });

    // attempt silent sign-in to restore session on page refresh
    _attemptAutoSignIn().whenComplete(() {
      setState(() {
        _loaded = true;
      });
    });
  }

  Future<void> _createSession(String idToken) async {
    print("creating session");

    final response =
        await dio.post('/auth/session', data: {'idToken': idToken});
    if (response.statusCode != 200) throw Exception('Session creation failed');
  }

  Future<void> _attemptAutoSignIn() async {
    try {
      final response = await dio.get('/auth/session');
      if (response.statusCode == 200) {
        print("found session");
        final data = response.data;
        print("data: ${data}");
        setState(() {
          _userData = GoogleSignInUserData(
            email: data['email'],
            displayName: data['name'],
            id: data['sub'],
          );
        });
      }
    } catch (e) {
      print('No active session: $e');
    }
  }

  Future<void> _handleSignOut() async {
    setState(() {
      _loaded = false;
    });
    _platform.signOut(const SignOutParams());
    try {
      await dio.post('/auth/signout');
    } catch (e) {
      print('Failed to sign out: $e');
    }

    setState(() {
      _loaded = true;
    });
  }

  Widget _buildBody() {
    return Row(
      children: <Widget>[
        Expanded(
          child: _loaded
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (_userData == null) GoogleSignInButton(),
                    if (_userData != null) ...<Widget>[
                      Text('Hello, ${_userData!.displayName}!'),
                      ElevatedButton(
                        onPressed: _handleSignOut,
                        child: const Text('SIGN OUT'),
                      ),
                    ],
                  ],
                )
              : Text(''),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in with Google button Tester')),
      body: ConstrainedBox(
        constraints: const BoxConstraints.expand(),
        child: _buildBody(),
      ),
    );
  }
}

class GoogleSignInButton extends StatefulWidget {
  const GoogleSignInButton({super.key});

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  GSIButtonConfiguration? _buttonConfiguration;
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _loaded = true;
        });
      }
    });
  }
  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _loaded ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 150),
      child: renderButton(configuration: _buttonConfiguration),
    );
  }
}

int getDaysSinceDate(String isoDate) {
  DateTime date = DateTime.parse(isoDate);
  DateTime now = DateTime.now();
  Duration difference = now.difference(date);
  return difference.inDays;
}

final redHSV = HSVColor.fromColor(Colors.red);
final yellowHSV = HSVColor.fromColor(Colors.yellow.shade800);
final greenHSV = HSVColor.fromColor(Colors.green);

// if at least 14 days have passed, show red
// otherwise show a color between green and yellow or yellow and red
Color getPillColor(int days) {
  const expirationDays = 14;
  HSVColor startHSV, endHSV;
  double ratio;
  if (days <= expirationDays / 2) {
    startHSV = greenHSV;
    endHSV = yellowHSV;
    ratio = days / (expirationDays / 2);
  } else {
    startHSV = yellowHSV;
    endHSV = redHSV;
    ratio = (days - expirationDays / 2) / (expirationDays / 2);
  }
  ratio = ratio.clamp(0, 1);
  return HSVColor.lerp(startHSV, endHSV, ratio)!.toColor();
}

Future<Map<String, dynamic>> calculatePillData(String date) async {
  return await Future.microtask(() {
    final daysSince = getDaysSinceDate(date);
    final pillColor = getPillColor(daysSince);
    return {'daysSince': daysSince, 'pillColor': pillColor};
  });
}

class ScrollableTileList extends StatefulWidget {
  final TileListNotifier tileListNotifier;
  final Function(int?) onSelection;
  final bool Function() isSelectionModeEnabled;

  const ScrollableTileList({
    super.key,
    required this.tileListNotifier,
    required this.onSelection,
    required this.isSelectionModeEnabled,
  });

  @override
  State<ScrollableTileList> createState() => _ScrollableTileListState();
}

class _ScrollableTileListState extends State<ScrollableTileList> {
  int? _selectedIndex; // tracks index of selected tile

  void exitSelectionMode() {
    _handleSelection(null);
  }

  void _handleSelection(int? index) {
    widget.onSelection(index);
    setState(() {
      _selectedIndex = index;
    });
  }

  void resetSelectedTileDate() {
    widget.tileListNotifier.resetTileDate(_selectedIndex);
    exitSelectionMode();
  }

  void updateTileName(String text, String pageNumber) {
    if (_selectedIndex != null) {
      // widget.tileListNotifier.updateTileName(_selectedIndex!, text);
      widget.tileListNotifier.updateTileData(_selectedIndex!, text, pageNumber);
    }
  }

  dynamic getSelectedTileData() {
    return widget.tileListNotifier.getTileData(_selectedIndex!);
  }

  void deleteSelectedTile() {
    if (_selectedIndex != null) {
      widget.tileListNotifier.deleteTile(_selectedIndex!);
      _handleSelection(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.tileListNotifier,
      builder: (context, tiles, child) {
        if (widget.tileListNotifier.isLoading) {
          return Center(child: CircularProgressIndicator());
        }

        return ReorderableListView(
          buildDefaultDragHandles: false, // Disable default right handle
          onReorder: (int oldIndex, int newIndex) async {
            if (oldIndex < newIndex) {
              newIndex -= 1;
            }
            int? newSelectedIndex = _selectedIndex;
            if (_selectedIndex != null) {
              if (oldIndex < _selectedIndex! && _selectedIndex! <= newIndex) {
                newSelectedIndex = _selectedIndex! - 1;
              } else if (newIndex <= _selectedIndex! &&
                  _selectedIndex! < oldIndex) {
                newSelectedIndex = _selectedIndex! + 1;
              } else if (_selectedIndex! == oldIndex) {
                newSelectedIndex = newIndex;
              }
            }
            setState(() => _selectedIndex = newSelectedIndex);
            widget.tileListNotifier.moveTile(oldIndex, newIndex);
          },
          children: List.generate(tiles.length, (index) {
            final int daysSince = getDaysSinceDate(tiles[index]['date']);
            final Color pillColor = getPillColor(daysSince);
            final isSelected = index == _selectedIndex;
            final textColor = isSelected
                ? Theme.of(context).colorScheme.onPrimary
                : Theme.of(context).colorScheme.onSurface;
            final String? pageNumber = tiles[index]["page"];

            return InkWell(
              key: Key("$index"),
              onLongPress: () => _handleSelection(index),
              onTap: () {
                if (widget.isSelectionModeEnabled()) {
                  _handleSelection(index);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Press and hold tile'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                }
              },
              child: Container(
                color: isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Colors.transparent,
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: index,
                      child: Container(
                        padding: EdgeInsets.all(8.0),
                        child: Icon(
                          Icons.drag_indicator,
                          color: isSelected
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Theme.of(context).colorScheme.surfaceDim,
                          size: 24.0,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListTile(
                        contentPadding: EdgeInsets.symmetric(horizontal: 8.0),
                        title: Row(
                          children: [
                            Text(
                              tiles[index]['name'],
                              style: TextStyle(
                                fontWeight: FontWeight.w500,
                                color: textColor,
                              ),
                            ),
                            SizedBox(width: 12),
                            Text(
                              pageNumber != null ? "p$pageNumber" : "",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: textColor.withAlpha(60),
                              ),
                            ),
                          ],
                        ),
                        trailing: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12.0,
                            vertical: 6.0,
                          ),
                          decoration: BoxDecoration(
                            color: pillColor.withAlpha(230),
                            borderRadius: BorderRadius.circular(16.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black12,
                                blurRadius: 2,
                                offset: Offset(1, 1),
                              ),
                            ],
                          ),
                          child: Text(
                            "$daysSince d",
                            style: TextStyle(
                              color: Colors.white, // Text color
                              fontSize: 12.0, // Text size
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class MyHomePage extends StatefulWidget {
  final TileListNotifier tileListNotifier = TileListNotifier();

  MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  bool _selectionModeEnabled = false;
  final GlobalKey<_ScrollableTileListState> _tileListKey = GlobalKey();

  void _tileSelected(int? index) {
    setState(() {
      _selectionModeEnabled = index != null;
    });
  }

  void _exitSelectionMode() {
    _tileListKey.currentState?.exitSelectionMode();
  }

  bool isSelectionModeEnabled() => _selectionModeEnabled;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        // override back navigation
        if (_selectionModeEnabled) {
          // disable selection mode but don't navigate back
          _exitSelectionMode();
        } else if (Navigator.canPop(context)) {
          // navigate back
          Navigator.of(context).pop();
        } else {
          // if no previous screen, exit app
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          leading: _selectionModeEnabled
              ? IconButton(
                  icon: Icon(
                    Icons.close,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                  onPressed: _exitSelectionMode,
                )
              : null,
          backgroundColor: _selectionModeEnabled
              ? Theme.of(context).colorScheme.tertiary
              : Theme.of(context).colorScheme.secondary,
          title: _selectionModeEnabled
              ? SizedBox.shrink()
              : Center(
                  child: Image.asset(
                  'assets/murajaa.png',
                  height: 50,
                )),
          actions: _selectionModeEnabled
              ? [
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                    onPressed: () =>
                        _tileListKey.currentState?.deleteSelectedTile(),
                  ),
                  SizedBox(width: 8),
                  IconButton(
                    icon: Icon(
                      Icons.drive_file_rename_outline,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                    onPressed: () {
                      dynamic tileData =
                          _tileListKey.currentState?.getSelectedTileData() ??
                              {};

                      showDialog(
                        // show alert dialog that allows user to rename tile
                        context: context,
                        builder: (context) => InputDialog(
                          title: "Edit Task",
                          submitButtonName: "Save",
                          onSubmit: (text, pageNumber) {
                            _tileListKey.currentState?.updateTileName(
                              text,
                              pageNumber,
                            );
                            _exitSelectionMode();
                          },
                          initialText: tileData["name"] ?? "",
                          initialPageNumber: tileData["page"] ?? "",
                        ),
                      );
                    },
                  ),
                  SizedBox(width: 8),
                ]
              : [
                  PopupMenuButton(
                    child: Icon(
                      Icons.sort,
                      color: Theme.of(context).colorScheme.onSecondary,
                    ),
                    onSelected: (item) {
                      print(item);
                      if (item == "last_revision") {
                        widget.tileListNotifier.sortTilesByDate();
                      } else if (item == "page_number") {
                        widget.tileListNotifier.sortTilesByPage();
                      }
                    },
                    itemBuilder: (context) {
                      const double spacing = 8;
                      return [
                        PopupMenuItem(
                          value: "last_revision",
                          child: Row(
                            children: [
                              Icon(Icons.timelapse),
                              SizedBox(width: spacing),
                              Text("Sort by last revision"),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: "page_number",
                          child: Row(
                            children: [
                              Icon(Icons.import_contacts),
                              SizedBox(width: spacing),
                              Text("Sort by page order"),
                            ],
                          ),
                        ),
                      ];
                    },
                  ),
                  SizedBox(width: 12),
                ],
        ),
        body: ScrollableTileList(
          key: _tileListKey,
          tileListNotifier: widget.tileListNotifier,
          onSelection: _tileSelected,
          isSelectionModeEnabled: isSelectionModeEnabled,
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            if (_selectionModeEnabled) {
              _tileListKey.currentState?.resetSelectedTileDate();
              HapticFeedback.lightImpact();
            } else {
              showDialog(
                // show alert dialog that allows user to create a new tile
                context: context,
                builder: (context) => InputDialog(
                  title: 'Add a New Task',
                  submitButtonName: "Add",
                  onSubmit: (text, pageNumber) =>
                      widget.tileListNotifier.addTile(text, pageNumber),
                  initialText: "",
                  initialPageNumber: "",
                ),
              );
            }
          },
          tooltip: _selectionModeEnabled ? 'Reset date' : 'Add tile',
          backgroundColor: _selectionModeEnabled
              ? Colors.green
              : Theme.of(context).colorScheme.primary,
          shape: _selectionModeEnabled ? CircleBorder() : null,
          child: Icon(
            _selectionModeEnabled ? Icons.done : Icons.add,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class MaxValueInputFormatter extends TextInputFormatter {
  final int maxValue;

  MaxValueInputFormatter(this.maxValue);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    // Try to parse the new value
    int? value = int.tryParse(newValue.text);

    // If it's not a valid number or exceeds max value, reject the change
    if (value == null || value > maxValue) {
      return oldValue;
    }

    return newValue;
  }
}

class InputDialog extends StatefulWidget {
  final String title;
  final String submitButtonName;
  final String initialText;
  final String initialPageNumber;
  final Function(String, String) onSubmit;

  const InputDialog({
    super.key,
    required this.title,
    required this.submitButtonName,
    required this.onSubmit,
    required this.initialText,
    required this.initialPageNumber,
  });

  @override
  State<InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<InputDialog> {
  late final TextEditingController _controller;
  late final TextEditingController _pageNumberController;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _pageNumberController = TextEditingController(
      text: widget.initialPageNumber,
    );
  }

  InputDecoration _getInputDecoration(
    BuildContext context, [
    String? hintText,
  ]) {
    return InputDecoration(
      hintText: hintText,
      filled: true,
      fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.0),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.title,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            decoration: _getInputDecoration(context, 'Enter task name'),
          ),
          SizedBox(height: 4),
          Row(
            children: [
              Text("Page:"),
              SizedBox(width: 8),
              SizedBox(
                width: 60,
                child: TextField(
                  controller: _pageNumberController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    MaxValueInputFormatter(999),
                  ],
                  decoration: _getInputDecoration(context),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop(); // Close the dialog
          },
          child: Text(
            'Cancel',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          ),
        ),
        TextButton(
          onPressed: () {
            if (_controller.text.isNotEmpty) {
              Navigator.of(context).pop(); // Close the dialog
              widget.onSubmit(_controller.text, _pageNumberController.text);
            }
          },
          child: Text(
            widget.submitButtonName,
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ),
      ],
    );
  }
}

class TileListNotifier extends ChangeNotifier
    implements ValueListenable<List<Map<String, dynamic>>> {
  List<Map<String, dynamic>> _tiles = [];
  bool _isLoading = true;
  bool get isLoading => _isLoading;

  // Required by ValueListenable
  @override
  List<Map<String, dynamic>> get value => _tiles;

  TileListNotifier() {
    _loadTiles(); // Load tiles when the notifier is created
  }

  // Load tiles from SharedPreferences
  Future<void> _loadTiles() async {
    _isLoading = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final List<String>? tilesJson = prefs.getStringList('tiles');

    if (tilesJson != null) {
      _tiles = tilesJson
          .map((json) => Map<String, dynamic>.from(jsonDecode(json)))
          .toList();
    }

    _isLoading = false;
    notifyListeners();
  }

  // Save tiles to SharedPreferences
  Future<void> _saveTiles() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> tilesJson =
        _tiles.map((tile) => jsonEncode(tile)).toList();
    await prefs.setStringList('tiles', tilesJson);
  }

  // Add a new tile and save to SharedPreferences
  void addTile(String text, String pageNumber) {
    _tiles.add({
      'name': text,
      'date': DateTime.now().toIso8601String(),
      'page': pageNumber,
    });
    _saveTiles();
    notifyListeners(); // Notify listeners to update the UI
  }

  void moveTile(int oldIndex, int newIndex) {
    final tile = _tiles.removeAt(oldIndex);
    _tiles.insert(newIndex, tile);
    _saveTiles();
  }

  void resetTileDate(int? tileIndex) {
    if (tileIndex != null) {
      _tiles[tileIndex]['date'] = DateTime.now().toIso8601String();
    }
    _saveTiles();
    notifyListeners();
  }

  void updateTileData(int tileIndex, String text, String pageNumber) {
    _tiles[tileIndex]['name'] = text;
    _tiles[tileIndex]['page'] = pageNumber;
    _saveTiles();
    notifyListeners();
  }

  dynamic getTileData(int? tileIndex) {
    if (tileIndex == null) {
      return null;
    } else {
      return _tiles[tileIndex];
    }
  }

  void deleteTile(int tileIndex) {
    _tiles.removeAt(tileIndex);
    _saveTiles();
  }

  void sortTilesByDate() {
    // sort tiles by date, oldest to newest
    _tiles.sort((a, b) => a['date'].compareTo(b['date']));
    _saveTiles();
    notifyListeners();
  }

  void sortTilesByPage() {
    // sort tiles by page number
    _tiles.sort((a, b) {
      var pageA = a.containsKey('page') ? int.parse(a['page']) : 0;
      var pageB = b.containsKey('page') ? int.parse(b['page']) : 0;

      return pageA.compareTo(pageB);
    });
    _saveTiles();
    notifyListeners();
  }
}
