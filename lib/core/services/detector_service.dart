import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/detection.dart';

class DetectorService {
  static const String _modelPath = 'assets/models/yolov10n.tflite';
  static const String _labelsPath = 'assets/models/labels.txt';

  Interpreter? _interpreter;
  List<String> labels = [];
  int _inSize = 640;

  bool get hasModel => _interpreter != null;

  Future<void> load() async {
    try {
      _interpreter = await Interpreter.fromAsset(
        _modelPath,
        options: InterpreterOptions()..threads = 4,
      );
      final raw = await rootBundle.loadString(_labelsPath);
      labels = raw
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final inT = _interpreter!.getInputTensor(0);
      _inSize = inT.shape[1];
      debugPrint('MODEL loaded. input=${inT.shape} ${inT.type} '
          'output=${_interpreter!.getOutputTensor(0).shape} '
          'labels=${labels.length} $labels');
      if (inT.type != TensorType.float32) {
        debugPrint('MODEL input is ${inT.type}, expected float32. '
            'Re-export without int8 quantization.');
      }
    } catch (e) {
      debugPrint('MODEL load failed (demo mode): $e');
      _interpreter = null;
    }
  }

  void dispose() => _interpreter?.close();

  /// Maps model labels to the app's classes. Returns null to ignore a label.
  String? _mapLabel(String raw) {
    switch (raw) {
    // Your own trained classes pass straight through
      case 'door':
      case 'stairs':
      case 'person':
      case 'chair':
      case 'table':
      case 'bench':
      case 'vehicle':
      case 'pole':
      case 'bottle':
      case 'bag':
        return raw;
    // COCO names -> app classes
      case 'car':
      case 'bus':
      case 'truck':
      case 'motorcycle':
      case 'bicycle':
        return 'vehicle';
      case 'dining table':
        return 'table';
      case 'backpack':
      case 'handbag':
      case 'suitcase':
        return 'bag';
      default:
        return null;
    }
  }

  Future<List<Detection>> detect(
      CameraImage img,
      int sensorOrientation, {
        double minConf = 0.3,
      }) async {
    if (_interpreter == null) return _demo();

    final s = _inSize;
    final input = _toInput(img, sensorOrientation, s);
    final outShape = _interpreter!.getOutputTensor(0).shape; // [1, a, b]
    final a = outShape[1], b = outShape[2];
    final output = List.generate(
        1, (_) => List.generate(a, (_) => List<double>.filled(b, 0.0)));

    _interpreter!.run(input.reshape([1, s, s, 3]), output);

    // ---- YOLOv10 / end-to-end export: [1, N, 6] = x1, y1, x2, y2, conf, cls ----
    if (a > b && b == 6) {
      double maxC = 0;
      for (int i = 0; i < a; i++) {
        maxC = max(maxC, max(output[0][i][2], output[0][i][3]));
      }
      final scale = maxC > 1.5 ? s.toDouble() : 1.0;
      final res = <Detection>[];
      for (int i = 0; i < a; i++) {
        final r = output[0][i];
        if (r[4] < minConf) continue;
        final cls = r[5].toInt();
        if (cls < 0 || cls >= labels.length) continue;
        final name = _mapLabel(labels[cls]);
        if (name == null) continue;
        res.add(Detection(
          name,
          r[4],
          Rect.fromLTRB(
            (r[0] / scale).clamp(0.0, 1.0),
            (r[1] / scale).clamp(0.0, 1.0),
            (r[2] / scale).clamp(0.0, 1.0),
            (r[3] / scale).clamp(0.0, 1.0),
          ),
        ));
      }
      return res;
    }

    // ---- Standard export: [1, 4+nc, N] or [1, N, 4+nc] ----
    final channelsFirst = a < b;
    final n = channelsFirst ? b : a;
    final ch = channelsFirst ? a : b;
    final nc = min(ch - 4, labels.length);
    double v(int i, int c) => channelsFirst ? output[0][c][i] : output[0][i][c];

    final raw = <List<double>>[];
    double maxCoord = 0;
    for (int i = 0; i < n; i++) {
      double best = 0;
      int cls = -1;
      for (int c = 0; c < nc; c++) {
        final sc = v(i, 4 + c);
        if (sc > best) {
          best = sc;
          cls = c;
        }
      }
      if (best < minConf || cls < 0) continue;
      final cx = v(i, 0), cy = v(i, 1), w = v(i, 2), h = v(i, 3);
      maxCoord = max(maxCoord, max(w, h));
      raw.add([cx, cy, w, h, best, cls.toDouble()]);
    }

    final scale = maxCoord > 1.5 ? s.toDouble() : 1.0;
    final dets = <Detection>[];
    for (final r in raw) {
      final name = _mapLabel(labels[r[5].toInt()]);
      if (name == null) continue;
      final l = ((r[0] - r[2] / 2) / scale).clamp(0.0, 1.0);
      final t = ((r[1] - r[3] / 2) / scale).clamp(0.0, 1.0);
      final rr = ((r[0] + r[2] / 2) / scale).clamp(0.0, 1.0);
      final bb = ((r[1] + r[3] / 2) / scale).clamp(0.0, 1.0);
      dets.add(Detection(name, r[4], Rect.fromLTRB(l, t, rr, bb)));
    }

    return _nms(dets);
  }

