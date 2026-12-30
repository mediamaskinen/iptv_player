import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cinemeta_service.dart';
import 'opensubtitles_service.dart';
import 'playback_position_store.dart';
import 'player_settings.dart';
import 'xtream_service.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await PlayerSettings.load();
  await StreamInfoSettings.load();
  await SubtitleLanguageSettings.load();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IPTV Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0F12),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blueAccent,
          brightness: Brightness.dark,
        ),
        focusColor: Colors.blueAccent.withValues(alpha: 0.35),
      ),
      home: const StartupGate(),
    );
  }
}

class StartupGate extends StatefulWidget {
  const StartupGate({super.key});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  XtreamService? _service;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSavedLogin();
  }

  Future<void> _loadSavedLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString('xtream_url');
    final user = prefs.getString('xtream_user');
    final pass = prefs.getString('xtream_pass');

    if (url != null && user != null && pass != null && url.isNotEmpty) {
      _service = XtreamService(serverUrl: url, username: user, password: pass);
    }
    setState(() => _loading = false);
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    setState(() => _service = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_service == null) {
      return LoginScreen(
        onLoggedIn: (service) => setState(() => _service = service),
      );
    }
    return MainShell(service: _service!, onLogout: _logout);
  }
}

class LoginScreen extends StatefulWidget {
  final ValueChanged<XtreamService> onLoggedIn;
  const LoginScreen({super.key, required this.onLoggedIn});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final service = XtreamService(
        serverUrl: _urlCtrl.text,
        username: _userCtrl.text.trim(),
        password: _passCtrl.text.trim(),
      );
      final ok = await service.checkLogin();
      if (!ok) {
        setState(() => _error = 'Inloggning misslyckades. Kontrollera uppgifterna.');
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('xtream_url', service.serverUrl);
      await prefs.setString('xtream_user', service.username);
      await prefs.setString('xtream_pass', service.password);
      widget.onLoggedIn(service);
    } catch (e) {
      setState(() => _error = 'Kunde inte ansluta: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Xtream Codes Login',
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Server-URL',
                      hintText: 'http://exempel.se:8080',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _userCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Användarnamn',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Lösenord',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Logga in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Huvudskal med sidomeny
class MainShell extends StatefulWidget {
  final XtreamService service;
  final VoidCallback onLogout;
  const MainShell({super.key, required this.service, required this.onLogout});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  bool _hideNav = false;

  @override
  Widget build(BuildContext context) {
    final pages = [
      LiveTvScreen(
        service: widget.service,
        onFullscreenChanged: (isFs) {
          if (mounted && _hideNav != isFs) {
            setState(() => _hideNav = isFs);
          }
        },
      ),
      CinemetaVodScreen(service: widget.service, isSeries: false),
      CinemetaVodScreen(service: widget.service, isSeries: true),
      SettingsScreen(onLogout: widget.onLogout),
    ];

    return Scaffold(
      body: Row(
        children: [
          if (!_hideNav) ...[
            NavigationRail(
              backgroundColor: const Color(0xFF14161B),
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) =>
                  setState(() => _selectedIndex = idx),
              labelType: NavigationRailLabelType.all,
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.live_tv_outlined),
                  selectedIcon: Icon(Icons.live_tv),
                  label: Text('Live TV'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.movie_outlined),
                  selectedIcon: Icon(Icons.movie),
                  label: Text('Filmer'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.tv_outlined),
                  selectedIcon: Icon(Icons.tv),
                  label: Text('Serier'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: Text('Inställningar'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
          ],
          Expanded(child: pages[_selectedIndex]),
        ],
      ),
    );
  }
}

/// Returnerar hur mycket undertextstorleken ska ändras för en tangenttryckning.
double? _subtitleSizeDeltaForKey(LogicalKeyboardKey key) {
  if (key == LogicalKeyboardKey.equal ||
      key == LogicalKeyboardKey.add ||
      key == LogicalKeyboardKey.numpadAdd ||
      key == LogicalKeyboardKey.bracketRight) {
    return 2.0;
  }
  if (key == LogicalKeyboardKey.minus ||
      key == LogicalKeyboardKey.numpadSubtract ||
      key == LogicalKeyboardKey.bracketLeft) {
    return -2.0;
  }
  return null;
}

/// Väljer automatiskt inbäddad undertext som matchar valt standardspråk.
/// Om ingen matchar stängs undertexter av så att t.ex. danska inte väljs av misstag.
bool _autoSelectSubtitleTrack(
    Player player, Tracks tracks, bool alreadyApplied) {
  final candidates = tracks.subtitle
      .where((t) => t.id != 'auto' && t.id != 'no')
      .toList();
  if (candidates.isEmpty) return false;
  if (alreadyApplied) return true;

  final preferred = SubtitleLanguageSettings.preferred.value;
  final match = candidates.firstWhere(
    (t) => OpenSubtitlesService.matchesTrackLanguage(
      '${t.title ?? ''} ${t.language ?? ''}',
      preferred,
    ),
    orElse: () => const SubtitleTrack('', null, null),
  );
  player.setSubtitleTrack(match.id.isNotEmpty ? match : SubtitleTrack.no());
  return true;
}

/// ================= LIVE TV (TiviMate-känsla) =================
class LiveTvScreen extends StatefulWidget {
  final XtreamService service;
  final ValueChanged<bool>? onFullscreenChanged;
  const LiveTvScreen({
    super.key,
    required this.service,
    this.onFullscreenChanged,
  });

  @override
  State<LiveTvScreen> createState() => _LiveTvScreenState();
}

class _LiveTvScreenState extends State<LiveTvScreen> {
  static const String _favCategoryId = '__favorites__';
  static const String _prefsHiddenLiveCategories = 'hidden_live_category_ids';

  late final player = Player(
    configuration: PlayerConfiguration(bufferSize: PlayerSettings.bufferBytes),
  );
  late final controller = VideoController(player);

  List<XtreamCategory> _allCategories = [];
  List<XtreamCategory> _categories = [];
  List<XtreamChannel> _allChannelsCache = [];
  List<XtreamChannel> _channels = [];
  Set<int> _favoriteIds = {};
  Set<String> _hiddenCategoryIds = {};

  String? _selectedCategoryId;
  XtreamChannel? _activeChannel;
  bool _loadingCategories = true;
  bool _loadingChannels = false;

  static const MethodChannel _windowChannel = MethodChannel('app.window/fullscreen');
  StreamSubscription<Tracks>? _tracksSub;
  bool _autoSubtitleApplied = false;
  bool _isFullscreen = false;
  bool _showOsd = false;
  Timer? _osdTimer;
  final FocusNode _fullscreenFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _loadSubStyle();
    _tracksSub = player.stream.tracks.listen((tracks) {
      if (!mounted) return;
      _autoSubtitleApplied =
          _autoSelectSubtitleTrack(player, tracks, _autoSubtitleApplied);
    });
    _initData();
  }

  @override
  void dispose() {
    _tracksSub?.cancel();
    _osdTimer?.cancel();
    _fullscreenFocusNode.dispose();
    player.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('favorite_stream_ids') ?? [];
    _favoriteIds = saved.map((e) => int.tryParse(e)).whereType<int>().toSet();
    final hidden = prefs.getStringList(_prefsHiddenLiveCategories) ?? [];
    _hiddenCategoryIds = hidden.toSet();
    await _loadCategories();
  }

  Future<void> _toggleFavorite(XtreamChannel channel) async {
    setState(() {
      if (_favoriteIds.contains(channel.streamId)) {
        _favoriteIds.remove(channel.streamId);
      } else {
        _favoriteIds.add(channel.streamId);
      }
      if (_selectedCategoryId == _favCategoryId) {
        _channels = _allChannelsCache
            .where((c) => _favoriteIds.contains(c.streamId))
            .toList();
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'favorite_stream_ids',
      _favoriteIds.map((e) => e.toString()).toList(),
    );
  }

  List<XtreamCategory> _visibleCategories() {
    return _allCategories
        .where((c) => !_hiddenCategoryIds.contains(c.id))
        .toList();
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await widget.service.getLiveCategories();
      final favCat = XtreamCategory(id: _favCategoryId, name: '★ Favoriter');
      final visible = cats.where((c) => !_hiddenCategoryIds.contains(c.id)).toList();
      setState(() {
        _allCategories = cats;
        _categories = [favCat, ...visible];
        _loadingCategories = false;
      });
      if (_favoriteIds.isNotEmpty) {
        _selectCategory(_favCategoryId);
      } else if (visible.isNotEmpty) {
        _selectCategory(visible.first.id);
      } else {
        setState(() {
          _selectedCategoryId = null;
          _channels = [];
          _activeChannel = null;
        });
      }
    } catch (_) {
      setState(() => _loadingCategories = false);
    }
  }

  Future<void> _saveHiddenCategories() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsHiddenLiveCategories, _hiddenCategoryIds.toList());
  }

  Future<void> _openCategoryManager() async {
    final tempHidden = Set<String>.from(_hiddenCategoryIds);
    final searchCtrl = TextEditingController();
    String query = '';
    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final filtered = _allCategories.where((cat) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return cat.name.toLowerCase().contains(q);
            }).toList();
            return AlertDialog(
              title: const Text('Visa/dölj grupper'),
              content: SizedBox(
                width: 900,
                height: 560,
                child: _allCategories.isEmpty
                    ? const Center(child: Text('Inga grupper tillgängliga.'))
                    : Column(
                        children: [
                          TextField(
                            controller: searchCtrl,
                            autofocus: true,
                            decoration: InputDecoration(
                              hintText: 'Filtrera grupper (t.ex. SE)',
                              prefixIcon: const Icon(Icons.search),
                              border: const OutlineInputBorder(),
                              isDense: true,
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Rensa filter',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        searchCtrl.clear();
                                        setDialogState(() => query = '');
                                      },
                                    ),
                            ),
                            onChanged: (value) =>
                                setDialogState(() => query = value.trim()),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              query.isEmpty
                                  ? '${_allCategories.length} grupper'
                                  : '${filtered.length} av ${_allCategories.length} grupper',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: filtered.isEmpty
                                ? const Center(
                                    child: Text('Inga grupper matchar filtret.'),
                                  )
                                : GridView.builder(
                                    itemCount: filtered.length,
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      mainAxisExtent: 44,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 2,
                                    ),
                                    itemBuilder: (context, i) {
                                      final cat = filtered[i];
                                      final visible = !tempHidden.contains(cat.id);
                                      return CheckboxListTile(
                                        value: visible,
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        visualDensity: VisualDensity.compact,
                                        controlAffinity:
                                            ListTileControlAffinity.leading,
                                        title: Text(
                                          cat.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onChanged: (value) {
                                          setDialogState(() {
                                            if (value == true) {
                                              tempHidden.remove(cat.id);
                                            } else {
                                              tempHidden.add(cat.id);
                                            }
                                          });
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setDialogState(() {
                      for (final cat in filtered) {
                        tempHidden.remove(cat.id);
                      }
                    });
                  },
                  child: Text(query.isEmpty ? 'Visa alla' : 'Visa matchande'),
                ),
                TextButton(
                  onPressed: () {
                    setDialogState(() {
                      for (final cat in filtered) {
                        tempHidden.add(cat.id);
                      }
                    });
                  },
                  child: Text(query.isEmpty ? 'Dölj alla' : 'Dölj matchande'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Avbryt'),
                ),
                FilledButton(
                  onPressed: () async {
                    setState(() {
                      _hiddenCategoryIds = Set<String>.from(tempHidden);
                      final visible = _visibleCategories();
                      _categories = [
                        XtreamCategory(id: _favCategoryId, name: '★ Favoriter'),
                        ...visible,
                      ];
                      if (_selectedCategoryId != null &&
                          _selectedCategoryId != _favCategoryId &&
                          _hiddenCategoryIds.contains(_selectedCategoryId!)) {
                        _selectedCategoryId = null;
                        _channels = [];
                        _activeChannel = null;
                      }
                    });
                    await _saveHiddenCategories();
                    if (context.mounted) Navigator.pop(context);
                    if (_selectedCategoryId == null) {
                      final visible = _visibleCategories();
                      if (_favoriteIds.isNotEmpty) {
                        await _selectCategory(_favCategoryId);
                      } else if (visible.isNotEmpty) {
                        await _selectCategory(visible.first.id);
                      }
                    }
                  },
                  child: const Text('Spara'),
                ),
              ],
            );
          },
        );
      },
    );
    // Dispose after dialog exit animation to avoid "used after being disposed".
    await Future<void>.delayed(const Duration(milliseconds: 300));
    searchCtrl.dispose();
  }

  Future<void> _selectCategory(String categoryId) async {
    setState(() {
      _selectedCategoryId = categoryId;
      _loadingChannels = true;
    });
    try {
      if (categoryId == _favCategoryId) {
        if (_allChannelsCache.isEmpty) {
          _allChannelsCache = await widget.service.getLiveStreams();
        }
        setState(() {
          _channels = _allChannelsCache
              .where((c) => _favoriteIds.contains(c.streamId))
              .toList();
          _loadingChannels = false;
        });
      } else {
        final chans = await widget.service.getLiveStreams(categoryId: categoryId);
        setState(() {
          _channels = chans;
          _loadingChannels = false;
        });
      }
    } catch (_) {
      setState(() => _loadingChannels = false);
    }
  }

  void _playChannel(XtreamChannel channel, {bool enterFullscreenIfSame = true}) {
    if (enterFullscreenIfSame &&
        _activeChannel?.streamId == channel.streamId &&
        !_isFullscreen) {
      _enterFullscreen();
      return;
    }

    setState(() => _activeChannel = channel);
    _autoSubtitleApplied = false;
    player.open(Media(widget.service.getLiveStreamUrl(channel.streamId)));
    _loadEpg(channel.streamId);
    if (_isFullscreen) _triggerOsd();
  }

  List<XtreamEpgProgram> _epgPrograms = [];
  bool _loadingEpg = false;
  SubtitleStyleConfig _subStyle = const SubtitleStyleConfig();

  Future<void> _loadSubStyle() async {
    final style = await SubtitleStyleConfig.load();
    if (mounted) setState(() => _subStyle = style);
  }

  Future<void> _adjustSubtitleSize(double delta) async {
    final newSize = (_subStyle.fontSize + delta).clamp(18.0, 60.0).toDouble();
    if (newSize == _subStyle.fontSize) return;
    final updated = SubtitleStyleConfig(
      fontSize: newSize,
      textColorKey: _subStyle.textColorKey,
      bgOpacity: _subStyle.bgOpacity,
    );
    setState(() => _subStyle = updated);
    await SubtitleStyleConfig.save(
      fontSize: updated.fontSize,
      textColorKey: updated.textColorKey,
      bgOpacity: updated.bgOpacity,
    );
  }

  Future<void> _openLiveAudioTrackSheet() async {
    if (_activeChannel == null || !mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16181D),
      builder: (_) => _AudioTrackPickerSheet(player: player),
    );
    if (_isFullscreen && mounted) {
      _fullscreenFocusNode.requestFocus();
    }
  }

