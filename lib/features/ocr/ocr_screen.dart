import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/services/history_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';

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
  int _index = 0;
  int _runId = 0;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cams = await availableCameras();
      final cam = cams.firstWhere(
            (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final ctrl =
      CameraController(cam, ResolutionPreset.high, enableAudio: false);
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _cam = ctrl);
      _tts.speak('Point at the text, then press capture.');
    } on CameraException catch (e) {
      setState(() => _error = e.code.toLowerCase().contains('denied')
          ? 'Camera permission was denied. You can still pick a photo from the gallery.'
          : 'Camera error: ${e.description ?? e.code}');
    } catch (_) {
      setState(() => _error = 'Could not start the camera.');
    }
  }

  @override
  void dispose() {
    _runId++;
    _tts.stop();
    _cam?.dispose();
    _recognizer.close();
    super.dispose();
  }

  Future<void> _capture() async {
    final c = _cam;
    if (c == null || !c.value.isInitialized || _processing) return;
    HapticFeedback.mediumImpact();
    try {
      final f = await c.takePicture();
      await _process(f.path);
    } catch (_) {
      _tts.speak('Capture failed. Please try again.');
    }
  }

  Future<void> _pickGallery() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (f != null) await _process(f.path);
  }

  Future<void> _process(String path) async {
    setState(() {
      _processing = true;
      _imagePath = path;
      _blocks = [];
    });
    _tts.speak('Reading, please wait.', remember: false);
    try {
      final result = await _recognizer.processImage(InputImage.fromFilePath(path));
      final blocks = result.blocks
          .map((b) => b.text.replaceAll('\n', ' ').trim())
          .where((t) => t.isNotEmpty)
          .toList();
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
    } catch (_) {
      if (!mounted) return;
      setState(() => _processing = false);
      _tts.speak('Could not read the text. Please try again.');
    }
  }

  Future<void> _readFrom(int start) async {
    final run = ++_runId;
    await _tts.stop();
    if (!mounted) return;
    setState(() => _reading = true);
    for (var k = start; k < _blocks.length; k++) {
      if (run != _runId || !mounted) return;
      setState(() => _index = k);
      await _tts.speak(_blocks[k]);
    }
    if (run == _runId && mounted) {
      setState(() => _reading = false);
      _tts.speak('End of text.', remember: false);
    }
  }

  void _pause() {
    _runId++;
    _tts.stop();
    setState(() => _reading = false);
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
    _tts.speak('Ready. Press capture.', remember: false);
  }

  @override
  Widget build(BuildContext context) {
    final showResult = _imagePath != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Read Text')),
      body: SafeArea(child: showResult ? _resultView() : _captureView()),
    );
  }

  // ---- capture ----
  Widget _captureView() {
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
              : (_cam?.value.isInitialized ?? false)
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
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              FilledButton.icon(
                onPressed: (_cam == null || _processing) ? null : _capture,
                icon: const Icon(Icons.camera_alt, size: 28),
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
          height: 170,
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
                child: Text('No text found.\nTry better lighting or move closer.',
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
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _readFrom(i),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: active
                          ? AppColors.teal.withOpacity(0.10)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: active ? AppColors.teal : AppColors.border,
                          width: active ? 2.5 : 1.5),
                    ),
                    child: Text(_blocks[i],
                        style: Theme.of(context).textTheme.bodyLarge),
                  ),
                );
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _blocks.isEmpty
                          ? null
                          : (_reading ? _pause : () => _readFrom(_index)),
                      icon: Icon(_reading ? Icons.pause : Icons.play_arrow),
                      label: Text(_reading ? 'Pause' : 'Read'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                      _blocks.isEmpty ? null : () => _readFrom(_index),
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
                      onPressed: _blocks.isEmpty ? null : _skip,
                      icon: const Icon(Icons.skip_next),
                      label: const Text('Skip'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _newScan,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('New Scan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}