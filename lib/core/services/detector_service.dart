import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/detection.dart';

/// Runs the YOLO TFLite model on camera frames.
///
/// Works with the layouts Ultralytics exports produce:
///  * input  [1, 3, H, W] (channels first)  or  [1, H, W, 3] (channels last)
///  * output [1, 4+classes, N]  or  [1, N, 4+classes]   (YOLOv8 / YOLO11 style)
///  * output [1, N, 6]  = x1, y1, x2, y2, score, class   (NMS-free / end-to-end)
class DetectorService {
  static const String _modelPath = 'assets/models/yolov10n.tflite';
  static const String _labelsPath = 'assets/models/labels.txt';

  Interpreter? _interpreter;
  List<String> labels = [];

  /// Why the model could not be loaded (null when it loaded fine).
  String? loadError;

  bool _loadAttempted = false;
  int _inSize = 640;
  bool _nchw = true;
  Float32List _input = Float32List(0);
  Uint8List _inputBytes = Uint8List(0);
  Float32List _out = Float32List(0);
  List<int> _outShape = const [];

  bool get hasModel => _interpreter != null;

  Future<void> load() async {
    if (_loadAttempted) return; // load once, even if the screen re-initialises
    _loadAttempted = true;
    try {
      final interpreter = await Interpreter.fromAsset(
        _modelPath,
        options: InterpreterOptions()..threads = 4,
      );

      // Strip a UTF-8 BOM (U+FEFF) if the file has one, so "person" matches.
      final raw = await rootBundle.loadString(_labelsPath);
      labels = raw
          .replaceAll('\u{FEFF}', '')
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final inT = interpreter.getInputTensor(0);
      final inShape = inT.shape;
      if (inShape.length != 4) {
        throw StateError('Unexpected model input shape $inShape');
      }
      if (inT.type != TensorType.float32) {
        throw StateError(
            'Model input is ${inT.type}, expected float32. '
                'Re-export the model without int8 quantization.');
      }

      _nchw = inShape[1] == 3 && inShape[3] != 3;
      _inSize = _nchw ? inShape[2] : inShape[1];
      _input = Float32List(_inSize * _inSize * 3);
      _inputBytes = _input.buffer.asUint8List();
      _outShape = interpreter.getOutputTensor(0).shape;
      _out = Float32List(_outShape.fold<int>(1, (a, b) => a * b));

      _interpreter = interpreter;
      loadError = null;
      debugPrint('MODEL loaded. input=$inShape ${inT.type} '
          '(${_nchw ? "NCHW" : "NHWC"}) output=$_outShape '
          'labels=${labels.length}');
    } catch (e) {
      loadError = '$e';
      _interpreter = null;
      debugPrint('MODEL load failed (demo mode): $e');
    }
  }

  void dispose() {
    final i = _interpreter;
    _interpreter = null;
    i?.close();
  }

  /// Friendlier spoken names for a few COCO labels. Everything else is
  /// announced under its own name.
  String _mapLabel(String raw) {
    switch (raw) {
      case 'dining table':
        return 'table';
      case 'potted plant':
        return 'plant';
      case 'cell phone':
        return 'phone';
      case 'tv':
        return 'television';
      default:
        return raw;
    }
  }

  Future<List<Detection>> detect(
      CameraImage img,
      int sensorOrientation, {
        double minConf = 0.3,
      }) async {
    final interpreter = _interpreter;
    if (interpreter == null) return _demo();

    _fillInput(img, sensorOrientation);

    // Raw bytes in, raw bytes out: much faster than nested Lists.
    interpreter.runInference([_inputBytes]);
    final bytes = interpreter.getOutputTensor(0).data;
    final floats = _asFloats(bytes);
    if (_out.length != floats.length) _out = Float32List(floats.length);
    _out.setRange(0, floats.length, floats);

    return _decode(minConf);
  }

  Float32List _asFloats(Uint8List b) {
    if (b.offsetInBytes % 4 == 0) {
      return b.buffer.asFloat32List(b.offsetInBytes, b.lengthInBytes ~/ 4);
    }
    return Uint8List.fromList(b).buffer.asFloat32List();
  }

