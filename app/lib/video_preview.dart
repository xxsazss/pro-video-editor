import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Bundled clip used until the user imports real footage from the device.
const String kSampleAsset = 'assets/sample_clip.mp4';

/// Performance bucket used to scale preview work on low- vs high-end phones.
///
/// Low-end phones skip the expensive parts of the preview (blur/glow mask
/// filters and the parallax passes) so playback stays smooth on budget
/// Android hardware, while high-end phones render every overlay.
enum DeviceTier { low, high }

/// Best-effort tier detection: few cores or a narrow screen means low-end.
DeviceTier detectDeviceTier({int? processorCount, double? widthDp}) {
  int cores;
  try {
    cores = processorCount ?? (kIsWeb ? 8 : Platform.numberOfProcessors);
  } catch (_) {
    cores = 8;
  }
  final double width = widthDp ?? 400.0;
  if (cores <= 4 || width < 360.0) return DeviceTier.low;
  return DeviceTier.high;
}

/// Screen width in logical pixels, safe to call from `initState`.
double screenWidthDp() {
  try {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final double dpr = view.devicePixelRatio <= 0 ? 1.0 : view.devicePixelRatio;
    return view.physicalSize.width / dpr;
  } catch (_) {
    return 400.0;
  }
}

/// Playback backend contract.
///
/// The editor talks to this instead of `video_player` directly so a missing
/// plugin (widget tests, desktop) degrades to the painted fallback instead of
/// crashing, and so tests can inject a deterministic fake.
abstract class PreviewEngine {
  Future<void> load(String source);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> dispose();
  Widget buildView();

  Duration get position;
  Duration get duration;
  double get aspectRatio;
  bool get isInitialized;
  bool get isPlaying;
  String? get error;

  void addListener(VoidCallback listener);
  void removeListener(VoidCallback listener);
}

/// Real engine backed by the official `video_player` plugin
/// (ExoPlayer on Android, AVFoundation on iOS).
class VideoPlayerEngine implements PreviewEngine {
  VideoPlayerController? _controller;
  final List<VoidCallback> _listeners = <VoidCallback>[];
  String? _error;

  @override
  String? get error => _error;

  @override
  Duration get position => _controller?.value.position ?? Duration.zero;

  @override
  Duration get duration => _controller?.value.duration ?? Duration.zero;

  @override
  double get aspectRatio => _controller?.value.aspectRatio ?? 16.0 / 9.0;

  @override
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  @override
  bool get isPlaying => _controller?.value.isPlaying ?? false;

  @override
  Future<void> load(String source) async {
    await dispose();
    _error = null;
    final VideoPlayerController controller = _createController(source);
    try {
      await controller.initialize();
    } catch (e) {
      _error = e.toString();
      await controller.dispose();
      rethrow;
    }
    _controller = controller;
    _controller!.addListener(_notifyListeners);
  }

  VideoPlayerController _createController(String source) {
    final String s = source.trim();
    if (s.startsWith('http://') || s.startsWith('https://')) {
      return VideoPlayerController.networkUrl(Uri.parse(s));
    }
    if (s.startsWith('assets/')) {
      return VideoPlayerController.asset(s);
    }
    return VideoPlayerController.file(File(s));
  }

  void _notifyListeners() {
    for (final VoidCallback listener in List<VoidCallback>.of(_listeners)) {
      listener();
    }
  }

  @override
  Future<void> play() async => _controller?.play();

  @override
  Future<void> pause() async => _controller?.pause();

  @override
  Future<void> seek(Duration position) async => _controller?.seekTo(position);

  @override
  Future<void> dispose() async {
    final VideoPlayerController? controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_notifyListeners);
      await controller.dispose();
    }
    _listeners.clear();
  }

  @override
  Widget buildView() {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return VideoPlayer(controller);
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);
}

/// Editor-facing preview state. Owns one [PreviewEngine] and mirrors its
/// position/duration into plain fields the rest of the UI already consumes.
class VideoPreviewController extends ChangeNotifier {
  VideoPreviewController({PreviewEngine? engine, DeviceTier tier = DeviceTier.high})
      : _engine = engine ?? VideoPlayerEngine(),
        tier = tier {
    _engine.addListener(_onEngineTick);
  }

  final PreviewEngine _engine;

  /// Performance bucket; the preview drops expensive overlays on low-end.
  DeviceTier tier;

  String? source;
  bool isReady = false;
  bool isPlaying = false;
  String? error;
  double positionSec = 0.0;
  double durationSec = 0.0;
  double aspectRatio = 16.0 / 9.0;

  void _onEngineTick() {
    positionSec = _engine.position.inMicroseconds / 1e6;
    isPlaying = _engine.isPlaying;
    final double d = _engine.duration.inMicroseconds / 1e6;
    if (d > 0) durationSec = d;
    aspectRatio = _engine.aspectRatio;
    notifyListeners();
  }

  /// Loads [newSource] (asset path, file path or network URL). A null/empty
  /// source clears the preview and restores the painted fallback.
  Future<void> load(String? newSource) async {
    source = newSource;
    if (newSource == null || newSource.isEmpty) {
      await _engine.dispose();
      isReady = false;
      error = null;
      durationSec = 0.0;
      positionSec = 0.0;
      aspectRatio = 16.0 / 9.0;
      notifyListeners();
      return;
    }
    try {
      await _engine.load(newSource);
      isReady = _engine.isInitialized;
      error = _engine.error;
      durationSec = _engine.duration.inMicroseconds / 1e6;
      aspectRatio = _engine.aspectRatio;
      positionSec = _engine.position.inMicroseconds / 1e6;
      isPlaying = _engine.isPlaying;
    } catch (e) {
      isReady = false;
      error = e.toString();
    }
    notifyListeners();
  }

  Future<void> play() async {
    await _engine.play();
    isPlaying = _engine.isPlaying;
    notifyListeners();
  }

  Future<void> pause() async {
    await _engine.pause();
    isPlaying = _engine.isPlaying;
    notifyListeners();
  }

  Future<void> togglePlay() async => isPlaying ? pause() : play();

  Future<void> seek(double seconds) async {
    final double maxPos = durationSec > 0 ? durationSec : double.infinity;
    final double clamped = seconds.clamp(0.0, maxPos).toDouble();
    await _engine.seek(Duration(microseconds: (clamped * 1e6).round()));
    positionSec = clamped;
    notifyListeners();
  }

  Widget buildEngineView() => _engine.buildView();

  @override
  void dispose() {
    _engine.removeListener(_onEngineTick);
    _engine.dispose();
    super.dispose();
  }
}

/// Preview surface: real video when the engine is ready, otherwise the
/// painted fallback. When a video is showing, [overlay] is painted on top so
/// the AI tools read as effects applied to the footage.
class VideoPreview extends StatelessWidget {
  const VideoPreview({
    super.key,
    required this.controller,
    required this.fallback,
    this.overlay,
    this.label,
    this.overlayEnabled = true,
  });

  final VideoPreviewController controller;
  final CustomPainter fallback;
  final CustomPainter? overlay;
  final String? label;
  final bool overlayEnabled;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, _) {
        final bool ready = controller.isReady;
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (ready)
              Center(
                child: AspectRatio(
                  aspectRatio: controller.aspectRatio,
                  child: controller.buildEngineView(),
                ),
              )
            else
              CustomPaint(painter: fallback, size: Size.infinite),
            if (ready && overlayEnabled && overlay != null)
              CustomPaint(painter: overlay!, size: Size.infinite),
            if (label != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    label!,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
