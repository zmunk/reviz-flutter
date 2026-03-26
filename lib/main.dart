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
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.green.shade200, brightness: Brightness.light),
        useMaterial3: true,
        ),
      home: Authenticator(
        child: MyHomePage(title: 'Murajaa'),
      ),
    ),
  );
}

// Provides auth state to descendants via AuthScope.of(context)
class AuthScope extends InheritedWidget {
  final GoogleSignInUserData? userData;
  final VoidCallback onSignOut;

  const AuthScope({
    super.key,
    required this.userData,
    required this.onSignOut,
    required super.child,
  });

  static AuthScope? of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AuthScope>();
  }

  bool get isSignedIn => userData != null;

  @override
  bool updateShouldNotify(AuthScope oldWidget) {
    return userData != oldWidget.userData;
  }
}

// Authenticator wraps any child and handles all sign-in/sign-out logic.
// Access auth state anywhere below via AuthScope.of(context).
class Authenticator extends StatefulWidget {
  final Widget child;

  const Authenticator({super.key, required this.child});

  @override
  State<Authenticator> createState() => _AuthenticatorState();
}

class _AuthenticatorState extends State<Authenticator> {
  GoogleSignInUserData? _userData;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _platform.authenticationEvents?.listen((AuthenticationEvent authEvent) {
      setState(() {
        switch (authEvent) {
          case AuthenticationEventSignIn():
            final String? idToken = authEvent.authenticationTokens.idToken;
            _createSession(idToken!);
            _userData = authEvent.user;

          case AuthenticationEventSignOut():
          case AuthenticationEventException():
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
    final response =
        await dio.post('/auth/session', data: {'idToken': idToken});
    if (response.statusCode != 200) throw Exception('Session creation failed');
  }

  Future<void> _attemptAutoSignIn() async {
    try {
      final response = await dio.get('/auth/session');
      if (response.statusCode == 200) {
        final data = response.data;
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
    _platform.signOut(const SignOutParams());
    try {
      await dio.post('/auth/signout');
    } catch (e) {
      print('Failed to sign out: $e');
    }
    setState(() {
      _userData = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const MaterialApp(home: Scaffold());

    return AuthScope(
      userData: _userData,
      onSignOut: _handleSignOut,
      child: widget.child,
    );
  }
}

// ------------------------------------------------------------------
// Example: how to use auth state inside any descendant widget
// ------------------------------------------------------------------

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
    final auth = AuthScope.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (_selectionModeEnabled) {
          _exitSelectionMode();
        } else if (Navigator.canPop(context)) {
          Navigator.of(context).pop();
        } else {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          leading: _selectionModeEnabled
              ? IconButton(
                  icon: Icon(Icons.close,
                      color: Theme.of(context).colorScheme.onPrimary),
                  onPressed: _exitSelectionMode,
                )
              : null,
          backgroundColor: _selectionModeEnabled
              ? Theme.of(context).colorScheme.tertiary
              : Theme.of(context).colorScheme.secondary,
          title: _selectionModeEnabled
              ? SizedBox.shrink()
              : Center(
                  child: Image.asset('assets/murajaa.png', height: 50),
                ),
          actions: !(auth?.isSignedIn == true)
              ? []
              : _selectionModeEnabled
                  ? [
                      IconButton(
                        icon: Icon(Icons.delete_outline,
                            color: Theme.of(context).colorScheme.onPrimary),
                        onPressed: () =>
                            _tileListKey.currentState?.deleteSelectedTile(),
                      ),
                      SizedBox(width: 8),
                      IconButton(
                        icon: Icon(Icons.drive_file_rename_outline,
                            color: Theme.of(context).colorScheme.onPrimary),
                        onPressed: () {
                          dynamic tileData = _tileListKey.currentState
                                  ?.getSelectedTileData() ??
                              {};
                          showDialog(
                            context: context,
                            builder: (context) => InputDialog(
                              title: "Edit Task",
                              submitButtonName: "Save",
                              onSubmit: (text, pageNumber) {
                                _tileListKey.currentState
                                    ?.updateTileName(text, pageNumber);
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
                        child: Icon(Icons.sort,
                            color: Theme.of(context).colorScheme.onSecondary),
                        onSelected: (item) {
                          if (item == "last_revision") {
                            widget.tileListNotifier.sortTilesByDate();
                          } else if (item == "page_number") {
                            widget.tileListNotifier.sortTilesByPage();
                          } else if (item == "signout") {
                            if (auth != null) {
                              auth.onSignOut();
                            } else {
                              print("ERROR: cannot sign out. auth is null");
                            }
                          }
                        },
                        itemBuilder: (context) {
                          const double spacing = 8;
                          return [
                            PopupMenuItem(
                              value: "last_revision",
                              child: Row(children: [
                                Icon(Icons.timelapse),
                                SizedBox(width: spacing),
                                Text("Sort by last revision"),
                              ]),
                            ),
                            PopupMenuItem(
                              value: "page_number",
                              child: Row(children: [
                                Icon(Icons.import_contacts),
                                SizedBox(width: spacing),
                                Text("Sort by page order"),
                              ]),
                            ),
                            PopupMenuItem(
                              value: "signout",
                              child: Row(children: [
                                Icon(Icons.exit_to_app),
                                SizedBox(width: spacing),
                                Text("Sign out"),
                              ]),
                            ),
                          ];
                        },
                      ),
                      SizedBox(width: 12),
                    ],
        ),
        // -------------------------------------------------------
        // auth is available here — show sign-in or the tile list
        // -------------------------------------------------------
        body: auth?.isSignedIn == true
            ? ScrollableTileList(
                key: _tileListKey,
                tileListNotifier: widget.tileListNotifier,
                onSelection: _tileSelected,
                isSelectionModeEnabled: isSelectionModeEnabled,
              )
            : Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GoogleSignInButton(),
                  ],
                ),
              ),
        floatingActionButton: auth?.isSignedIn == true
            ? FloatingActionButton(
                onPressed: () {
                  if (_selectionModeEnabled) {
                    _tileListKey.currentState?.resetSelectedTileDate();
                    HapticFeedback.lightImpact();
                  } else {
                    showDialog(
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
                tooltip: _selectionModeEnabled ? 'Reset date' : 'Create new task',
                backgroundColor: _selectionModeEnabled
                    ? Colors.green
                    : Theme.of(context).colorScheme.primary,
                shape: _selectionModeEnabled ? CircleBorder() : null,
                child: Icon(
                  _selectionModeEnabled ? Icons.done : Icons.add,
                  color: Colors.white,
                ),
              )
            : null,
      ),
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

        if (tiles.isEmpty) {
          return Center(child: Text('Start by creating a new task'));
        }

        return ReorderableListView(
          buildDefaultDragHandles: false, // Disable default right handle
          onReorder: (int oldIndex, int newIndex) async {
            if (oldIndex < newIndex) newIndex -= 1;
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
                              horizontal: 12.0, vertical: 6.0),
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
                              color: Colors.white,
                              fontSize: 12.0,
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

class MaxValueInputFormatter extends TextInputFormatter {
  final int maxValue;

  MaxValueInputFormatter(this.maxValue);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Try to parse the new value
    if (newValue.text.isEmpty) return newValue;
    int? value = int.tryParse(newValue.text);

    // If it's not a valid number or exceeds max value, reject the change
    if (value == null || value > maxValue) return oldValue;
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
    _pageNumberController =
        TextEditingController(text: widget.initialPageNumber);
  }

  InputDecoration _getInputDecoration(BuildContext context,
      [String? hintText]) {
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
      title: Text(widget.title,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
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
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        ),
        TextButton(
          onPressed: () {
            if (_controller.text.isNotEmpty) {
              Navigator.of(context).pop(); // Close the dialog
              widget.onSubmit(_controller.text, _pageNumberController.text);
            }
          },
          child: Text(widget.submitButtonName,
              style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        ),
      ],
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
      if (mounted) setState(() => _loaded = true);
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
    if (tileIndex == null) return null;
    return _tiles[tileIndex];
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
