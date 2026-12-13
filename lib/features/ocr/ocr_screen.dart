import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/services/command_bus.dart';
import '../../core/services/history_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/round_action.dart';

class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key});

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  final _tts = TtsService.instance;
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  CameraController? _cam;
  String? _error;
  String? _imagePath;
  List<String> _blocks = [];
  bool _processing = false;
  bool _reading = false;
  bool _disposed = false;
  int _index = 0;
  int _runId = 0;
  StreamSubscription<VoiceIntent>? _sub;
  VoiceIntent? _pendingIntent;

  @override
  void initState() {
    super.initState();
    _pendingIntent = CommandBus.instance.takePending();
    _sub = CommandBus.instance.stream.listen(_onIntent);
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      // Give the Detect screen a moment to release the camera.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (_disposed) return;
      final cams = await availableCameras();
      if (cams.isEmpty) {
        if (mounted) setState(() => _error = 'No camera was found.');
        return;
      }
      final cam = cams.firstWhere(
            (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final ctrl =
      CameraController(cam, ResolutionPreset.high, enableAudio: false);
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
      setState(() => _cam = ctrl);
      _tts.speak('Point at the text, then say capture or press the button.',
          interrupt: false, remember: false);

      final pending = _pendingIntent;
      _pendingIntent = null;
      if (pending != null) {
        Future<void>.delayed(
            const Duration(milliseconds: 800), () => _onIntent(pending));
      }
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.code.toLowerCase().contains('denied')
          ? 'Camera permission was denied. You can still pick a photo from the gallery.'
          : 'Camera error: ${e.description ?? e.code}');
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start the camera: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _runId++;
    _sub?.cancel();
    _tts.stop();
    _cam?.dispose();
    _recognizer.close();
    super.dispose();
  }

  // ---- spoken commands from the shell ----
  void _onIntent(VoiceIntent intent) {
    if (!mounted) return;
    switch (intent) {
      case VoiceIntent.capture:
        _capture();
      case VoiceIntent.read:
      case VoiceIntent.resume:
        if (_blocks.isEmpty) {
          _tts.speak('There is no text yet. Say capture to scan some.');
        } else if (!_reading) {
          _readFrom(_index);
        }
      case VoiceIntent.repeat:
        if (_blocks.isNotEmpty) _readFrom(_index);
      case VoiceIntent.pause:
        _pause();
      default:
        break;
    }
  }

  Future<void> _capture() async {
    final c = _cam;
    if (c == null || !c.value.isInitialized || _processing) {
      _tts.speak('The camera is not ready yet.');
      return;
    }
    HapticFeedback.mediumImpact();
    try {
      final f = await c.takePicture();
      await _process(f.path);
    } catch (_) {
      _tts.speak('Capture failed. Please try again.');
    }
  }

  Future<void> _pickGallery() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f != null) await _process(f.path);
    } catch (_) {
      _tts.speak('Could not open the gallery.');
    }
  }

  Future<void> _process(String path) async {
    setState(() {
      _processing = true;
      _imagePath = path;
      _blocks = [];
    });
    _tts.speak('Reading, please wait.', remember: false);
    try {
      final result =
      await _recognizer.processImage(InputImage.fromFilePath(path));
      final blocks = <String>[];
      for (final b in result.blocks) {
        final t = b.text.replaceAll('\n', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
        if (t.isNotEmpty) blocks.addAll(_chunk(t));
      }
      if (!mounted) return;
      setState(() {
        _blocks = blocks;
        _processing = false;
        _index = 0;
      });
      if (blocks.isEmpty) {
        _tts.speak('No text found. Try again with better lighting.');
      } else {
        HistoryService.instance.add('ocr', blocks.join(' '));
        _readFrom(0);
      }
    } catch (e) {
      debugPrint('OCR failed: $e');
      if (!mounted) return;
      setState(() => _processing = false);
      _tts.speak('Could not read the text. Please try again.');
    }
  }

  /// Android's speech engine refuses very long strings, so split big blocks
  /// at sentence ends.
  List<String> _chunk(String text, {int max = 600}) {
    if (text.length <= max) return [text];
    final out = <String>[];
    var cur = '';
    for (final sentence in text.split(RegExp(r'(?<=[.!?])\s+'))) {
      if (cur.isNotEmpty && cur.length + sentence.length + 1 > max) {
        out.add(cur);
        cur = '';
      }
      if (sentence.length > max) {
        // no punctuation: cut at word boundaries
        var rest = sentence;
        while (rest.length > max) {
          var cut = rest.lastIndexOf(' ', max);
          if (cut <= 0) cut = max;
          out.add(rest.substring(0, cut));
          rest = rest.substring(cut).trim();
        }
        cur = rest;
      } else {
        cur = cur.isEmpty ? sentence : '$cur $sentence';
      }
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  /// Reads block [start] to the end, one after the other. Each block waits
  /// for the previous one to finish.
  Future<void> _readFrom(int start) async {
    final run = ++_runId;
    await _tts.stop();
    if (!mounted || run != _runId) return;
    setState(() => _reading = true);
    for (var k = start; k < _blocks.length; k++) {
      if (run != _runId || !mounted) return;
      setState(() => _index = k);
      await _tts.speak(_blocks[k], wait: true);
    }
    if (run == _runId && mounted) {
      setState(() {
        _reading = false;
        _index = 0;
      });
      _tts.speak('End of text.', remember: false);
    }
  }

  void _pause() {
    _runId++;
    _tts.stop();
    if (mounted) setState(() => _reading = false);
  }

  void _skip() {
    if (_index + 1 >= _blocks.length) {
      _pause();
      _tts.speak('No more text.', remember: false);
    } else {
      _readFrom(_index + 1);
    }
  }

  void _newScan() {
    _pause();
    setState(() {
      _imagePath = null;
      _blocks = [];
    });
    _tts.speak('Ready. Say capture, or press the button.', remember: false);
  }

  @override
  Widget build(BuildContext context) {
    final showResult = _imagePath != null;
    return showResult ? _resultView() : _captureView();
  }

  // ---- capture ----
  Widget _captureView() {
    final ready = _cam?.value.isInitialized ?? false;
    return Column(
      children: [
        Expanded(
          child: _error != null
              ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge),
            ),
          )
              : ready
              ? ClipRect(
            child: SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _cam!.value.previewSize!.height,
                  height: _cam!.value.previewSize!.width,
                  child: CameraPreview(_cam!),
                ),
              ),
            ),
          )
              : const Center(child: CircularProgressIndicator()),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          decoration: const BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              FilledButton.icon(
                onPressed: (!ready || _processing) ? null : _capture,
                icon: const Icon(Icons.camera_alt_rounded, size: 28),
                label: const Text('Capture and Read'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _processing ? null : _pickGallery,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Pick from Gallery'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- result ----
  Widget _resultView() {
    return Column(
      children: [
        SizedBox(
          height: 160,
          width: double.infinity,
          child: Image.file(File(_imagePath!), fit: BoxFit.cover),
        ),
        if (_processing)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_blocks.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                    'No text found.\nTry better lighting or move closer.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _blocks.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final active = i == _index && _reading;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _readFrom(i),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: active ? AppColors.tealSoft : AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: active ? AppColors.teal : AppColors.border,
                          width: active ? 2 : 1),
                    ),
                    child: Text(_blocks[i],
                        style: Theme.of(context).textTheme.bodyLarge),
                  ),
                );
              },
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              RoundAction(
                icon: _reading ? Icons.pause_rounded : Icons.play_arrow_rounded,
                label: _reading ? 'Pause' : 'Read',
                style: RoundActionStyle.primary,
                onTap: _blocks.isEmpty
                    ? null
                    : (_reading ? _pause : () => _readFrom(_index)),
              ),
              RoundAction(
                icon: Icons.replay_rounded,
                label: 'Repeat',
                onTap: _blocks.isEmpty ? null : () => _readFrom(0),
              ),
              RoundAction(
                icon: Icons.skip_next_rounded,
                label: 'Skip',
                onTap: _blocks.isEmpty ? null : _skip,
              ),
              RoundAction(
                icon: Icons.document_scanner_outlined,
                label: 'New scan',
                style: RoundActionStyle.accent,
                onTap: _newScan,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
