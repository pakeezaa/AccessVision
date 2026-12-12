import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/detection.dart';
import '../../core/services/announcement_engine.dart';
import '../../core/services/detector_service.dart';
import '../../core/services/history_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../core/theme/app_theme.dart';

class DetectScreen extends StatefulWidget {
  final bool describeOnStart;
  const DetectScreen({super.key, this.describeOnStart = false});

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

  bool _busy = false;
  bool _paused = false;
  bool _listening = false;
  DateTime _lastRun = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastFrame = DateTime.now();
  double _fps = 0;
  int _latencyMs = 0;
  int _speechMs = 0;
  Timer? _describeTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    try {
      await _detector.load();
      final cams = await availableCameras();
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
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _cam = ctrl;
      await ctrl.startImageStream(_onFrame);
      setState(() => _message = 'Scanning...');
      _tts.speak(_detector.hasModel
          ? 'Camera ready. Scanning.'
          : 'Camera ready. Demo mode, no model file found.');
      if (widget.describeOnStart) {
        _describeTimer = Timer(const Duration(seconds: 3), _describe);
      }
    } on CameraException catch (e) {
      setState(() => _error = e.code.toLowerCase().contains('denied')
          ? 'Camera permission was denied. Enable it in system settings.'
          : 'Camera error: ${e.description ?? e.code}');
    } catch (_) {
      setState(() => _error = 'Could not start the camera.');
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
    await c.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _stopCamera();
    } else if (state == AppLifecycleState.resumed && _cam == null) {
      _init();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _paused = true;
    _stopCamera();
    _detector.dispose();
    _tts.stop();
    super.dispose();
  }

  // ---- frame loop ----
  Future<void> _onFrame(CameraImage img) async {
    if (_busy || _paused || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_lastRun).inMilliseconds < 250) return;
    _busy = true;
    _lastRun = now;
    final sw = Stopwatch()..start();
    try {
      final dets = await _detector.detect(
          img, _cam!.description.sensorOrientation);
      final latency = sw.elapsedMilliseconds;

      final dt = now.difference(_lastFrame).inMilliseconds;
      _lastFrame = now;
      if (dt > 0) _fps = _fps == 0 ? 1000 / dt : _fps * 0.8 + (1000 / dt) * 0.2;

      final msg = _engine.process(dets,
          threshold: SettingsService.instance.confidence);
      if (msg != null) {
        _speechMs = sw.elapsedMilliseconds;
        _tts.speak(msg);
        if (_engine.lastWasHazard) {
          if (SettingsService.instance.haptics) HapticFeedback.heavyImpact();
          HistoryService.instance.add('alert', msg);
        }
      }
      if (mounted) {
        setState(() {
          _dets = dets;
          _latencyMs = latency;
          if (msg != null) _message = msg;
        });
      }
    } catch (e, st) {
      debugPrint('Detect error: $e\n$st');
      if (mounted) setState(() => _message = 'Detection error: $e');
    } finally {
      _busy = false;
    }
  }

  // ---- actions ----
  void _describe() {
    final text = _engine.describe(_dets,
        threshold: SettingsService.instance.confidence);
    setState(() => _message = text);
    _tts.speak(text);
    HistoryService.instance.add('scene', text);
    if (SettingsService.instance.haptics) HapticFeedback.mediumImpact();
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _tts.stop();
      _tts.speak('Paused.', remember: false);
    } else {
      _engine.reset();
      _tts.speak('Resumed.', remember: false);
    }
  }

  Future<void> _voice() async {
    if (!SettingsService.instance.voiceCommands) {
      _tts.speak('Voice commands are turned off in settings.');
      return;
    }
    await _tts.stop();
    HapticFeedback.mediumImpact();
    setState(() => _listening = true);
    final heard = await VoiceCommandService.instance.listenOnce();
    if (!mounted) return;
    setState(() => _listening = false);
    switch (VoiceCommandService.parse(heard)) {
      case VoiceIntent.describe:
        _describe();
      case VoiceIntent.repeat:
        _tts.repeat();
      case VoiceIntent.pause:
        if (!_paused) _togglePause();
      case VoiceIntent.resume:
        if (_paused) _togglePause();
      case VoiceIntent.back:
        Navigator.of(context).pop();
      default:
        _tts.speak('Try: describe, repeat, pause, resume, or go back.');
    }
  }

  // ---- UI ----
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Detect')),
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
    return Column(
      children: [
        Expanded(
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (cam != null && cam.value.isInitialized)
                  FittedBox(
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
                  )
                else
                  const Center(
                      child: CircularProgressIndicator(color: AppColors.accent)),
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!_detector.hasModel)
                        _chip('DEMO MODE', AppColors.accent, Colors.black),
                      if (_paused) _chip('PAUSED', AppColors.error, Colors.white),
                      _chip('${_fps.toStringAsFixed(1)} FPS', Colors.black54,
                          Colors.white),
                      _chip('Infer $_latencyMs ms', Colors.black54, Colors.white),
                      _chip('Speech $_speechMs ms', Colors.black54, Colors.white),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _panel(),
      ],
    );
  }

  Widget _chip(String t, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration:
    BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
    child: Text(t,
        style: TextStyle(
            fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
  );

  Widget _panel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border, width: 1.5),
                ),
                child: Text(_message,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 18, color: AppColors.textPrimary)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _describe,
                    icon: const Icon(Icons.record_voice_over),
                    label: const Text('Describe'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _tts.repeat(),
                    icon: const Icon(Icons.replay),
                    label: const Text('Repeat'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _togglePause,
                    icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                    label: Text(_paused ? 'Resume' : 'Pause'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _listening ? null : _voice,
                    icon: Icon(_listening ? Icons.hearing : Icons.mic),
                    label: Text(_listening ? 'Listening' : 'Voice'),
                  ),
                ),
              ],
            ),
          ],
        ),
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
      final r = Rect.fromLTRB(
        d.box.left * size.width,
        d.box.top * size.height,
        d.box.right * size.width,
        d.box.bottom * size.height,
      );
      canvas.drawRect(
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
      tp.paint(
          canvas, Offset(r.left, (r.top - tp.height).clamp(0, size.height)));
    }
  }

  @override
  bool shouldRepaint(covariant _BoxPainter old) => old.dets != dets;
}