  Future<void> _openLiveSubtitleSheet() async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = prefs.getString(OpenSubtitlesService.prefsApiKey) ?? '';
    final defaultLang = prefs.getString(OpenSubtitlesService.prefsLanguage) ??
        OpenSubtitlesService.defaultLanguage;

    if (!mounted) return;
    await _loadSubStyle();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF16181D),
      builder: (_) => _SubtitlePickerSheet(
        player: player,
        initialQuery: _activeChannel?.name ?? '',
        apiKey: apiKey,
        initialLanguage: defaultLang,
      ),
    );
  }

  SubtitleViewConfiguration _buildSubtitleConfig() {
    return SubtitleViewConfiguration(
      style: TextStyle(
        height: 1.4,
        fontSize: _subStyle.fontSize,
        color: _subStyle.textColor,
        backgroundColor: _subStyle.backgroundColor,
        fontWeight: FontWeight.w500,
      ),
      textAlign: TextAlign.center,
      padding: const EdgeInsets.all(24.0),
    );
  }

  Future<void> _loadEpg(int streamId) async {
    setState(() {
      _loadingEpg = true;
      _epgPrograms = [];
    });
    try {
      final list = await widget.service.getShortEpg(streamId);
      if (!mounted || _activeChannel?.streamId != streamId) return;
      setState(() => _epgPrograms = list);
    } catch (_) {
      // Ignore EPG errors silently so playback isn't disrupted
    } finally {
      if (mounted && _activeChannel?.streamId == streamId) {
        setState(() => _loadingEpg = false);
      }
    }
  }

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '--:--';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _setNativeFullscreen(bool enter) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return;
    try {
      await _windowChannel.invokeMethod<bool>(enter ? 'enter' : 'exit');
    } catch (_) {
      // Ignore if native channel is unavailable (e.g. during hot reload before restart).
    }
  }

  Future<void> _enterFullscreen() async {
    if (_activeChannel == null) return;
    setState(() => _isFullscreen = true);
    widget.onFullscreenChanged?.call(true);
    _triggerOsd();
    await _setNativeFullscreen(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fullscreenFocusNode.requestFocus();
    });
  }

  Future<void> _exitFullscreen() async {
    _osdTimer?.cancel();
    setState(() {
      _isFullscreen = false;
      _showOsd = false;
    });
    widget.onFullscreenChanged?.call(false);
    await _setNativeFullscreen(false);
  }

  void _triggerOsd() {
    _osdTimer?.cancel();
    setState(() => _showOsd = true);
    _osdTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showOsd = false);
    });
  }

  void _zapChannel(int delta) {
    if (_channels.isEmpty || _activeChannel == null) return;
    final currentIndex =
        _channels.indexWhere((c) => c.streamId == _activeChannel!.streamId);
    if (currentIndex == -1) return;
    final nextIndex = (currentIndex + delta) % _channels.length;
    final wrappedIndex = nextIndex < 0 ? _channels.length - 1 : nextIndex;
    _playChannel(_channels[wrappedIndex], enterFullscreenIfSame: false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isFullscreen && _activeChannel != null) {
      return Focus(
        focusNode: _fullscreenFocusNode,
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.escape ||
              event.logicalKey == LogicalKeyboardKey.goBack ||
              event.logicalKey == LogicalKeyboardKey.backspace) {
            _exitFullscreen();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
            _zapChannel(-1);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            _zapChannel(1);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.keyA) {
            _triggerOsd();
            _openLiveAudioTrackSheet();
            return KeyEventResult.handled;
          }
          final subDelta = _subtitleSizeDeltaForKey(event.logicalKey);
          if (subDelta != null) {
            _adjustSubtitleSize(subDelta);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          onTap: _exitFullscreen,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                color: Colors.black,
                child: Video(
                  controller: controller,
                  controls: NoVideoControls,
                  subtitleViewConfiguration: _buildSubtitleConfig(),
                ),
              ),
              Positioned(
                top: 20,
                left: 20,
                child: _StreamInfoOverlay(
                  key: ValueKey('stream_info_fs_${_activeChannel?.streamId}'),
                  player: player,
                ),
              ),
              AnimatedOpacity(
                opacity: _showOsd ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 250),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(28),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xD9111318),
                      borderRadius: BorderRadius.circular(14),
                      border:
                          Border.all(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    child: Row(
                      children: [
                        if (_activeChannel!.iconUrl != null &&
                            _activeChannel!.iconUrl!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: Image.network(
                              _activeChannel!.iconUrl!,
                              width: 48,
                              height: 48,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.tv, size: 36),
                            ),
                          ),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_activeChannel!.name,
                                  style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text('Upp/Ner: byt kanal  •  A: ljudspår  •  Esc / Klick: tillbaka',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color:
                                          Colors.white.withValues(alpha: 0.65))),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Ljudspår',
                          icon: const Icon(Icons.audiotrack),
                          onPressed: _openLiveAudioTrackSheet,
                        ),
                        IconButton(
                          tooltip: 'Undertexter',
                          icon: const Icon(Icons.subtitles),
                          onPressed: _openLiveSubtitleSheet,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final subDelta = _subtitleSizeDeltaForKey(event.logicalKey);
        if (subDelta != null) {
          _adjustSubtitleSize(subDelta);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(_activeChannel?.name ?? 'Live TV'),
        backgroundColor: const Color(0xFF16181D),
        actions: [
          IconButton(
            tooltip: 'Visa/dölj grupper',
            icon: const Icon(Icons.filter_list),
            onPressed: _openCategoryManager,
          ),
          if (_channels.isNotEmpty)
            TextButton.icon(
              icon: const Icon(Icons.view_agenda_outlined, size: 18),
              label: const Text('EPG-guide'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _GroupEpgScreen(
                      service: widget.service,
                      channels: _channels,
                      onSelectChannel: (ch) {
                        Navigator.pop(context);
                        _playChannel(ch, enterFullscreenIfSame: false);
                      },
                    ),
                  ),
                );
              },
            ),
          if (_activeChannel != null)
            IconButton(
              tooltip: 'Ljudspår',
              icon: const Icon(Icons.audiotrack),
              onPressed: _openLiveAudioTrackSheet,
            ),
          if (_activeChannel != null)
            IconButton(
              tooltip: 'Undertexter',
              icon: const Icon(Icons.subtitles),
              onPressed: _openLiveSubtitleSheet,
            ),
          if (_activeChannel != null)
            IconButton(
              tooltip: 'Helskärm',
              icon: const Icon(Icons.fullscreen),
              onPressed: _enterFullscreen,
            ),
        ],
      ),
      body: Row(
        children: [
          SizedBox(
            width: 220,
            child: _loadingCategories
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Grupper',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _openCategoryManager,
                              child: const Text('Hantera'),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      if (_visibleCategories().isEmpty && !_loadingCategories)
                        const Expanded(
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'Alla grupper är dolda.\nTryck på "Hantera" för att visa några igen.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white54),
                              ),
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView.builder(
                            itemCount: _categories.length,
                            itemBuilder: (context, i) {
                              final cat = _categories[i];
                              final selected = cat.id == _selectedCategoryId;
                              return _TvFocusTile(
                                selected: selected,
                                onTap: () => _selectCategory(cat.id),
                                child: Text(
                                  cat.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                    color: cat.id == _favCategoryId
                                        ? Colors.amber
                                        : Colors.white,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
          ),
          const VerticalDivider(width: 1),
          SizedBox(
            width: 280,
            child: _loadingChannels
                ? const Center(child: CircularProgressIndicator())
                : _channels.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'Inga kanaler här ännu.\nStjärnmarkera kanaler för att lägga dem i Favoriter.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white54),
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _channels.length,
                        itemBuilder: (context, i) {
                          final ch = _channels[i];
                          final playing = ch.streamId == _activeChannel?.streamId;
                          final isFav = _favoriteIds.contains(ch.streamId);
                          return _TvFocusTile(
                            selected: playing,
                            onTap: () => _playChannel(ch),
                            child: Row(
                              children: [
                                if (ch.iconUrl != null && ch.iconUrl!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: Image.network(
                                      ch.iconUrl!,
                                      width: 28,
                                      height: 28,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) =>
                                          const Icon(Icons.tv, size: 18),
                                    ),
                                  )
                                else
                                  const Padding(
                                    padding: EdgeInsets.only(right: 10),
                                    child: Icon(Icons.tv, size: 18),
                                  ),
                                Expanded(
                                  child: Text(ch.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                IconButton(
                                  iconSize: 18,
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    isFav ? Icons.star : Icons.star_border,
                                    color:
                                        isFav ? Colors.amber : Colors.white38,
                                  ),
                                  onPressed: () => _toggleFavorite(ch),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    color: Colors.black,
                    width: double.infinity,
                    child: _activeChannel == null
                        ? (_channels.isEmpty
                            ? const Center(
                                child: Text(
                                    'Välj en kanal i listan för att börja titta'))
                            : _GroupEpgScreen(
                                key: ValueKey(
                                    'inline_epg_${_channels.length}_${_channels.first.streamId}'),
                                service: widget.service,
                                channels: _channels,
                                onSelectChannel: (ch) => _playChannel(
                                  ch,
                                  enterFullscreenIfSame: false,
                                ),
                              ))
                        : GestureDetector(
                            onTap: _enterFullscreen,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Video(
                                  controller: controller,
                                  controls: NoVideoControls,
                                  subtitleViewConfiguration:
                                      _buildSubtitleConfig(),
                                ),
                                Positioned(
                                  top: 10,
                                  left: 10,
                                  child: _StreamInfoOverlay(
                                    key: ValueKey(
                                        'stream_info_${_activeChannel?.streamId}'),
                                    player: player,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
                if (_activeChannel != null) ...[
                  const Divider(height: 1),
                  Container(
                    height: 190,
                    width: double.infinity,
                    color: const Color(0xFF12141A),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.tv,
                                size: 16, color: Colors.blueAccent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'EPG • ${_activeChannel!.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (_loadingEpg)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: _epgPrograms.isEmpty
                              ? Center(
                                  child: Text(
                                    _loadingEpg
                                        ? 'Hämtar TV-tablå...'
                                        : 'Ingen EPG-information tillgänglig för denna kanal.',
                                    style:
                                        const TextStyle(color: Colors.white54),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: _epgPrograms.length,
                                  separatorBuilder: (_, __) =>
                                      const Divider(height: 8),
                                  itemBuilder: (context, index) {
                                    final p = _epgPrograms[index];
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              '${_fmtTime(p.start)}–${_fmtTime(p.end)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: p.isNow
                                                    ? Colors.blueAccent
                                                    : Colors.white54,
                                                fontWeight: p.isNow
                                                    ? FontWeight.w600
                                                    : FontWeight.normal,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                p.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: p.isNow
                                                      ? FontWeight.w600
                                                      : FontWeight.normal,
                                                ),
                                              ),
                                            ),
                                            if (p.isNow)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.blueAccent
                                                      .withValues(alpha: 0.2),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: const Text(
                                                  'NU',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color: Colors.blueAccent,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (p.isNow) ...[
                                          const SizedBox(height: 4),
                                          LinearProgressIndicator(
                                            value: p.progress,
                                            minHeight: 3,
                                            backgroundColor: Colors.white12,
                                          ),
                                        ],
                                        if (p.description.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            p.description,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.white54,
                                            ),
                                          ),
                                        ],
                                      ],
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// ================= MULTI-KANAL EPG-GUIDE (TIDSLINJE) =================
class _GroupEpgScreen extends StatefulWidget {
  final XtreamService service;
  final List<XtreamChannel> channels;
  final void Function(XtreamChannel) onSelectChannel;

  const _GroupEpgScreen({
    super.key,
    required this.service,
    required this.channels,
    required this.onSelectChannel,
  });

  @override
  State<_GroupEpgScreen> createState() => _GroupEpgScreenState();
}

class _GroupEpgScreenState extends State<_GroupEpgScreen> {
  static const double _channelColWidth = 190;
  static const double _rowHeight = 56;
  static const double _pixelsPerMinute = 3.0; // 180 px per timme
  static const int _hoursBack = 6;
  static const int _hoursForward = 24;

  DateTime get _timelineStart {
    final now = DateTime.now();
    final roundedHour = DateTime(now.year, now.month, now.day, now.hour);
    return roundedHour.subtract(const Duration(hours: _hoursBack));
  }

  DateTime get _timelineEnd =>
      _timelineStart.add(const Duration(hours: _hoursBack + _hoursForward));

  double get _timelineWidth =>
      (_hoursBack + _hoursForward) * 60 * _pixelsPerMinute;

  final ScrollController _hScrollCtrl = ScrollController();
  final ScrollController _headerScrollCtrl = ScrollController();

  final Map<int, List<XtreamEpgProgram>> _epgByChannel = {};
  final Set<int> _loadingIds = {};
  bool _disposed = false;

  @override
  void initState() {
    super.initState();

    // Synka horisontell scroll mellan tidsaxel och programrader
    _hScrollCtrl.addListener(() {
      if (_headerScrollCtrl.hasClients &&
          _headerScrollCtrl.offset != _hScrollCtrl.offset) {
        _headerScrollCtrl.jumpTo(_hScrollCtrl.offset);
      }
    });

    // Scrolla till "nu" direkt när vyn öppnas
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToNow());
    _loadAllInBatches();
  }

  @override
  void dispose() {
    _disposed = true;
    _hScrollCtrl.dispose();
    _headerScrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToNow() {
    if (!_hScrollCtrl.hasClients) return;
    final offset =
        DateTime.now().difference(_timelineStart).inMinutes * _pixelsPerMinute -
            80;
    final clamped =
        offset.clamp(0.0, _hScrollCtrl.position.maxScrollExtent).toDouble();
    _hScrollCtrl.jumpTo(clamped);
  }

  Future<void> _loadAllInBatches() async {
    // 1. Försök hämta full EPG via leverantörens xmltv.php (1 anrop för alla kanaler)
    final missingChannels = <XtreamChannel>[];
    try {
      final xmltv = await widget.service.getXmltvEpg();
      if (_disposed || !mounted) return;
      setState(() {
        for (final ch in widget.channels) {
          final epgId = ch.epgChannelId?.trim().toLowerCase() ?? '';
          final progs = epgId.isNotEmpty ? xmltv[epgId] : null;
          if (progs != null && progs.isNotEmpty) {
            _epgByChannel[ch.streamId] = progs;
          } else {
            missingChannels.add(ch);
          }
        }
      });
      debugPrint(
          'EPG MATCHED: ${widget.channels.length - missingChannels.length}/${widget.channels.length} via XMLTV, fallback: ${missingChannels.length}, sample ch.epgChannelId: ${widget.channels.take(5).map((c) => "${c.name}=${c.epgChannelId}").toList()}');
    } catch (_) {
      // Fallback till get_short_epg för alla kanaler om xmltv.php inte funkar
      missingChannels.addAll(widget.channels);
    }

    // 2. Fallback: hämta get_short_epg för eventuella kanaler som saknade XMLTV-träff
    const batchSize = 5;
    for (var i = 0; i < missingChannels.length; i += batchSize) {
      if (_disposed) return;
      final batch = missingChannels.skip(i).take(batchSize).toList();
      if (mounted) {
        setState(() => _loadingIds.addAll(batch.map((c) => c.streamId)));
      }
      await Future.wait(batch.map((ch) async {
        try {
          final progs =
              await widget.service.getShortEpg(ch.streamId, limit: 40);
          if (!_disposed && mounted) {
            setState(() {
              _epgByChannel[ch.streamId] = progs;
              _loadingIds.remove(ch.streamId);
            });
          }
        } catch (_) {
          if (!_disposed && mounted) {
            setState(() {
              _epgByChannel[ch.streamId] = const [];
              _loadingIds.remove(ch.streamId);
            });
          }
        }
      }));
    }
  }

  String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final nowX =
        DateTime.now().difference(_timelineStart).inMinutes * _pixelsPerMinute;
    final totalHours = _hoursBack + _hoursForward;

    return Scaffold(
      appBar: AppBar(
        title: Text('EPG-guide (${widget.channels.length} kanaler)'),
        backgroundColor: const Color(0xFF16181D),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.my_location, size: 18),
            label: const Text('Nu'),
            onPressed: _scrollToNow,
          ),
        ],
      ),
      body: Column(
        children: [
          // Tidsaxel (fast överst)
          Container(
            height: 36,
            color: const Color(0xFF16181D),
            child: Row(
              children: [
                const SizedBox(
                  width: _channelColWidth,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'Kanal',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _headerScrollCtrl,
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    child: SizedBox(
                      width: _timelineWidth,
                      height: 36,
                      child: Stack(
                        children: [
                          for (var h = 0; h < totalHours; h++)
                            Positioned(
                              left: h * 60 * _pixelsPerMinute,
                              top: 0,
                              bottom: 0,
                              child: Container(
                                width: 60 * _pixelsPerMinute,
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.only(left: 8),
                                decoration: BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color:
                                          Colors.white.withValues(alpha: 0.12),
                                    ),
                                  ),
                                ),
                                child: Text(
                                  _fmtTime(
                                      _timelineStart.add(Duration(hours: h))),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ),
                          Positioned(
                            left: nowX,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 2,
                              color: Colors.blueAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Kanaler + horisontellt scrollbart programrutnät
          Expanded(
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Vänsterkolumn: Kanaler
                  SizedBox(
                    width: _channelColWidth,
                    child: Column(
                      children: widget.channels.map((ch) {
                        return InkWell(
                          onTap: () => widget.onSelectChannel(ch),
                          child: Container(
                            height: _rowHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF12141A),
                              border: Border(
                                bottom: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.08),
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 30,
                                  height: 22,
                                  child: (ch.iconUrl != null &&
                                          ch.iconUrl!.isNotEmpty)
                                      ? Image.network(
                                          ch.iconUrl!,
                                          fit: BoxFit.contain,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(Icons.tv, size: 18),
                                        )
                                      : const Icon(Icons.tv, size: 18),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    ch.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  // Höger: Program på tidslinje
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _hScrollCtrl,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: _timelineWidth,
                        child: Stack(
                          children: [
                            Column(
                              children: widget.channels.map((ch) {
                                final progs = _epgByChannel[ch.streamId];
                                final isLoading =
                                    _loadingIds.contains(ch.streamId);
                                return Container(
                                  height: _rowHeight,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: Colors.white
                                            .withValues(alpha: 0.08),
                                      ),
                                    ),
                                  ),
                                  child: isLoading && progs == null
                                      ? const Padding(
                                          padding: EdgeInsets.only(left: 12),
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2),
                                            ),
                                          ),
                                        )
                                      : Stack(
                                          children: _buildProgramBlocks(
                                              ch, progs ?? const []),
                                        ),
                                );
                              }).toList(),
                            ),
                            // Vertikal "NU"-linje genom alla rader
                            Positioned(
                              left: nowX,
                              top: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Container(
                                  width: 2,
                                  color:
                                      Colors.blueAccent.withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildProgramBlocks(
      XtreamChannel ch, List<XtreamEpgProgram> progs) {
    final blocks = <Widget>[];
    for (final p in progs) {
      if (p.start == null || p.end == null) continue;
      if (p.end!.isBefore(_timelineStart) ||
          p.start!.isAfter(_timelineEnd)) {
        continue;
      }
      final visibleStart =
          p.start!.isBefore(_timelineStart) ? _timelineStart : p.start!;
      final visibleEnd = p.end!.isAfter(_timelineEnd) ? _timelineEnd : p.end!;
      final left =
          visibleStart.difference(_timelineStart).inMinutes * _pixelsPerMinute;
      final width =
          visibleEnd.difference(visibleStart).inMinutes * _pixelsPerMinute;
      if (width < 4) continue;

      blocks.add(
        Positioned(
          left: left,
          top: 4,
          bottom: 4,
          width: width - 2,
          child: InkWell(
            onTap: () => widget.onSelectChannel(ch),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: p.isNow
                    ? Colors.blueAccent.withValues(alpha: 0.28)
                    : const Color(0xFF1E222B),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: p.isNow
                      ? Colors.blueAccent.withValues(alpha: 0.7)
                      : Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    p.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          p.isNow ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  Text(
                    '${_fmtTime(p.start!)}–${_fmtTime(p.end!)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.white54,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (blocks.isEmpty) {
      return const [
        Positioned(
          left: 12,
          top: 0,
          bottom: 0,
          child: Center(
            child: Text(
              'Ingen EPG',
              style: TextStyle(fontSize: 12, color: Colors.white30),
            ),
          ),
        ),
      ];
    }
    return blocks;
  }
}

/// ================= CINEMETA VOD (FILMER & SERIER) =================
class CinemetaVodScreen extends StatefulWidget {
  final XtreamService service;
  final bool isSeries;
  const CinemetaVodScreen({
    super.key,
    required this.service,
    required this.isSeries,
  });

  @override
  State<CinemetaVodScreen> createState() => _CinemetaVodScreenState();
}

class _CinemetaVodScreenState extends State<CinemetaVodScreen> {
  final _cinemeta = CinemetaService();
  final _searchCtrl = TextEditingController();

  List<CinemetaItem> _items = [];
  bool _loading = true;
  String _catalogId = 'top'; // 'top' = Populärt, 'year' = Nytt
  String _sortMode = 'default';

  double _parseRating(String? raw) {
    if (raw == null || raw.trim().isEmpty) return -1;
    return double.tryParse(raw.replaceAll(',', '.').trim()) ?? -1;
  }

  int _parseYear(String? raw) {
    if (raw == null || raw.trim().isEmpty) return -1;
    final matches = RegExp(r'\d{4}').allMatches(raw);
    if (matches.isEmpty) return -1;
    return int.tryParse(matches.last.group(0)!) ?? -1;
  }

  List<CinemetaItem> _sortedItems() {
    final list = List<CinemetaItem>.from(_items);
    switch (_sortMode) {
      case 'year_desc':
        list.sort((a, b) =>
            _parseYear(b.releaseInfo).compareTo(_parseYear(a.releaseInfo)));
        break;
      case 'rating_desc':
        list.sort((a, b) =>
            _parseRating(b.imdbRating).compareTo(_parseRating(a.imdbRating)));
        break;
      case 'rating_asc':
        list.sort((a, b) =>
            _parseRating(a.imdbRating).compareTo(_parseRating(b.imdbRating)));
        break;
      case 'name_asc':
        list.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case 'name_desc':
        list.sort(
            (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
      default:
        break;
    }
    return list;
  }

  // Cachad IPTV-lista för snabb automatisk matchning
  List<XtreamVodItem>? _iptvMoviesCache;
  List<XtreamSeriesItem>? _iptvSeriesCache;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
    _preloadIptvCache();
  }

  @override
  void didUpdateWidget(covariant CinemetaVodScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isSeries != widget.isSeries) {
      _searchCtrl.clear();
      _catalogId = 'top';
      _loadCatalog();
      _preloadIptvCache();
    }
  }

  Future<void> _preloadIptvCache() async {
    try {
      if (widget.isSeries) {
        _iptvSeriesCache ??= await widget.service.getSeries();
      } else {
        _iptvMoviesCache ??= await widget.service.getVodStreams();
      }
    } catch (_) {}
  }

  Future<void> _loadCatalog() async {
    setState(() => _loading = true);
    try {
      final list = await _cinemeta.getCatalog(
        type: widget.isSeries ? 'series' : 'movie',
        catalogId: _catalogId,
      );
      if (mounted) {
        setState(() {
          _items = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _doSearch(String query) async {
    if (query.trim().isEmpty) {
      _loadCatalog();
      return;
    }
    setState(() => _loading = true);
    try {
      final list = await _cinemeta.search(
        type: widget.isSeries ? 'series' : 'movie',
        query: query,
      );
      if (mounted) {
        setState(() {
          _items = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayItems = _sortedItems();
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(widget.isSeries ? 'Serier' : 'Filmer'),
            const SizedBox(width: 12),
            ChoiceChip(
              label: const Text('Populärt'),
              selected: _catalogId == 'top',
              onSelected: (_) {
                setState(() => _catalogId = 'top');
                _loadCatalog();
              },
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Nytt'),
              selected: _catalogId == 'year',
              onSelected: (_) {
                setState(() => _catalogId = 'year');
                _loadCatalog();
              },
            ),
            const SizedBox(width: 12),
            TextButton.icon(
              icon: const Icon(Icons.video_library, color: Colors.blueAccent),
              label: const Text('Alla hos IPTV'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => IptvVodCatalogScreen(
                      service: widget.service,
                      type: widget.isSeries ? 'series' : 'movie',
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        backgroundColor: const Color(0xFF16181D),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Sortera',
            icon: const Icon(Icons.sort),
            initialValue: _sortMode,
            onSelected: (v) => setState(() => _sortMode = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'default', child: Text('Standard')),
              PopupMenuItem(value: 'year_desc', child: Text('Nyast först')),
              PopupMenuItem(value: 'rating_desc', child: Text('Högst betyg')),
              PopupMenuItem(value: 'rating_asc', child: Text('Lägst betyg')),
              PopupMenuItem(value: 'name_asc', child: Text('Namn (A–Ö)')),
              PopupMenuItem(value: 'name_desc', child: Text('Namn (Ö–A)')),
            ],
          ),
          SizedBox(
            width: 260,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: _doSearch,
                decoration: InputDecoration(
                  hintText: 'Sök film eller serie...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            _loadCatalog();
                          },
                        )
                      : null,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20)),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 175,
                childAspectRatio: 0.63,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
              ),
              itemCount: displayItems.length,
              itemBuilder: (context, i) {
                final item = displayItems[i];
                return _PosterCard(
                  title: item.name,
                  subtitle: item.releaseInfo,
                  imageUrl: item.poster,
                  rating: item.imdbRating,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CinemetaDetailScreen(
                          service: widget.service,
                          item: item,
                          iptvMoviesCache: _iptvMoviesCache,
                          iptvSeriesCache: _iptvSeriesCache,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? imageUrl;
  final String? rating;
  final VoidCallback onTap;

  const _PosterCard({
    required this.title,
    this.subtitle,
    required this.imageUrl,
    required this.rating,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: const Color(0xFF1D2028),
                    child: imageUrl != null && imageUrl!.isNotEmpty
                        ? Image.network(
                            imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                                Icons.movie_outlined,
                                size: 40,
                                color: Colors.white24),
                          )
                        : const Icon(Icons.movie_outlined,
                            size: 40, color: Colors.white24),
                  ),
                  if (rating != null && rating!.isNotEmpty && rating != '0')
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '★ $rating',
                          style: const TextStyle(
                              fontSize: 11, color: Colors.amber),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          if (subtitle != null && subtitle!.isNotEmpty)
            Text(
              subtitle!,
              maxLines: 1,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
        ],
      ),
    );
  }
}

/// ================= DETALJVY: AUTOMATISK IPTV + STREMIO =================
class CinemetaDetailScreen extends StatefulWidget {
  final XtreamService service;
  final CinemetaItem item;
  final List<XtreamVodItem>? iptvMoviesCache;
  final List<XtreamSeriesItem>? iptvSeriesCache;

  const CinemetaDetailScreen({
    super.key,
    required this.service,
    required this.item,
    this.iptvMoviesCache,
    this.iptvSeriesCache,
  });

  @override
  State<CinemetaDetailScreen> createState() => _CinemetaDetailScreenState();
}

class _CinemetaDetailScreenState extends State<CinemetaDetailScreen> {
  List<XtreamVodItem> _iptvMovieMatches = [];
  List<XtreamSeriesItem> _iptvSeriesMatches = [];
  List<StremioStream> _stremioStreams = [];

  bool _loadingIptv = true;
  bool _loadingStremio = false;
  bool _showStremio = true;
  bool _hasAddon = false;

  @override
  void initState() {
    super.initState();
    _findAllSources();
  }

  Future<void> _findAllSources() async {
    final target = widget.item.name.toLowerCase();

    // 1. Matcha mot IPTV-listan och visa resultatet DIREKT
    if (widget.item.type == 'series') {
      final list = widget.iptvSeriesCache ?? await widget.service.getSeries();
      _iptvSeriesMatches = list
          .where((s) => s.name.toLowerCase().contains(target))
          .take(15)
          .toList();
    } else {
      final list =
          widget.iptvMoviesCache ?? await widget.service.getVodStreams();
      _iptvMovieMatches = list
          .where((m) => m.name.toLowerCase().contains(target))
          .take(15)
          .toList();
    }

    // Läs inställningar
    final prefs = await SharedPreferences.getInstance();
    _showStremio = prefs.getBool('show_stremio_links') ?? true;
    final rawAddons = prefs.getString('stremio_addon_url') ?? '';
    final addonUrls = rawAddons
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    _hasAddon = addonUrls.isNotEmpty;

    // Uppdatera skärmen direkt så IPTV syns utan att vänta på Stremio!
    if (mounted) {
      setState(() {
        _loadingIptv = false;
        _loadingStremio = _showStremio && _hasAddon;
      });
    }

    // 2. Hämta Stremio-strömmar i bakgrunden och fyll på vartefter de svarar
    if (_showStremio && addonUrls.isNotEmpty) {
      for (final url in addonUrls) {
        try {
          final streams = await widget.service.fetchStremioStreams(
            addonManifestUrl: url,
            type: widget.item.type,
            imdbId: widget.item.imdbId,
          );
          if (mounted && streams.isNotEmpty) {
            setState(() {
              _stremioStreams.addAll(streams);
            });
          }
        } catch (e) {
          debugPrint('STREMIO ADDON ERROR ($url): $e');
        }
      }
      if (mounted) {
        setState(() => _loadingStremio = false);
      }
    }
  }

  void _openPlayer(String title, String url) {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => SimpleVideoPlayerScreen(title: title, url: url)),
    );
  }

  Future<void> _openInStremioApp() async {
    final type = widget.item.type;
    final id = widget.item.imdbId;
    final uri = Uri.parse('stremio://detail/$type/$id');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kunde inte öppna Stremio-appen.')),
        );
      }
    }
  }

  /// Kollar om en IPTV-titel matchar dina önskade språk/prefix
  bool _isPreferredIptvTitle(String name) {
    var upper = name.toUpperCase().trim();

    // Ta bort eventuellt upplösningsprefix före landskoden (t.ex. "4K-IT -" -> "IT -")
    upper = upper.replaceFirst(RegExp(r'^(4K|UHD|FHD|HD|SD)\s*[-:]\s*'), '');

    const preferredPrefixes = [
      'SE -',
      'SV -',
      'SW -',
      'SC -',
      'EN -',
      'NF -',
      'US -',
      'UK -',
      'D+ -',
    ];
    if (preferredPrefixes.any((p) => upper.startsWith(p))) return true;

    final hasCountryPrefix = RegExp(r'^[A-Z]{2}\s*-\s*').hasMatch(upper);
    return !hasCountryPrefix;
  }

  /// Ger lägre siffra = högre upp i listan
  int _iptvPriority(String name) {
    var upper = name.toUpperCase().trim();
    // Skala bort t.ex. "4K-" före jämförelse så "4K-SE -" också hamnar överst
    upper = upper.replaceFirst(RegExp(r'^(4K|UHD|FHD|HD|SD)\s*[-:]\s*'), '');

    if (upper.startsWith('SE -') ||
        upper.startsWith('SV -') ||
        upper.startsWith('SW -')) {
      return 0; // Allra överst
    }
    if (upper.startsWith('SC -')) {
      return 1; // Näst överst
    }
    if (upper.startsWith('EN -') ||
        upper.startsWith('US -') ||
        upper.startsWith('UK -')) {
      return 2;
    }
    return 3; // NF, D+ och övriga prioriterade
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    final preferredMovies =
        _iptvMovieMatches.where((m) => _isPreferredIptvTitle(m.name)).toList()
          ..sort((a, b) => _iptvPriority(a.name).compareTo(_iptvPriority(b.name)));
    final otherMovies =
        _iptvMovieMatches.where((m) => !_isPreferredIptvTitle(m.name)).toList();

    final preferredSeries =
        _iptvSeriesMatches.where((s) => _isPreferredIptvTitle(s.name)).toList()
          ..sort((a, b) => _iptvPriority(a.name).compareTo(_iptvPriority(b.name)));
    final otherSeries =
        _iptvSeriesMatches.where((s) => !_isPreferredIptvTitle(s.name)).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(item.name),
        backgroundColor: const Color(0xFF16181D),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (item.background != null && item.background!.isNotEmpty) ...[
            Image.network(
              item.background!,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x990E0F12),
                    Color(0xEE0E0F12),
                    Color(0xFF0E0F12),
                  ],
                  stops: [0.0, 0.45, 0.85],
                ),
              ),
            ),
          ],
          ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.poster != null && item.poster!.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        item.poster!,
                        width: 180,
                        height: 265,
                        fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name,
                            style: Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (item.releaseInfo != null) item.releaseInfo!,
                            if (item.imdbRating != null) '★ ${item.imdbRating}',
                            item.imdbId,
                          ].join('  •  '),
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 14),
                        if (item.description != null &&
                            item.description!.isNotEmpty)
                          Text(
                            item.description!,
                            style: const TextStyle(
                                color: Colors.white, height: 1.5),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const Divider(color: Colors.white24),
              const SizedBox(height: 16),

              // --- IPTV-SEKTION ---
              Row(
                children: [
                  const _SourceBadge(label: 'IPTV', color: Colors.blueAccent),
                  const SizedBox(width: 10),
                  Text('Träffar hos din IPTV-leverantör',
                      style: Theme.of(context).textTheme.titleMedium),
                  if (_loadingIptv) ...[
                    const SizedBox(width: 12),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (!_loadingIptv) ...[
                if (item.type == 'movie') ...[
                  if (_iptvMovieMatches.isEmpty)
                    const Text(
                        'Ingen matchande film hittades i din IPTV-lista.',
                        style: TextStyle(color: Colors.white54))
                  else ...[
                    ...preferredMovies.map((m) => _buildMovieTile(m)),
                    if (otherMovies.isNotEmpty)
                      Card(
                        color: Colors.black.withValues(alpha: 0.4),
                        child: ExpansionTile(
                          title: Text(
                            'Övriga språk / versioner (${otherMovies.length})',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          children: otherMovies
                              .map((m) => _buildMovieTile(m))
                              .toList(),
                        ),
                      ),
                  ],
                ] else ...[
                  if (_iptvSeriesMatches.isEmpty)
                    const Text(
                        'Ingen matchande serie hittades i din IPTV-lista.',
                        style: TextStyle(color: Colors.white54))
                  else ...[
                    ...preferredSeries.map((s) => _buildSeriesTile(s)),
                    if (otherSeries.isNotEmpty)
                      Card(
                        color: Colors.black.withValues(alpha: 0.4),
                        child: ExpansionTile(
                          title: Text(
                            'Övriga språk / versioner (${otherSeries.length})',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          children: otherSeries
                              .map((s) => _buildSeriesTile(s))
                              .toList(),
                        ),
                      ),
                  ],
                ],
              ],

              // --- STREMIO-SEKTION ---
              if (_showStremio) ...[
                const SizedBox(height: 24),
                Row(
                  children: [
                    const _SourceBadge(
                        label: 'STREMIO', color: Color(0xFF7B5BF5)),
                    const SizedBox(width: 10),
                    Text('Stremio-addon-strömmar',
                        style: Theme.of(context).textTheme.titleMedium),
                    if (_loadingStremio) ...[
                      const SizedBox(width: 12),
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF7B5BF5),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                if (!_hasAddon)
                  const Text(
                    'Lägg till en Stremio-addon-URL under Inställningar för att visa strömmar här.',
                    style: TextStyle(color: Colors.white54),
                  )
                else if (_stremioStreams.isEmpty && !_loadingStremio)
                  const Text(
                    'Inga träffar returnerades från din Stremio-addon.',
                    style: TextStyle(color: Colors.white54),
                  )
                else
                  ..._stremioStreams.map(
                    (s) => Card(
                      color: const Color(0xCC1A1525),
                      child: ListTile(
                        leading: _SourceBadge(
                          label: s.isDirectUrl ? 'STREMIO' : 'P2P / STREMIO',
                          color: const Color(0xFF7B5BF5),
                        ),
                        title: Text(s.name),
                        subtitle: Text(
                          s.isDirectUrl
                              ? s.title
                              : '${s.title}\n(Öppnas i Stremio-appen)',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Icon(
                          s.isDirectUrl
                              ? Icons.play_circle_outline
                              : Icons.open_in_new,
                        ),
                        onTap: () {
                          if (s.isDirectUrl) {
                            _openPlayer('${item.name} (${s.name})', s.url!);
                          } else {
                            _openInStremioApp();
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMovieTile(XtreamVodItem m) {
    return Card(
      color: const Color(0xCC16181D),
      child: ListTile(
        leading: const _SourceBadge(label: 'IPTV', color: Colors.blueAccent),
        title: Text(m.name),
        trailing: const Icon(Icons.play_circle_fill),
        onTap: () {
          final url = widget.service
              .getVodStreamUrl(m.streamId, m.containerExtension);
          _openPlayer(m.name, url);
        },
      ),
    );
  }

  Widget _buildSeriesTile(XtreamSeriesItem s) {
    return Card(
      color: const Color(0xCC16181D),
      child: ListTile(
        leading: const _SourceBadge(label: 'IPTV', color: Colors.blueAccent),
        title: Text(s.name),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SeriesDetailScreen(
                service: widget.service,
                series: s,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// ================= SERIEDETALJ (AVSNITT) =================
class SeriesDetailScreen extends StatefulWidget {
  final XtreamService service;
  final XtreamSeriesItem series;
  const SeriesDetailScreen(
      {super.key, required this.service, required this.series});

  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen> {
  List<XtreamEpisode> _episodes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final eps = await widget.service.getSeriesEpisodes(widget.series.seriesId);
      setState(() {
        _episodes = eps;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.series.name),
          backgroundColor: const Color(0xFF16181D)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _episodes.length,
              itemBuilder: (context, i) {
                final ep = _episodes[i];
                return ListTile(
                  leading: CircleAvatar(child: Text('S${ep.season}')),
                  title: Text('E${ep.episodeNum}: ${ep.title}'),
                  trailing: const Icon(Icons.play_arrow),
                  onTap: () {
                    final url = widget.service
                        .getSeriesEpisodeUrl(ep.id, ep.containerExtension);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SimpleVideoPlayerScreen(
                          title:
                              '${widget.series.name} - S${ep.season}E${ep.episodeNum}',
                          url: url,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

/// ================= ENKEL FULLSKÄRMSSPELARE FÖR VOD =================
class SimpleVideoPlayerScreen extends StatefulWidget {
  final String title;
  final String url;
  const SimpleVideoPlayerScreen(
      {super.key, required this.title, required this.url});

  @override
  State<SimpleVideoPlayerScreen> createState() =>
      _SimpleVideoPlayerScreenState();
}

class _SimpleVideoPlayerScreenState extends State<SimpleVideoPlayerScreen> {
  late final player = Player(
    configuration: PlayerConfiguration(bufferSize: PlayerSettings.bufferBytes),
  );
  late final controller = VideoController(player);
  SubtitleStyleConfig _subStyle = const SubtitleStyleConfig();
  StreamSubscription<Tracks>? _tracksSub;
  StreamSubscription<bool>? _completedSub;
  Timer? _progressTimer;
  bool _autoSubtitleApplied = false;
  late final String _resumeKey = PlaybackPositionStore.keyFor(widget.url);

  @override
  void initState() {
    super.initState();
    _loadSubStyle();
    _tracksSub = player.stream.tracks.listen((tracks) {
      if (!mounted) return;
      _autoSubtitleApplied =
          _autoSelectSubtitleTrack(player, tracks, _autoSubtitleApplied);
    });
    _completedSub = player.stream.completed.listen((completed) {
      if (completed) PlaybackPositionStore.clear(_resumeKey);
    });
    _initPlayback();
  }

  String _fmtDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Future<bool?> _showResumeDialog(Duration position, Duration? duration) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Återuppta uppspelning?'),
        content: Text(
          duration != null && duration.inMilliseconds > 0
              ? 'Du var vid ${_fmtDuration(position)} av ${_fmtDuration(duration)}. Vill du fortsätta därifrån?'
              : 'Du var vid ${_fmtDuration(position)}. Vill du fortsätta därifrån?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Börja om'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Återuppta'),
          ),
        ],
      ),
    );
  }

  Future<void> _initPlayback() async {
    final saved = await PlaybackPositionStore.load(_resumeKey);
    if (!mounted) return;
    try {
      await player.open(Media(widget.url), play: false);
    } catch (_) {
      if (mounted) await player.play();
      return;
    }
    if (!mounted) return;

    Duration? seekTo;
    if (saved != null && saved.position.inSeconds >= 10) {
      final dur = saved.duration ?? player.state.duration;
      final nearEnd = dur.inMilliseconds > 0 &&
          saved.position >= dur - const Duration(seconds: 30);
      if (!nearEnd) {
        seekTo = saved.position;
      } else {
        await PlaybackPositionStore.clear(_resumeKey);
      }
    }

    if (seekTo != null) {
      final resume = await _showResumeDialog(
        seekTo,
        player.state.duration.inMilliseconds > 0
            ? player.state.duration
            : saved?.duration,
      );
      if (!mounted) return;
      if (resume == true) {
        try {
          await player.seek(seekTo);
        } catch (_) {
          // Om seek inte lyckas börjar vi om från början.
        }
      }
    }

    _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _saveProgress();
    });
    try {
      await player.play();
    } catch (_) {
      // Ignorera uppspelningsfel här; media_kit visar fel i spelaren.
    }
  }

  Future<void> _saveProgress({bool force = false}) async {
    if (!force && !mounted) return;
    final pos = player.state.position;
    final dur = player.state.duration;
    if (pos.inMilliseconds <= 0 || dur.inMilliseconds <= 0) return;
    if (pos >= dur - const Duration(seconds: 15)) {
      await PlaybackPositionStore.clear(_resumeKey);
      return;
    }
    await PlaybackPositionStore.save(_resumeKey, position: pos, duration: dur);
  }

  Future<void> _loadSubStyle() async {
    final style = await SubtitleStyleConfig.load();
    if (mounted) setState(() => _subStyle = style);
  }

  Future<void> _adjustSubtitleSize(double delta) async {
    final newSize = (_subStyle.fontSize + delta).clamp(18.0, 60.0).toDouble();
    if (newSize == _subStyle.fontSize) return;
    final updated = SubtitleStyleConfig(
      fontSize: newSize,
      textColorKey: _subStyle.textColorKey,
      bgOpacity: _subStyle.bgOpacity,
    );
    setState(() => _subStyle = updated);
    await SubtitleStyleConfig.save(
      fontSize: updated.fontSize,
      textColorKey: updated.textColorKey,
      bgOpacity: updated.bgOpacity,
    );
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _completedSub?.cancel();
    _tracksSub?.cancel();
    _saveProgress(force: true);
    player.dispose();
    super.dispose();
  }

  Future<void> _openAudioTrackSheet() async {
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16181D),
      builder: (_) => _AudioTrackPickerSheet(player: player),
    );
    if (mounted) Focus.of(context).requestFocus();
  }

  Future<void> _openSubtitleSheet() async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = prefs.getString(OpenSubtitlesService.prefsApiKey) ?? '';
    final defaultLang = prefs.getString(OpenSubtitlesService.prefsLanguage) ??
        OpenSubtitlesService.defaultLanguage;

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF16181D),
      builder: (ctx) => _SubtitlePickerSheet(
        player: player,
        initialQuery: widget.title,
        apiKey: apiKey,
        initialLanguage: defaultLang,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final subDelta = _subtitleSizeDeltaForKey(event.logicalKey);
        if (subDelta != null) {
          _adjustSubtitleSize(subDelta);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: Colors.black.withValues(alpha: 0.7),
        actions: [
          IconButton(
            tooltip: 'Ljudspår',
            icon: const Icon(Icons.audiotrack),
            onPressed: _openAudioTrackSheet,
          ),
          IconButton(
            tooltip: 'Undertexter (OpenSubtitles)',
            icon: const Icon(Icons.subtitles),
            onPressed: _openSubtitleSheet,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Video(
              controller: controller,
              subtitleViewConfiguration: SubtitleViewConfiguration(
                style: TextStyle(
                  height: 1.4,
                  fontSize: _subStyle.fontSize,
                  color: _subStyle.textColor,
                  backgroundColor: _subStyle.backgroundColor,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                padding: const EdgeInsets.all(24.0),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            child: _StreamInfoOverlay(player: player),
          ),
        ],
      ),
      ),
    );
  }
}

class _SubtitlePickerSheet extends StatefulWidget {
  final Player player;
  final String initialQuery;
  final String apiKey;
  final String initialLanguage;

  const _SubtitlePickerSheet({
    required this.player,
    required this.initialQuery,
    required this.apiKey,
    required this.initialLanguage,
  });

  @override
  State<_SubtitlePickerSheet> createState() => _SubtitlePickerSheetState();
}

class _SubtitlePickerSheetState extends State<_SubtitlePickerSheet> {
  late final TextEditingController _queryCtrl;
  late String _language;
  bool _loading = false;
  bool _applying = false;
  String? _error;
  List<OpenSubtitleResult> _results = [];

  @override
  void initState() {
    super.initState();
    _queryCtrl = TextEditingController(text: widget.initialQuery);
    _language = SubtitleLanguageSettings.preferred.value;
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await OpenSubtitlesService.fetchV3Subtitles(
        language: _language,
        query: _queryCtrl.text,
      );
      if (!mounted) return;
      setState(() => _results = results);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applyOpenSubtitle(OpenSubtitleResult item) async {
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      final url = item.directUrl ??
          await OpenSubtitlesService.getDownloadUrl(
            apiKey: widget.apiKey,
            fileId: item.fileId,
          );
      await widget.player.setSubtitleTrack(
        SubtitleTrack.uri(
          url,
          title: item.fileName,
          language: item.language,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Undertext laddad: ${item.fileName}')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferred = SubtitleLanguageSettings.preferred.value;
    final embedded = widget.player.state.tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList()
      ..sort((a, b) {
        final am = OpenSubtitlesService.matchesTrackLanguage(
            '${a.title ?? ''} ${a.language ?? ''}', preferred)
            ? 0
            : 1;
        final bm = OpenSubtitlesService.matchesTrackLanguage(
            '${b.title ?? ''} ${b.language ?? ''}', preferred)
            ? 0
            : 1;
        return am.compareTo(bm);
      });
    final activeTrack = widget.player.state.track.subtitle;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SizedBox(
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.subtitles, color: Colors.blueAccent),
                const SizedBox(width: 8),
                Text('Undertexter',
                    style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    widget.player.setSubtitleTrack(SubtitleTrack.no());
                    Navigator.pop(context);
                  },
                  child: const Text('Stäng av'),
                ),
              ],
            ),
            if (embedded.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: embedded.map((t) {
                  final label = t.title ?? t.language ?? 'Spår ${t.id}';
                  return ChoiceChip(
                    label: Text(label),
                    selected: activeTrack.id == t.id,
                    onSelected: (_) {
                      widget.player.setSubtitleTrack(t);
                      Navigator.pop(context);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
            ],
            const SizedBox(height: 12),
            Text('Sök på OpenSubtitles v3 (ingen nyckel krävs)',
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Film / serie',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 155,
                  child: DropdownButtonFormField<String>(
                    initialValue: _language,
                    isExpanded: true,
                    isDense: true,
                    decoration: const InputDecoration(
                      labelText: 'Språk',
                      border: OutlineInputBorder(),
                    ),
                    items: OpenSubtitlesService.supportedLanguages.entries
                        .map((e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                e.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _language = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _loading || _applying ? null : _search,
                  child: const Text('Sök'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: _loading || _applying
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                      ? const Center(
                          child: Text(
                            'Tryck på Sök för att hämta undertexter.',
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _results.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = _results[index];
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.closed_caption),
                              title: Text(
                                item.fileName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                item.directUrl != null
                                    ? 'OpenSubtitles v3 • ${item.language.toUpperCase()}'
                                    : '${item.language.toUpperCase()} • ${item.downloadCount} nedladdningar${item.hearingImpaired ? ' • HI' : ''}',
                              ),
                              onTap: () => _applyOpenSubtitle(item),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmtBitrate(int bitrate) {
  if (bitrate >= 1000000) {
    return '${(bitrate / 1000000).toStringAsFixed(1)} Mbps';
  }
  return '${(bitrate / 1000).round()} kbps';
}

String _audioChannelLabel(int count) {
  switch (count) {
    case 1:
      return 'Mono';
    case 2:
      return 'Stereo';
    case 6:
      return '5.1';
    case 7:
      return '6.1';
    case 8:
      return '7.1';
    default:
      return '$count kanaler';
  }
}

/// Listar och låter användaren välja ljudspår från den aktuella strömmen.
class _AudioTrackPickerSheet extends StatefulWidget {
  final Player player;

  const _AudioTrackPickerSheet({required this.player});

  @override
  State<_AudioTrackPickerSheet> createState() => _AudioTrackPickerSheetState();
}

class _AudioTrackPickerSheetState extends State<_AudioTrackPickerSheet> {
  late Tracks _tracks = widget.player.state.tracks;
  late Track _current = widget.player.state.track;
  StreamSubscription<Tracks>? _tracksSub;
  StreamSubscription<Track>? _trackSub;

  @override
  void initState() {
    super.initState();
    _tracksSub = widget.player.stream.tracks.listen((tracks) {
      if (mounted) setState(() => _tracks = tracks);
    });
    _trackSub = widget.player.stream.track.listen((track) {
      if (mounted) setState(() => _current = track);
    });
  }

  @override
  void dispose() {
    _tracksSub?.cancel();
    _trackSub?.cancel();
    super.dispose();
  }

  String _labelFor(AudioTrack t) {
    if (t.title != null && t.title!.trim().isNotEmpty) return t.title!.trim();
    final lang = t.language?.trim();
    if (lang != null &&
        lang.isNotEmpty &&
        lang.toLowerCase() != 'und' &&
        lang.toLowerCase() != 'unknown') {
      return OpenSubtitlesService.displayLanguageName(lang) ?? lang.toUpperCase();
    }
    return 'Ljudspår ${t.id}';
  }

  String? _detailsFor(AudioTrack t) {
    final parts = <String>[];
    if (t.codec != null && t.codec!.isNotEmpty) {
      parts.add(t.codec!.toUpperCase());
    }
    final channels = t.channels ??
        (t.channelscount != null && t.channelscount! > 0
            ? _audioChannelLabel(t.channelscount!)
            : null);
    if (channels != null && channels.isNotEmpty) parts.add(channels);
    if (t.samplerate != null && t.samplerate! > 0) {
      parts.add('${(t.samplerate! / 1000).toStringAsFixed(1)} kHz');
    }
    if (t.bitrate != null && t.bitrate! > 0) {
      parts.add(_fmtBitrate(t.bitrate!));
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  Future<void> _select(AudioTrack track) async {
    try {
      await widget.player.setAudioTrack(track);
    } catch (_) {
      // Spåret kan ha försvunnit om strömmen byttes.
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final preferred = SubtitleLanguageSettings.preferred.value;
    final tracks = _tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList()
      ..sort((a, b) {
        final am = OpenSubtitlesService.matchesTrackLanguage(
            '${a.title ?? ''} ${a.language ?? ''}', preferred)
            ? 0
            : 1;
        final bm = OpenSubtitlesService.matchesTrackLanguage(
            '${b.title ?? ''} ${b.language ?? ''}', preferred)
            ? 0
            : 1;
        return am.compareTo(bm);
      });
    final active = _current.audio;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SizedBox(
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.audiotrack, color: Colors.blueAccent),
                const SizedBox(width: 8),
                Text('Ljudspår',
                    style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                TextButton(
                  onPressed: () => _select(AudioTrack.auto()),
                  child: const Text('Auto'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: tracks.isEmpty
                  ? const Center(
                      child: Text(
                        'Inga ljudspår tillgängliga för denna ström',
                        style: TextStyle(color: Colors.white60),
                      ),
                    )
                  : ListView.builder(
                      itemCount: tracks.length,
                      itemBuilder: (_, i) {
                        final t = tracks[i];
                        final selected = active.id == t.id && !active.uri;
                        final details = _detailsFor(t);
                        return ListTile(
                          leading: Icon(
                            Icons.volume_up_rounded,
                            color: selected ? Colors.blueAccent : Colors.white54,
                          ),
                          title: Text(
                            _labelFor(t),
                            style: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                              color: selected ? Colors.blueAccent : null,
                            ),
                          ),
                          subtitle: details != null ? Text(details) : null,
                          trailing: selected
                              ? const Icon(Icons.check, color: Colors.blueAccent)
                              : null,
                          selected: selected,
                          onTap: () => _select(t),
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.volume_off, color: Colors.white54),
              title: const Text('Stäng av ljud'),
              trailing: active.id == 'no'
                  ? const Icon(Icons.check, color: Colors.blueAccent)
                  : null,
              onTap: () => _select(AudioTrack.no()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Liten overlay som visar videoströmmens kvalitet (t.ex. 720p) och metadata.
class _StreamInfoOverlay extends StatefulWidget {
  final Player player;
  const _StreamInfoOverlay({super.key, required this.player});

  @override
  State<_StreamInfoOverlay> createState() => _StreamInfoOverlayState();
}

class _StreamInfoOverlayState extends State<_StreamInfoOverlay> {
  VideoParams _videoParams = const VideoParams();
  AudioParams _audioParams = const AudioParams();
  VideoTrack _videoTrack = const VideoTrack('auto', null, null);
  AudioTrack _audioTrack = const AudioTrack('auto', null, null);
  StreamSubscription<VideoParams>? _paramsSub;
  StreamSubscription<AudioParams>? _audioParamsSub;
  StreamSubscription<Track>? _trackSub;

  @override
  void initState() {
    super.initState();
    _videoParams = widget.player.state.videoParams;
    _audioParams = widget.player.state.audioParams;
    _videoTrack = widget.player.state.track.video;
    _audioTrack = widget.player.state.track.audio;
    _paramsSub = widget.player.stream.videoParams.listen((params) {
      if (!mounted) return;
      setState(() => _videoParams = params);
    });
    _audioParamsSub = widget.player.stream.audioParams.listen((params) {
      if (!mounted) return;
      setState(() => _audioParams = params);
    });
    _trackSub = widget.player.stream.track.listen((track) {
      if (!mounted) return;
      setState(() {
        _videoTrack = track.video;
        _audioTrack = track.audio;
      });
    });
  }

  @override
  void dispose() {
    _paramsSub?.cancel();
    _audioParamsSub?.cancel();
    _trackSub?.cancel();
    super.dispose();
  }

  int? get _height {
    final h = _videoParams.h ?? _videoParams.dh ?? _videoTrack.h;
    return (h != null && h > 0) ? h : null;
  }

  int? get _width {
    final w = _videoParams.w ?? _videoParams.dw ?? _videoTrack.w;
    return (w != null && w > 0) ? w : null;
  }

  String _qualityText(int h) => h >= 2160 ? '4K' : '${h}p';

  IconData _qualityIcon(int h) {
    if (h >= 2160) return Icons.four_k;
    if (h >= 1080) return Icons.hd;
    if (h >= 720) return Icons.high_quality;
    return Icons.sd;
  }

  Color _qualityColor(int h) {
    if (h >= 2160) return const Color(0xFFB197FC);
    if (h >= 1080) return Colors.blueAccent;
    if (h >= 720) return const Color(0xFF38D9A9);
    return Colors.orangeAccent;
  }

  String? _buildAudioText() {
    final parts = <String>[];
    final codec = _audioTrack.codec;
    if (codec != null && codec.isNotEmpty) {
      parts.add(codec.toUpperCase());
    }
    final channelsText = _audioParams.hrChannels ??
        _audioParams.channels ??
        _audioTrack.channels;
    if (channelsText != null && channelsText.isNotEmpty) {
      parts.add(channelsText);
    } else {
      final count = _audioParams.channelCount ?? _audioTrack.channelscount;
      if (count != null && count > 0) {
        parts.add(_audioChannelLabel(count));
      }
    }
    final lang = _audioTrack.language;
    if (lang != null &&
        lang.isNotEmpty &&
        lang.toLowerCase() != 'und' &&
        lang.toLowerCase() != 'unknown') {
      parts.add(lang.toUpperCase());
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: StreamInfoSettings.visible,
      builder: (context, visible, _) {
        if (!visible) return const SizedBox.shrink();
        final h = _height;
        if (h == null) return const SizedBox.shrink();
        final w = _width;
        final quality = _qualityText(h);
        final color = _qualityColor(h);

        final details = <String>[];
        if (w != null) details.add('$w×$h');
        final codec = _videoTrack.codec;
        if (codec != null && codec.isNotEmpty) {
          details.add(codec.toUpperCase());
        }
        final fps = _videoTrack.fps;
        if (fps != null && fps > 0) details.add('${fps.round()} fps');
        final bitrate = _videoTrack.bitrate;
        if (bitrate != null && bitrate > 0) {
          details.add(_fmtBitrate(bitrate));
        }
        final audioText = _buildAudioText();

        return IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xB30B0D12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_qualityIcon(h), size: 15, color: color),
                    const SizedBox(width: 5),
                    Text(
                      quality,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(
                        details.join(' · '),
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ],
                ),
                if (audioText != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.volume_up_rounded,
                        size: 13,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        audioText,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// ================= INSTÄLLNINGAR =================
class SettingsScreen extends StatefulWidget {
  final VoidCallback onLogout;
  const SettingsScreen({super.key, required this.onLogout});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _addonCtrl = TextEditingController();
  final _openSubApiKeyCtrl = TextEditingController();
  String _subtitleLanguage = OpenSubtitlesService.defaultLanguage;
  int _cacheHours = XtreamService.defaultCacheHours;
  int _bufferKb = PlayerSettings.defaultBufferKb;
  bool _showStreamInfo = true;
  bool _epgEnabled = true;
  int _epgCacheHours = XtreamService.defaultEpgCacheHours;
  double _subFontSize = 32.0;
  String _subTextColor = 'white';
  double _subBgOpacity = 0.55;
  bool _showStremio = true;
  bool _saved = false;
  bool _savedSubs = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _addonCtrl.dispose();
    _openSubApiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLang = prefs.getString(OpenSubtitlesService.prefsLanguage) ??
        OpenSubtitlesService.defaultLanguage;
    final savedCache = prefs.getInt(XtreamService.prefsCacheHours) ??
        XtreamService.defaultCacheHours;
    final savedEpgEnabled =
        prefs.getBool(XtreamService.prefsEpgEnabled) ?? true;
    final savedEpgCache = prefs.getInt(XtreamService.prefsEpgCacheHours) ??
        XtreamService.defaultEpgCacheHours;
    final subStyle = await SubtitleStyleConfig.load();
    setState(() {
      _addonCtrl.text = prefs.getString('stremio_addon_url') ?? '';
      _showStremio = prefs.getBool('show_stremio_links') ?? true;
      _openSubApiKeyCtrl.text =
          prefs.getString(OpenSubtitlesService.prefsApiKey) ?? '';
      _subtitleLanguage =
          OpenSubtitlesService.supportedLanguages.containsKey(savedLang)
              ? savedLang
              : OpenSubtitlesService.defaultLanguage;
      _cacheHours = XtreamService.cacheIntervalOptions.containsKey(savedCache)
          ? savedCache
          : XtreamService.defaultCacheHours;
      _bufferKb = PlayerSettings.bufferKb;
      _showStreamInfo = StreamInfoSettings.visible.value;
      _epgEnabled = savedEpgEnabled;
      _epgCacheHours =
          XtreamService.epgCacheIntervalOptions.containsKey(savedEpgCache)
              ? savedEpgCache
              : XtreamService.defaultEpgCacheHours;
      _subFontSize = subStyle.fontSize;
      _subTextColor = subStyle.textColorKey;
      _subBgOpacity = subStyle.bgOpacity;
    });
  }

  Future<void> _toggleShowStremio(bool value) async {
    setState(() => _showStremio = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('show_stremio_links', value);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('stremio_addon_url', _addonCtrl.text.trim());
    setState(() => _saved = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _saved = false);
    });
  }

  Future<void> _saveSubtitleSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        OpenSubtitlesService.prefsApiKey, _openSubApiKeyCtrl.text.trim());
    await prefs.setString(
        OpenSubtitlesService.prefsLanguage, _subtitleLanguage);
    setState(() => _savedSubs = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _savedSubs = false);
    });
  }

  Future<void> _setSubtitleLanguage(String lang) async {
    setState(() => _subtitleLanguage = lang);
    await SubtitleLanguageSettings.setLanguage(lang);
  }

  Future<void> _setCacheHours(int hours) async {
    setState(() => _cacheHours = hours);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(XtreamService.prefsCacheHours, hours);
  }

  Future<void> _setBufferKb(int kb) async {
    setState(() => _bufferKb = kb);
    await PlayerSettings.setBufferKb(kb);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Buffertstorlek sparad. Gäller nya spelare (starta om appen för Live TV).'),
        ),
      );
    }
  }

  Future<void> _setShowStreamInfo(bool value) async {
    setState(() => _showStreamInfo = value);
    await StreamInfoSettings.setVisible(value);
  }

  void _clearIptvCache() {
    XtreamService.clearCache();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'Cache rensad! Nya uppgifter hämtas nästa gång du öppnar Live TV, Filmer eller Serier.'),
      ),
    );
  }

  Future<void> _setEpgEnabled(bool value) async {
    setState(() => _epgEnabled = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(XtreamService.prefsEpgEnabled, value);
    if (!value) XtreamService.clearEpgCache();
  }

  Future<void> _setEpgCacheHours(int hours) async {
    setState(() => _epgCacheHours = hours);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(XtreamService.prefsEpgCacheHours, hours);
  }

  void _clearEpgCache() {
    XtreamService.clearEpgCache();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('EPG-cache rensad!'),
      ),
    );
  }

  Future<void> _saveSubStyle() async {
    await SubtitleStyleConfig.save(
      fontSize: _subFontSize,
      textColorKey: _subTextColor,
      bgOpacity: _subBgOpacity,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('Inställningar'),
          backgroundColor: const Color(0xFF16181D)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Row(
            children: [
              const _SourceBadge(label: 'CACHE', color: Color(0xFF1971C2)),
              const SizedBox(width: 10),
              Text('Uppdatering & cache (IPTV)',
                  style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Välj hur ofta appen ska hämta nya listor (Live TV, filmer och serier) från din IPTV-leverantör. Caching gör appen snabbare och minskar risken för begränsningar.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _cacheHours,
            decoration: const InputDecoration(
              labelText: 'Uppdateringsintervall',
              border: OutlineInputBorder(),
            ),
            items: XtreamService.cacheIntervalOptions.entries
                .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) _setCacheHours(v);
            },
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('Rensa cache (uppdatera vid nästa besök)'),
              onPressed: _clearIptvCache,
            ),
          ),
          const SizedBox(height: 24),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Spara (cachea) EPG-data'),
            subtitle: const Text(
                'Minskar antalet anrop till IPTV-leverantören när du byter kanal.'),
            value: _epgEnabled,
            onChanged: _setEpgEnabled,
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _epgCacheHours,
            decoration: const InputDecoration(
              labelText: 'Hur ofta EPG ska uppdateras',
              border: OutlineInputBorder(),
            ),
            items: XtreamService.epgCacheIntervalOptions.entries
                .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value),
                    ))
                .toList(),
            onChanged: _epgEnabled
                ? (v) {
                    if (v != null) _setEpgCacheHours(v);
                  }
                : null,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.tv_off_outlined),
              label: const Text('Rensa EPG-cache'),
              onPressed: _clearEpgCache,
            ),
          ),
          const SizedBox(height: 32),
          const Divider(),
          const SizedBox(height: 24),
          Row(
            children: [
              const _SourceBadge(label: 'VIDEO', color: Color(0xFF9C36B5)),
              const SizedBox(width: 10),
              Text('Uppspelning & buffert',
                  style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Välj hur mycket video som ska buffras innan uppspelning. Liten buffert ger snabbare start (bra för Live TV), större buffert ger jämnare uppspelning vid instabila nätverk.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _bufferKb,
            decoration: const InputDecoration(
              labelText: 'Buffertstorlek',
              border: OutlineInputBorder(),
            ),
            items: PlayerSettings.bufferOptions.entries
                .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) _setBufferKb(v);
            },
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Visa info-overlay för videoström'),
            subtitle: const Text(
                'Visar kvalitet (t.ex. 720p), codec, FPS och ljudtyp ovanpå videon.'),
            value: _showStreamInfo,
            onChanged: _setShowStreamInfo,
          ),
          const SizedBox(height: 32),
          const Divider(),
          const SizedBox(height: 24),
          Row(
            children: [
              const _SourceBadge(label: 'SUBS', color: Color(0xFF2B8A3E)),
              const SizedBox(width: 10),
              Text('Undertexter (OpenSubtitles)',
                  style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Välj standardspråk för undertexter. Appen använder OpenSubtitles v3 (ingen API-nyckel eller daglig gräns). API-nyckeln nedan är valfri.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _subtitleLanguage,
            decoration: const InputDecoration(
              labelText: 'Standardspråk för undertexter',
              border: OutlineInputBorder(),
            ),
            items: OpenSubtitlesService.supportedLanguages.entries
                .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) _setSubtitleLanguage(v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _openSubApiKeyCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'OpenSubtitles.com API-nyckel (valfri)',
              hintText: 'Behövs ej för OpenSubtitles v3',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: Icon(_savedSubs ? Icons.check : Icons.save),
              label: Text(
                  _savedSubs ? 'Sparat!' : 'Spara undertextinställningar'),
              onPressed: _saveSubtitleSettings,
            ),
          ),
          const SizedBox(height: 20),
          Text('Utseende för undertexter (inbyggda & OpenSubtitles)',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: BoxDecoration(
              color: const Color(0xFF1F242D),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
            ),
            child: Center(
              child: Text(
                ' Så här ser dina undertexter ut! ',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: _subFontSize,
                  color: SubtitleStyleConfig(
                    fontSize: _subFontSize,
                    textColorKey: _subTextColor,
                    bgOpacity: _subBgOpacity,
                  ).textColor,
                  backgroundColor: Colors.black.withValues(alpha: _subBgOpacity),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox(width: 110, child: Text('Textstorlek')),
              Expanded(
                child: Slider(
                  value: _subFontSize,
                  min: 18,
                  max: 60,
                  divisions: 21,
                  label: '${_subFontSize.round()}',
                  onChanged: (v) {
                    setState(() => _subFontSize = v);
                    _saveSubStyle();
                  },
                ),
              ),
              SizedBox(
                width: 40,
                child: Text('${_subFontSize.round()}'),
              ),
            ],
          ),
          Row(
            children: [
              const SizedBox(width: 110, child: Text('Bakgrund')),
              Expanded(
                child: Slider(
                  value: _subBgOpacity,
                  min: 0.0,
                  max: 0.9,
                  divisions: 18,
                  label: '${(_subBgOpacity * 100).round()}%',
                  onChanged: (v) {
                    setState(() => _subBgOpacity = v);
                    _saveSubStyle();
                  },
                ),
              ),
              SizedBox(
                width: 40,
                child: Text('${(_subBgOpacity * 100).round()}%'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: SubtitleStyleConfig.colorLabels.entries.map((e) {
              return ChoiceChip(
                label: Text(e.value),
                selected: _subTextColor == e.key,
                onSelected: (_) {
                  setState(() => _subTextColor = e.key);
                  _saveSubStyle();
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 32),
          const Divider(),
          const SizedBox(height: 24),
          Row(
            children: [
              const _SourceBadge(label: 'STREMIO', color: Color(0xFF7B5BF5)),
              const SizedBox(width: 10),
              Text('Stremio Addon (valfritt)',
                  style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Visa Stremio-källor på film- och seriesidor'),
            subtitle: const Text(
                'Slå av för att dölja alla Stremio-/torrent-länkar och endast visa IPTV.'),
            value: _showStremio,
            onChanged: _toggleShowStremio,
          ),
          const SizedBox(height: 12),
          const Text(
            'Klistra in manifest.json-URL eller bas-URL till en Stremio-addon (t.ex. Juan Carlos 2). Direkta HTTPS-länkar spelas direkt i appen, P2P-torrents (infoHash) öppnas i Stremio-appen.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addonCtrl,
            maxLines: 5,
            minLines: 2,
            decoration: const InputDecoration(
              labelText: 'Addon-URL:er (en per rad)',
              hintText:
                  'https://addon1.../manifest.json\nhttps://addon2.../manifest.json',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: Icon(_saved ? Icons.check : Icons.save),
              label: Text(_saved ? 'Sparat!' : 'Spara addon-URL'),
              onPressed: _save,
            ),
          ),
          const SizedBox(height: 40),
          const Divider(),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout, color: Colors.redAccent),
              label: const Text('Logga ut från IPTV',
                  style: TextStyle(color: Colors.redAccent)),
              onPressed: widget.onLogout,
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _SourceBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
            fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
      ),
    );
  }
}

class _TvFocusTile extends StatefulWidget {
  final Widget child;
  final bool selected;
  final VoidCallback onTap;

  const _TvFocusTile({
    required this.child,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_TvFocusTile> createState() => _TvFocusTileState();
}

class _TvFocusTileState extends State<_TvFocusTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.select ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            widget.onTap();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _focused
                  ? Colors.blueAccent.withValues(alpha: 0.35)
                  : widget.selected
                      ? Colors.blueAccent.withValues(alpha: 0.18)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _focused ? Colors.blueAccent : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// ================= IPTV-KATALOG (FILMER & SERIER PER KATEGORI) =================
class IptvVodCatalogScreen extends StatefulWidget {
  final XtreamService service;
  final String type; // 'movie' eller 'series'

  const IptvVodCatalogScreen({
    super.key,
    required this.service,
    required this.type,
  });

  @override
  State<IptvVodCatalogScreen> createState() => _IptvVodCatalogScreenState();
}

class _IptvVodCatalogScreenState extends State<IptvVodCatalogScreen> {
  static const String _prefsHiddenVodCategories = 'hidden_vod_category_ids';
  static const String _prefsHiddenSeriesCategories =
      'hidden_series_category_ids';

  String get _prefsHiddenKey =>
      widget.type == 'series' ? _prefsHiddenSeriesCategories : _prefsHiddenVodCategories;
  List<XtreamCategory> _categories = [];
  List<XtreamCategory> _allCategories = [];
  Set<String> _hiddenCategoryIds = {};
  List<XtreamVodItem> _allMovies = [];
  List<XtreamSeriesItem> _allSeries = [];

  String? _selectedCategoryId; // null = Alla
  String _searchQuery = '';
  String _sortMode = 'default';
  bool _loading = true;

  double _parseRating(String? raw) {
    if (raw == null || raw.trim().isEmpty) return -1;
    return double.tryParse(raw.replaceAll(',', '.').trim()) ?? -1;
  }

  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<XtreamCategory> _visibleCategories() {
    return _allCategories
        .where((c) => !_hiddenCategoryIds.contains(c.id))
        .toList();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _hiddenCategoryIds =
          (prefs.getStringList(_prefsHiddenKey) ?? []).toSet();
      if (widget.type == 'series') {
        final cats = await widget.service.getSeriesCategories();
        final list = await widget.service.getSeries();
        if (mounted) {
          setState(() {
            _allCategories = cats;
            _categories = _visibleCategories();
            _allSeries = list;
            _loading = false;
          });
        }
      } else {
        final cats = await widget.service.getVodCategories();
        final list = await widget.service.getVodStreams();
        if (mounted) {
          setState(() {
            _allCategories = cats;
            _categories = _visibleCategories();
            _allMovies = list;
            _loading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('IPTV VOD LOAD ERROR: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveHiddenCategories() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsHiddenKey, _hiddenCategoryIds.toList());
  }

  Future<void> _openCategoryManager() async {
    final tempHidden = Set<String>.from(_hiddenCategoryIds);
    final searchCtrl = TextEditingController();
    String query = '';
    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final filtered = _allCategories.where((cat) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return cat.name.toLowerCase().contains(q);
            }).toList();
            return AlertDialog(
              title: const Text('Visa/dölj grupper'),
              content: SizedBox(
                width: 900,
                height: 560,
                child: _allCategories.isEmpty
                    ? const Center(child: Text('Inga grupper tillgängliga.'))
                    : Column(
                        children: [
                          TextField(
                            controller: searchCtrl,
                            autofocus: true,
                            decoration: InputDecoration(
                              hintText: 'Filtrera grupper (t.ex. SE)',
                              prefixIcon: const Icon(Icons.search),
                              border: const OutlineInputBorder(),
                              isDense: true,
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Rensa filter',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        searchCtrl.clear();
                                        setDialogState(() => query = '');
                                      },
                                    ),
                            ),
                            onChanged: (value) =>
                                setDialogState(() => query = value.trim()),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              query.isEmpty
                                  ? '${_allCategories.length} grupper'
                                  : '${filtered.length} av ${_allCategories.length} grupper',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: filtered.isEmpty
                                ? const Center(
                                    child: Text('Inga grupper matchar filtret.'),
                                  )
                                : GridView.builder(
                                    itemCount: filtered.length,
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      mainAxisExtent: 44,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 2,
                                    ),
                                    itemBuilder: (context, i) {
                                      final cat = filtered[i];
                                      final visible =
                                          !tempHidden.contains(cat.id);
                                      return CheckboxListTile(
                                        value: visible,
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        visualDensity: VisualDensity.compact,
                                        controlAffinity:
                                            ListTileControlAffinity.leading,
                                        title: Text(
                                          cat.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onChanged: (value) {
                                          setDialogState(() {
                                            if (value == true) {
                                              tempHidden.remove(cat.id);
                                            } else {
                                              tempHidden.add(cat.id);
                                            }
                                          });
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setDialogState(() {
                      for (final cat in filtered) {
                        tempHidden.remove(cat.id);
                      }
                    });
                  },
                  child: Text(query.isEmpty ? 'Visa alla' : 'Visa matchande'),
                ),
                TextButton(
                  onPressed: () {
                    setDialogState(() {
                      for (final cat in filtered) {
                        tempHidden.add(cat.id);
                      }
                    });
                  },
                  child: Text(query.isEmpty ? 'Dölj alla' : 'Dölj matchande'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Avbryt'),
                ),
                FilledButton(
                  onPressed: () async {
                    setState(() {
                      _hiddenCategoryIds = Set<String>.from(tempHidden);
                      _categories = _visibleCategories();
                      if (_selectedCategoryId != null &&
                          !_categories.any((c) => c.id == _selectedCategoryId)) {
                        _selectedCategoryId = null;
                      }
                    });
                    await _saveHiddenCategories();
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Spara'),
                ),
              ],
            );
          },
        );
      },
    );
    // Dispose after dialog exit animation to avoid "used after being disposed".
    await Future<void>.delayed(const Duration(milliseconds: 300));
    searchCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSeries = widget.type == 'series';
    final q = _searchQuery.toLowerCase().trim();

    // Filtrera lista på vald kategori + sökord
    final filteredMovies = _allMovies.where((m) {
      final matchCat = _selectedCategoryId == null
          ? !_hiddenCategoryIds.contains(m.categoryId)
          : m.categoryId == _selectedCategoryId;
      final matchQuery = q.isEmpty || m.name.toLowerCase().contains(q);
      return matchCat && matchQuery;
    }).toList();

    final filteredSeries = _allSeries.where((s) {
      final matchCat = _selectedCategoryId == null
          ? !_hiddenCategoryIds.contains(s.categoryId)
          : s.categoryId == _selectedCategoryId;
      final matchQuery = q.isEmpty || s.name.toLowerCase().contains(q);
      return matchCat && matchQuery;
    }).toList();

    // Sortera listorna utifrån valt sorteringsläge
    switch (_sortMode) {
      case 'newest':
        filteredMovies.sort((a, b) => b.streamId.compareTo(a.streamId));
        filteredSeries.sort((a, b) => b.seriesId.compareTo(a.seriesId));
        break;
      case 'rating_desc':
        filteredMovies.sort(
            (a, b) => _parseRating(b.rating).compareTo(_parseRating(a.rating)));
        filteredSeries.sort(
            (a, b) => _parseRating(b.rating).compareTo(_parseRating(a.rating)));
        break;
      case 'rating_asc':
        filteredMovies.sort(
            (a, b) => _parseRating(a.rating).compareTo(_parseRating(b.rating)));
        filteredSeries.sort(
            (a, b) => _parseRating(a.rating).compareTo(_parseRating(b.rating)));
        break;
      case 'name_asc':
        filteredMovies.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        filteredSeries.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case 'name_desc':
        filteredMovies.sort(
            (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        filteredSeries.sort(
            (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
      default:
        break;
    }

    final count = isSeries ? filteredSeries.length : filteredMovies.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isSeries
              ? 'IPTV-katalog: Serier ($count)'
              : 'IPTV-katalog: Filmer ($count)',
        ),
        backgroundColor: const Color(0xFF16181D),
        actions: [
          IconButton(
            tooltip: 'Visa/dölj grupper',
            icon: const Icon(Icons.filter_list),
            onPressed: _openCategoryManager,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // Vänsterkolumn: Kategorier
                SizedBox(
                  width: 260,
                  child: Material(
                    color: const Color(0xFF12141A),
                    child: ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Grupper',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.8),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _openCategoryManager,
                                child: const Text('Hantera'),
                              ),
                            ],
                          ),
                        ),
                        ListTile(
                          selected: _selectedCategoryId == null,
                          selectedTileColor:
                              Colors.blueAccent.withValues(alpha: 0.2),
                          title: const Text('Alla kategorier'),
                          onTap: () =>
                              setState(() => _selectedCategoryId = null),
                        ),
                        const Divider(height: 1),
                        if (_categories.isEmpty && _allCategories.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'Alla grupper är dolda.\nTryck på "Hantera" för att visa några igen.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white54),
                            ),
                          ),
                        ..._categories.map(
                          (c) => ListTile(
                            dense: true,
                            selected: _selectedCategoryId == c.id,
                            selectedTileColor:
                                Colors.blueAccent.withValues(alpha: 0.2),
                            title: Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () =>
                                setState(() => _selectedCategoryId = c.id),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const VerticalDivider(width: 1),

                // Högerkolumn: Sökfält + posterrutnät
                Expanded(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                decoration: InputDecoration(
                                  hintText: isSeries
                                      ? 'Sök bland alla IPTV-serier...'
                                      : 'Sök bland alla IPTV-filmer...',
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            setState(() => _searchQuery = '');
                                          },
                                        )
                                      : null,
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 210,
                              child: DropdownButtonFormField<String>(
                                initialValue: _sortMode,
                                isDense: true,
                                decoration: const InputDecoration(
                                  labelText: 'Sortera',
                                  prefixIcon: Icon(Icons.sort),
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'default',
                                      child: Text('Standard')),
                                  DropdownMenuItem(
                                      value: 'newest',
                                      child: Text('Nyast tillagd')),
                                  DropdownMenuItem(
                                      value: 'rating_desc',
                                      child: Text('Högst betyg')),
                                  DropdownMenuItem(
                                      value: 'rating_asc',
                                      child: Text('Lägst betyg')),
                                  DropdownMenuItem(
                                      value: 'name_asc',
                                      child: Text('Namn (A–Ö)')),
                                  DropdownMenuItem(
                                      value: 'name_desc',
                                      child: Text('Namn (Ö–A)')),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _sortMode = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: GridView.builder(
                          padding: const EdgeInsets.all(16),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 170,
                            childAspectRatio: 0.67,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 14,
                          ),
                          itemCount: count,
                          itemBuilder: (context, index) {
                            if (isSeries) {
                              final s = filteredSeries[index];
                              return _buildPosterCard(
                                title: s.name,
                                imageUrl: s.coverUrl,
                                icon: Icons.tv,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SeriesDetailScreen(
                                        service: widget.service,
                                        series: s,
                                      ),
                                    ),
                                  );
                                },
                              );
                            } else {
                              final m = filteredMovies[index];
                              return _buildPosterCard(
                                title: m.name,
                                imageUrl: m.iconUrl,
                                icon: Icons.movie,
                                onTap: () {
                                  final url = widget.service.getVodStreamUrl(
                                    m.streamId,
                                    m.containerExtension,
                                  );
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SimpleVideoPlayerScreen(
                                        title: m.name,
                                        url: url,
                                      ),
                                    ),
                                  );
                                },
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildPosterCard({
    required String title,
    required String? imageUrl,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final hasImage = imageUrl != null && imageUrl.trim().isNotEmpty;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                color: const Color(0xFF1E222A),
                child: hasImage
                    ? Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Icon(icon, size: 36, color: Colors.white24),
                        ),
                      )
                    : Center(
                        child: Icon(icon, size: 36, color: Colors.white24),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, height: 1.25),
          ),
        ],
      ),
    );
  }
}
