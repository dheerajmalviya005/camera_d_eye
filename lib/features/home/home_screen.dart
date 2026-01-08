import 'dart:async';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:d_eye/api/camera_api.dart';

class CameraChannel {
  final String camId;
  final String name;
  final String playUrl;

  CameraChannel({
    required this.camId,
    required this.name,
    required this.playUrl,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _gridCount = 4;

  final Map<int, CameraChannel> _channels = {};
  final Map<int, Player> _players = {};
  final Map<int, VideoController> _videoControllers = {};

  List<ApiCamera> _apiCameras = [];
  bool _loading = true;
  String? _error;

  // per-tile busy (start/stop) loader
  final Set<int> _tileBusy = {};

  @override
  void initState() {
    super.initState();
    MediaKit.ensureInitialized();
    _bootstrap();
  }

  @override
  void dispose() {
    // best-effort stop all started
    for (final ch in _channels.values.toList()) {
      final cam = _findCamById(ch.camId);
      unawaited(CameraApi.stopSafe(cam));
    }

    for (final p in _players.values) {
      p.dispose();
    }
    _players.clear();
    _videoControllers.clear();
    _channels.clear();
    _tileBusy.clear();

    super.dispose();
  }

  ApiCamera _fallbackCam(String camId) {
    return ApiCamera(
      id: camId,
      name: camId,
      playUrl: "",
      startUrl: "/stream/$camId/start",
      stopUrl: "/stream/$camId/stop",
    );
  }

  ApiCamera _findCamById(String camId) {
    return _apiCameras.firstWhere(
      (c) => c.id == camId,
      orElse: () => _fallbackCam(camId),
    );
  }

  int _crossAxisCountForGrid(int gridCount) {
    if (gridCount == 4) return 2;
    if (gridCount == 8) return 2;
    if (gridCount == 12) return 3;
    return 4;
  }

  Future<void> _bootstrap() async {
    try {
      if (mounted) {
        setState(() {
          _loading = true;
          _error = null;
        });
      }

      _apiCameras = await CameraApi.getCamerasSafe();
      if (_apiCameras.isEmpty) {
        // ignore: avoid_print
        print("[HOME] No cameras returned (API error or empty list).");
      }

      await _applyLayoutAndAutoPlay(_gridCount);

      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _applyLayoutAndAutoPlay(int newGridCount) async {
    // stop old started streams
    for (final ch in _channels.values.toList()) {
      final cam = _findCamById(ch.camId);
      await CameraApi.stopSafe(cam);
    }

    // dispose all players
    for (final p in _players.values) {
      p.dispose();
    }
    _players.clear();
    _videoControllers.clear();
    _channels.clear();
    _tileBusy.clear();

    if (mounted) setState(() => _gridCount = newGridCount);

    final count = (_apiCameras.length < newGridCount)
        ? _apiCameras.length
        : newGridCount;

    // auto-start first N cameras
    for (int i = 0; i < count; i++) {
      await _startOneTile(i);
      await Future.delayed(const Duration(milliseconds: 120));
    }

    if (mounted) setState(() {});
  }

  Future<void> _startOneTile(int index) async {
    if (_tileBusy.contains(index)) return;
    if (index < 0 || index >= _apiCameras.length) return;

    final cam = _apiCameras[index];

    if (mounted) {
      setState(() => _tileBusy.add(index));
    }

    try {
      // already running?
      if (_channels[index] != null && _players[index] != null) return;

      final playUrl = await CameraApi.startAndGetPlayUrl(cam);
      if (playUrl == null) {
        // ignore: avoid_print
        print("[TILE_START_FAIL] ${cam.id}");
        return;
      }

      // ignore: avoid_print
      print("[PLAY_URL] ${cam.id} -> $playUrl");

      final player = Player();
      final vc = VideoController(player);

      _players[index] = player;
      _videoControllers[index] = vc;
      _channels[index] = CameraChannel(
        camId: cam.id,
        name: cam.name,
        playUrl: playUrl,
      );

      await player.open(Media(playUrl), play: true);
    } finally {
      if (mounted) {
        setState(() => _tileBusy.remove(index));
      }
    }
  }

  Future<void> _stopOneTile(int index) async {
    if (_tileBusy.contains(index)) return;

    final ch = _channels[index];
    if (ch == null) return;

    if (mounted) {
      setState(() => _tileBusy.add(index));
    }

    try {
      // 1) stop player local
      final p = _players[index];
      if (p != null) {
        try {
          await p.stop();
        } catch (_) {}
        p.dispose();
      }

      // 2) stop API
      final cam = _findCamById(ch.camId);
      await CameraApi.stopSafe(cam);

      // 3) clear maps
      _players.remove(index);
      _videoControllers.remove(index);
      _channels.remove(index);
    } finally {
      if (mounted) {
        setState(() => _tileBusy.remove(index));
      }
    }
  }

  Future<void> _toggleTile(int index) async {
    // if running -> stop, else start
    final isRunning = _channels[index] != null && _players[index] != null;
    if (isRunning) {
      await _stopOneTile(index);
    } else {
      await _startOneTile(index);
    }
  }

  void _openGridSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) {
        final items = [4, 8, 12, 16];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 14),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    "Select Layout",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: items.map((n) {
                    final selected = _gridCount == n;
                    return ChoiceChip(
                      label: Text("$n Cameras"),
                      selected: selected,
                      onSelected: (_) async {
                        Navigator.pop(context);
                        setState(() => _loading = true);
                        try {
                          await _applyLayoutAndAutoPlay(n);
                        } catch (e) {
                          if (mounted) setState(() => _error = e.toString());
                        } finally {
                          if (mounted) setState(() => _loading = false);
                        }
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final crossAxis = _crossAxisCountForGrid(_gridCount);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.6,

        // ✅ LEFT: Profile icon
        leading: IconButton(
          icon: const Icon(
            Icons.account_circle,
            size: 30,
            color: Colors.black87,
          ),
          onPressed: () {
            // ✅ Navigate to Profile page
            Navigator.pushNamed(context, "/profile");
          },
        ),

        title: const Text(
          "Live CCTV",
          style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w700),
        ),
        centerTitle: true,

        // ✅ RIGHT: Data Log + Notification + Refresh
        actions: [
          IconButton(
            tooltip: "Data Log",
            icon: const Icon(Icons.receipt_long, color: Colors.black87),
            onPressed: () {
              // ✅ Navigate to Data Logs page
              Navigator.pushNamed(context, "/logs");
            },
          ),
          IconButton(
            tooltip: "Notifications",
            icon: const Icon(Icons.notifications_none, color: Colors.black87),
            onPressed: () {
              // ✅ Navigate to Notifications page
              Navigator.pushNamed(context, "/notifications");
            },
          ),
          IconButton(
            tooltip: "Refresh",
            icon: const Icon(Icons.refresh, color: Colors.black87),
            onPressed: _bootstrap,
          ),
          const SizedBox(width: 6),
        ],
      ),

      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(12),
              child: GridView.builder(
                itemCount: _gridCount,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxis,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 16 / 10,
                ),
                itemBuilder: (_, index) {
                  final ch = _channels[index];
                  final vc = _videoControllers[index];
                  final busy = _tileBusy.contains(index);

                  return GestureDetector(
                    onTap: () => _toggleTile(index), // ✅ toggle start/stop
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: (vc != null)
                                  ? Video(controller: vc, fit: BoxFit.cover)
                                  : Container(
                                      color: const Color(0xFF111827),
                                      child: const Center(
                                        child: Icon(
                                          Icons.videocam_off,
                                          color: Colors.white54,
                                          size: 36,
                                        ),
                                      ),
                                    ),
                            ),

                            Positioned(
                              left: 8,
                              top: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.55),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  ch?.name ?? "Camera ${index + 1}",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),

                            // ✅ tiny hint bottom-right
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.55),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),

                            // ✅ per-tile loader overlay while start/stop
                            if (busy)
                              Positioned.fill(
                                child: Container(
                                  color: Colors.black.withOpacity(0.35),
                                  child: const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openGridSelector,
        icon: const Icon(Icons.grid_view),
        label: const Text("Layout"),
      ),
    );
  }
}