  /// YUV420 -> RGB float input, rotated upright and resized (nearest).
  Float32List _toInput(CameraImage img, int sensorOrientation, int s) {
    final input = Float32List(s * s * 3);
    final srcW = img.width, srcH = img.height;
    final rotated = sensorOrientation == 90;
    final rw = rotated ? srcH : srcW;
    final rh = rotated ? srcW : srcH;

    final yP = img.planes[0], uP = img.planes[1], vP = img.planes[2];
    final yRow = yP.bytesPerRow;
    final uvRow = uP.bytesPerRow;
    final uvPix = uP.bytesPerPixel ?? 1;

    int p = 0;
    for (int oy = 0; oy < s; oy++) {
      final ry = (oy * rh / s).floor();
      for (int ox = 0; ox < s; ox++) {
        final rx = (ox * rw / s).floor();
        final sx = rotated ? ry : rx;
        final sy = rotated ? srcH - 1 - rx : ry;

        final yv = yP.bytes[sy * yRow + sx];
        final ui = (sy >> 1) * uvRow + (sx >> 1) * uvPix;
        final u = uP.bytes[ui] - 128;
        final vv = vP.bytes[ui] - 128;

        final r = (yv + 1.402 * vv).clamp(0.0, 255.0);
        final g = (yv - 0.344136 * u - 0.714136 * vv).clamp(0.0, 255.0);
        final bl = (yv + 1.772 * u).clamp(0.0, 255.0);
        input[p++] = r / 255;
        input[p++] = g / 255;
        input[p++] = bl / 255;
      }
    }
    return input;
  }

  List<Detection> _nms(List<Detection> dets, {double iouThr = 0.45}) {
    dets.sort((a, b) => b.confidence.compareTo(a.confidence));
    final keep = <Detection>[];
    for (final d in dets) {
      var ok = true;
      for (final k in keep) {
        if (k.label == d.label && _iou(k.box, d.box) > iouThr) {
          ok = false;
          break;
        }
      }
      if (ok) keep.add(d);
    }
    return keep;
  }

  double _iou(Rect a, Rect b) {
    final i = a.intersect(b);
    if (i.width <= 0 || i.height <= 0) return 0;
    final inter = i.width * i.height;
    final union = a.width * a.height + b.width * b.height - inter;
    return union <= 0 ? 0 : inter / union;
  }

  // ---- Demo mode (no model file) ----
  List<Detection> _demo() {
    final t = (DateTime.now().millisecondsSinceEpoch ~/ 6000) % 3;
    switch (t) {
      case 0:
        return const [
          Detection('door', 0.88, Rect.fromLTRB(0.40, 0.20, 0.62, 0.85)),
          Detection('chair', 0.74, Rect.fromLTRB(0.05, 0.55, 0.28, 0.90)),
        ];
      case 1:
        return const [
          Detection('stairs', 0.81, Rect.fromLTRB(0.30, 0.45, 0.70, 0.95)),
          Detection('person', 0.69, Rect.fromLTRB(0.74, 0.25, 0.94, 0.90)),
        ];
      default:
        return const [
          Detection('table', 0.77, Rect.fromLTRB(0.20, 0.50, 0.65, 0.88)),
          Detection('bottle', 0.62, Rect.fromLTRB(0.45, 0.35, 0.52, 0.52)),
          Detection('pole', 0.71, Rect.fromLTRB(0.80, 0.10, 0.88, 0.95)),
        ];
    }
  }
}