  // ---------------------------------------------------------------------
  // Output decoding
  // ---------------------------------------------------------------------
  List<Detection> _decode(double minConf) {
    final shape = _outShape;
    if (shape.length < 3) return const [];
    final a = shape[1], b = shape[2];

    // End-to-end export: [1, N, 6]
    if (a > b && b == 6) return _decodeEndToEnd(a, minConf);

    // Standard export: [1, 4+nc, N] (channels first) or [1, N, 4+nc]
    final channelsFirst = a < b;
    final n = channelsFirst ? b : a;
    final ch = channelsFirst ? a : b;
    final nc = min(ch - 4, labels.length);
    if (nc <= 0) return const [];

    final raw = <List<double>>[]; // cx, cy, w, h, score, class
    var maxCoord = 0.0;
    for (var i = 0; i < n; i++) {
      var best = 0.0;
      var cls = -1;
      for (var c = 0; c < nc; c++) {
        final sc = channelsFirst ? _out[(4 + c) * n + i] : _out[i * ch + 4 + c];
        if (sc > best) {
          best = sc;
          cls = c;
        }
      }
      if (cls < 0 || best < minConf) continue;

      final cx = channelsFirst ? _out[i] : _out[i * ch];
      final cy = channelsFirst ? _out[n + i] : _out[i * ch + 1];
      final w = channelsFirst ? _out[2 * n + i] : _out[i * ch + 2];
      final h = channelsFirst ? _out[3 * n + i] : _out[i * ch + 3];
      maxCoord = max(maxCoord, max(max(cx, cy), max(w, h)));
      raw.add([cx, cy, w, h, best, cls.toDouble()]);
    }
    if (raw.isEmpty) return const [];

    // Some exports give 0..1 coordinates, others pixels (0..inputSize).
    final scale = maxCoord > 1.5 ? _inSize.toDouble() : 1.0;
    final dets = <Detection>[];
    for (final r in raw) {
      final left = ((r[0] - r[2] / 2) / scale).clamp(0.0, 1.0).toDouble();
      final top = ((r[1] - r[3] / 2) / scale).clamp(0.0, 1.0).toDouble();
      final right = ((r[0] + r[2] / 2) / scale).clamp(0.0, 1.0).toDouble();
      final bottom = ((r[1] + r[3] / 2) / scale).clamp(0.0, 1.0).toDouble();
      dets.add(Detection(_mapLabel(labels[r[5].toInt()]), r[4],
          Rect.fromLTRB(left, top, right, bottom)));
    }
    return _nms(dets);
  }

  List<Detection> _decodeEndToEnd(int n, double minConf) {
    var maxCoord = 0.0;
    for (var i = 0; i < n; i++) {
      maxCoord = max(maxCoord, max(_out[i * 6 + 2], _out[i * 6 + 3]));
    }
    final scale = maxCoord > 1.5 ? _inSize.toDouble() : 1.0;
    final res = <Detection>[];
    for (var i = 0; i < n; i++) {
      final o = i * 6;
      final score = _out[o + 4];
      if (score < minConf) continue;
      final cls = _out[o + 5].round();
      if (cls < 0 || cls >= labels.length) continue;
      res.add(Detection(
        _mapLabel(labels[cls]),
        score,
        Rect.fromLTRB(
          (_out[o] / scale).clamp(0.0, 1.0).toDouble(),
          (_out[o + 1] / scale).clamp(0.0, 1.0).toDouble(),
          (_out[o + 2] / scale).clamp(0.0, 1.0).toDouble(),
          (_out[o + 3] / scale).clamp(0.0, 1.0).toDouble(),
        ),
      ));
    }
    return res;
  }

  // ---------------------------------------------------------------------
  // Camera frame -> model input
  // ---------------------------------------------------------------------

  /// YUV420 -> RGB (0..1), rotated upright and resized (nearest neighbour),
  /// written in the layout the model expects.
  void _fillInput(CameraImage img, int sensorOrientation) {
    if (img.planes.length < 3) {
      throw StateError('Unsupported camera format (${img.planes.length} planes).');
    }
    final s = _inSize;
    final plane = s * s;
    final srcW = img.width, srcH = img.height;

    // Android frames arrive in sensor orientation (landscape). Rotate them
    // upright so "left / right" matches what the user sees.
    final landscape = srcW > srcH;
    final rotate90 = landscape && sensorOrientation == 90;
    final rotate270 = landscape && sensorOrientation == 270;
    final rotated = rotate90 || rotate270;
    final rw = rotated ? srcH : srcW; // upright width
    final rh = rotated ? srcW : srcH; // upright height

    final yP = img.planes[0], uP = img.planes[1], vP = img.planes[2];
    final yBytes = yP.bytes, uBytes = uP.bytes, vBytes = vP.bytes;
    final yRow = yP.bytesPerRow;
    final uRow = uP.bytesPerRow, uPix = uP.bytesPerPixel ?? 1;
    final vRow = vP.bytesPerRow, vPix = vP.bytesPerPixel ?? 1;

    for (var oy = 0; oy < s; oy++) {
      final ry = (oy * rh) ~/ s;
      for (var ox = 0; ox < s; ox++) {
        final rx = (ox * rw) ~/ s;

        int sx, sy;
        if (rotate90) {
          sx = ry;
          sy = srcH - 1 - rx;
        } else if (rotate270) {
          sx = srcW - 1 - ry;
          sy = rx;
        } else {
          sx = rx;
          sy = ry;
        }

        final yv = yBytes[sy * yRow + sx];
        final u = uBytes[(sy >> 1) * uRow + (sx >> 1) * uPix] - 128;
        final v = vBytes[(sy >> 1) * vRow + (sx >> 1) * vPix] - 128;

        final r = (yv + 1.402 * v).clamp(0.0, 255.0) / 255;
        final g = (yv - 0.344136 * u - 0.714136 * v).clamp(0.0, 255.0) / 255;
        final bl = (yv + 1.772 * u).clamp(0.0, 255.0) / 255;

        final p = oy * s + ox;
        if (_nchw) {
          _input[p] = r;
          _input[plane + p] = g;
          _input[2 * plane + p] = bl;
        } else {
          final q = p * 3;
          _input[q] = r;
          _input[q + 1] = g;
          _input[q + 2] = bl;
        }
      }
    }
  }

  // ---------------------------------------------------------------------
  // Non-maximum suppression
  // ---------------------------------------------------------------------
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
      if (keep.length >= 30) break;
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

  // ---------------------------------------------------------------------
  // Demo mode (only when the model could not be loaded)
  // ---------------------------------------------------------------------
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
