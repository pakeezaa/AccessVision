import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/detection.dart';
import '../../core/services/announcement_engine.dart';
import '../../core/services/command_bus.dart';
import '../../core/services/detector_service.dart';
import '../../core/services/history_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/round_action.dart';

class DetectScreen extends StatefulWidget {
  const DetectScreen({super.key});

  @override
  State<DetectScreen> createState() => _DetectScreenState();
}

class _DetectScreenState extends State<DetectScreen>
    with WidgetsBindingObserver {
  final _detector = DetectorService();
  final _engine = AnnouncementEngine();
  final _tts = TtsService.instance;

  CameraController? _cam;
  String? _error;
  List<Detection> _dets = [];
  String _message = 'Starting camera...';

  bool _initializing = false;
  bool _busy = false;
  bool _paused = false;
  bool _disposed = false;
  DateTime _lastRun = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _describeTimer;
  bool _describing = false; // continuous description is on
  int _descRun = 0;
  StreamSubscription<VoiceIntent>? _sub;
  VoiceIntent? _pendingIntent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pendingIntent = CommandBus.instance.takePending();
    _sub = CommandBus.instance.stream.listen(_onIntent);
    _init();
  }

  Future<void> _init() async {
    // The permission dialog makes the app go inactive -> resumed while this is
    // still running; without this guard the camera would be opened twice.
    if (_initializing || _cam != null || _disposed) return;
    _initializing = true;
    try {
      await _detector.load();
      // Give a previous screen a moment to release the camera.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (_disposed) return;

      final cams = await availableCameras();
      if (cams.isEmpty) {
        if (mounted) setState(() => _error = 'No camera was found on this phone.');
        return;
      }
      final cam = cams.firstWhere(
            (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final ctrl = CameraController(
        cam,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      try {
        await ctrl.initialize();
      } on CameraException catch (e) {
        if (e.code.toLowerCase().contains('denied')) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 800));
        await ctrl.initialize(); // one retry (camera was still closing)
      }
      if (!mounted || _disposed) {
        await ctrl.dispose();
        return;
      }
      _cam = ctrl;
      await ctrl.startImageStream(_onFrame);

      final String hello;
      if (_detector.hasModel) {
        hello = 'Camera ready. Scanning.';
        setState(() => _message = 'Scanning...');
      } else {
        hello = 'Camera ready, but the detection model did not load.';
        setState(() => _message =
        'Model not loaded: ${_detector.loadError ?? "unknown reason"}');
      }
      _tts.speak(hello, remember: false, interrupt: false);
      final pending = _pendingIntent;
      _pendingIntent = null;
      if (pending != null) {
        // "Describe" needs a moment for the first detections to arrive.
        _describeTimer = Timer(
            Duration(seconds: pending == VoiceIntent.describe ? 3 : 0),
                () => _onIntent(pending));
      }
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _error = e.code.toLowerCase().contains('denied')
            ? 'Camera permission was denied. Allow the camera for '
            'AccessVision in your phone settings.'
            : 'Camera error: ${e.description ?? e.code}');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start the camera: $e');
    } finally {
      _initializing = false;
    }
  }

  Future<void> _stopCamera() async {
    _describeTimer?.cancel();
    final c = _cam;
    _cam = null;
    if (c == null) return;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    try {
      await c.dispose();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _stopDescribing(announce: false);
      _stopCamera();
    } else if (state == AppLifecycleState.resumed && _cam == null) {
      _init();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _descRun++;
    _sub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _paused = true;
    _stopCamera();
    _detector.dispose();
    _tts.stop();
    super.dispose();
  }

  // ---- frame loop ----
  Future<void> _onFrame(CameraImage img) async {
    if (_busy || _paused || CommandBus.instance.listening.value || !mounted) {
      return;
    }
    final cam = _cam;
    if (cam == null) return;
    final now = DateTime.now();
    if (now.difference(_lastRun).inMilliseconds < 250) return;
    _busy = true;
    _lastRun = now;
    try {
      final dets = await _detector.detect(img, cam.description.sensorOrientation);
      if (!mounted || _paused) return;

      final msg = _engine.process(dets,
          threshold: SettingsService.instance.confidence);
      // While describing continuously, only hazard warnings may speak.
      final spoken = (msg != null && (!_describing || _engine.lastWasHazard))
          ? msg
          : null;
      if (spoken != null) {
        final hazard = _engine.lastWasHazard;
        // Hazards cut in; everything else waits for the current sentence.
        _tts.speak(msg!, interrupt: hazard);
        if (hazard) {
          if (SettingsService.instance.haptics) HapticFeedback.heavyImpact();
          HistoryService.instance.add('alert', msg);
        }
      }
      setState(() {
        _dets = dets;
        if (spoken != null) _message = spoken;
      });
    } catch (e, st) {
      debugPrint('Detect error: $e\n$st');
      if (mounted) setState(() => _message = 'Detection error: $e');
    } finally {
      _busy = false;
    }
  }

  // ---- actions ----
  /// Describe button / "describe": starts continuous description, or stops it.
  void _toggleDescribing() {
    if (_describing) {
      _stopDescribing();
    } else {
      _startDescribing();
    }
  }

  void _startDescribing() {
    if (_describing) return;
    if (_paused) setState(() => _paused = false);
    if (SettingsService.instance.haptics) HapticFeedback.mediumImpact();
    setState(() => _describing = true);
    _describeLoop(++_descRun);
  }

  void _stopDescribing({bool announce = true}) {
    if (!_describing) return;
    _descRun++; // makes the running loop exit
    if (mounted) setState(() => _describing = false);
    _tts.stop();
    if (announce) _tts.speak('Stopped describing.', remember: false);
  }

  /// Keeps describing the scene by voice until [_stopDescribing] is called.
  /// Repeats a sentence only when the scene changed, or after 12 quiet seconds.
  Future<void> _describeLoop(int run) async {
    String last = '';
    var lastSpoken = DateTime.fromMillisecondsSinceEpoch(0);
    var savedToHistory = false;

    bool alive() => mounted && run == _descRun;
    Future<void> nap(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

    while (alive()) {
      // Wait while detection is paused, the mic is open, or a hazard warning
      // is being spoken.
      if (_paused || CommandBus.instance.listening.value || _tts.isSpeaking) {
        await nap(300);
        continue;
      }
      final text = _engine.describe(_dets,
          threshold: SettingsService.instance.confidence);
      final changed = text != last;
      final stale = DateTime.now().difference(lastSpoken).inSeconds >= 12;
      if (!changed && !stale) {
        await nap(500);
        continue;
      }
      last = text;
      lastSpoken = DateTime.now();
      setState(() => _message = text);
      if (!savedToHistory) {
        savedToHistory = true;
        HistoryService.instance.add('scene', text);
      }
      await _tts.speak(text, wait: true);
      if (!alive()) return;
      await nap(1500); // short breath between descriptions
    }
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    _tts.stop();
    if (_paused) {
      _tts.speak('Paused.', remember: false);
    } else {
      _engine.reset();
      _tts.speak('Resumed.', remember: false);
    }
  }

  void _onIntent(VoiceIntent intent) {
    if (!mounted) return;
    switch (intent) {
      case VoiceIntent.describe:
        _startDescribing();
      case VoiceIntent.repeat:
        _tts.repeat();
      case VoiceIntent.pause:
      // "stop" ends continuous description first; otherwise it pauses.
        if (_describing) {
          _stopDescribing();
        } else if (!_paused) {
          _togglePause();
        }
      case VoiceIntent.resume:
        if (_paused) _togglePause();
      default:
        break;
    }
  }

  // ---- UI ----
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _error != null ? _errorView() : _mainView(),
    );
  }

  Widget _errorView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.no_photography_outlined,
              size: 72, color: Colors.white70),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19, color: Colors.white)),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () {
              setState(() => _error = null);
              _init();
            },
            child: const Text('Try again'),
          ),
        ],
      ),
    ),
  );

  Widget _mainView() {
    final cam = _cam;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Camera + boxes
        if (cam != null && cam.value.isInitialized)
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: cam.value.previewSize!.height,
                height: cam.value.previewSize!.width,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CameraPreview(cam),
                    CustomPaint(painter: _BoxPainter(_dets)),
                  ],
                ),
              ),
            ),
          )
        else
          const Center(
              child: CircularProgressIndicator(color: AppColors.accent)),

        // Top bar
        Positioned(top: 0, left: 0, right: 0, child: _topBar()),

        // Bottom panel
        Positioned(left: 0, right: 0, bottom: 0, child: _panel()),
      ],
    );
  }

  Widget _topBar() {
    String status;
    Color dot;
    if (!_detector.hasModel) {
      status = 'Model not loaded';
      dot = AppColors.error;
    } else if (_paused) {
      status = 'Paused';
      dot = AppColors.accent;
    } else if (_describing) {
      status = 'Describing';
      dot = AppColors.accent;
    } else {
      status = _dets.isEmpty ? 'Scanning' : '${_dets.length} detected';
      dot = const Color(0xFF4CAF50);
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Align(
        alignment: Alignment.centerRight,
        child: Semantics(
          liveRegion: true,
          label: 'Status: $status',
          child: ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text(status,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                _message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 18, height: 1.3, color: AppColors.textPrimary),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              RoundAction(
                icon: _describing
                    ? Icons.stop_rounded
                    : Icons.record_voice_over_rounded,
                label: _describing ? 'Stop' : 'Describe',
                style: RoundActionStyle.primary,
                onTap: _toggleDescribing,
              ),
              RoundAction(
                icon: Icons.replay_rounded,
                label: 'Repeat',
                onTap: () => _tts.repeat(),
              ),
              RoundAction(
                icon: _paused
                    ? Icons.play_arrow_rounded
                    : Icons.pause_rounded,
                label: _paused ? 'Resume' : 'Pause',
                onTap: _togglePause,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  final List<Detection> dets;
  _BoxPainter(this.dets);

  @override
  void paint(Canvas canvas, Size size) {
    for (final d in dets) {
      final color = d.isHazard ? AppColors.error : AppColors.accent;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          d.box.left * size.width,
          d.box.top * size.height,
          d.box.right * size.width,
          d.box.bottom * size.height,
        ),
        const Radius.circular(6),
      );
      canvas.drawRRect(
          r,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4);

      final tp = TextPainter(
        text: TextSpan(
          text: ' ${d.label} ${(d.confidence * 100).round()}% ',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: d.isHazard ? Colors.white : Colors.black,
            backgroundColor: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas,
          Offset(r.left, (r.top - tp.height).clamp(0, size.height)));
    }
  }

  @override
  bool shouldRepaint(covariant _BoxPainter old) => old.dets != dets;
}
