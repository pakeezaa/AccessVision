import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/detection.dart';

/// Runs the YOLO TFLite model on camera frames, on a BACKGROUND isolate.
///
/// Everything heavy (YUV -> RGB, resizing, the model, decoding, NMS) happens
/// off the UI thread, so the camera preview, the buttons and the microphone
/// stay responsive while detection runs.
///
/// Works with the layouts Ultralytics exports produce:
///  * input  [1, 3, H, W] (channels first)  or  [1, H, W, 3] (channels last)
///  * output [1, 4+classes, N]  or  [1, N, 4+classes]   (YOLOv8 / YOLO11 style)
///  * output [1, N, 6]  = x1, y1, x2, y2, score, class   (NMS-free / end-to-end)
class DetectorService {
  static const String _modelPath = 'assets/models/yolov10n.tflite';
  static const String _labelsPath = 'assets/models/labels.txt';

  Isolate? _isolate;
  ReceivePort? _recv;
  SendPort? _toWorker;
  final Map<int, Completer<List<Detection>>> _waiting = {};
  int _nextId = 0;

  List<String> labels = [];

  /// Why the model could not be loaded (null when it loaded fine).
  String? loadError;

  bool _loadAttempted = false;
  bool _ready = false;

  bool get hasModel => _ready;

  Future<void> load() async {
    if (_loadAttempted) return; // load once, even if the screen re-initialises
    _loadAttempted = true;
    try {
      final data = await rootBundle.load(_modelPath);
      final modelBytes =
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

      // Strip a UTF-8 BOM (U+FEFF) if the file has one, so "person" matches.
      final raw = await rootBundle.loadString(_labelsPath);
      labels = raw
          .replaceAll('\u{FEFF}', '')
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final recv = ReceivePort();
      _recv = recv;
      final first = Completer<Map<dynamic, dynamic>>();
      recv.listen((dynamic msg) {
        if (!first.isCompleted) {
          first.complete(msg as Map<dynamic, dynamic>);
        } else {
          _onReply(msg as List<dynamic>);
        }
      });

      _isolate = await Isolate.spawn(
        _workerMain,
        _InitMessage(
          recv.sendPort,
          TransferableTypedData.fromList([modelBytes]),
          labels,
        ),
      );

      final r = await first.future.timeout(const Duration(seconds: 25));
      if (r['ok'] == true) {
        _toWorker = r['port'] as SendPort;
        _ready = true;
        loadError = null;
        debugPrint('MODEL loaded. ${r['info']}');
      } else {
        loadError = '${r['error']}';
        debugPrint('MODEL load failed (demo mode): $loadError');
        _killWorker();
      }
    } catch (e) {
      loadError = '$e';
      debugPrint('MODEL load failed (demo mode): $e');
      _killWorker();
    }
  }

  void _killWorker() {
    _ready = false;
    _toWorker = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _recv?.close();
    _recv = null;
  }

  void dispose() {
    for (final c in _waiting.values) {
      if (!c.isCompleted) c.complete(const []);
    }
    _waiting.clear();
    _killWorker();
  }

  void _onReply(List<dynamic> msg) {
    final id = msg[0] as int;
    final c = _waiting.remove(id);
    if (c == null || c.isCompleted) return;
    final err = msg[1];
    if (err != null) {
      c.completeError(StateError('$err'));
      return;
    }
    final list = msg[2] as List<dynamic>;
    c.complete([
      for (final d in list)
        Detection(
          (d as List<dynamic>)[0] as String,
          d[1] as double,
          Rect.fromLTRB(
              d[2] as double, d[3] as double, d[4] as double, d[5] as double),
        ),
    ]);
  }

  /// Sends one camera frame to the worker. Returns quickly on the UI thread;
  /// the result arrives when the worker is done.
  Future<List<Detection>> detect(
      CameraImage img,
      int sensorOrientation, {
        double minConf = 0.3,
      }) {
    final port = _toWorker;
    if (!_ready || port == null) return Future.value(_demo());
    if (img.planes.length < 3) {
      throw StateError('Unsupported camera format (${img.planes.length} planes).');
    }
    final y = img.planes[0], u = img.planes[1], v = img.planes[2];
    final id = _nextId++;
    final c = Completer<List<Detection>>();
    _waiting[id] = c;
    port.send(<dynamic>[
      id,
      img.width,
      img.height,
      sensorOrientation,
      minConf,
      TransferableTypedData.fromList([y.bytes]),
      TransferableTypedData.fromList([u.bytes]),
      TransferableTypedData.fromList([v.bytes]),
      y.bytesPerRow,
      u.bytesPerRow,
      u.bytesPerPixel ?? 1,
      v.bytesPerRow,
      v.bytesPerPixel ?? 1,
    ]);
    return c.future.timeout(const Duration(seconds: 6), onTimeout: () {
      _waiting.remove(id);
      return const <Detection>[];
    });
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

// =========================================================================
// Background isolate
// =========================================================================

class _InitMessage {
  final SendPort reply;
  final TransferableTypedData model;
  final List<String> labels;
  _InitMessage(this.reply, this.model, this.labels);
}

void _workerMain(_InitMessage init) {
  final port = ReceivePort();
  late final _Engine engine;
  try {
    engine = _Engine(init.model.materialize().asUint8List(), init.labels);
    init.reply.send(<String, dynamic>{
      'ok': true,
      'port': port.sendPort,
      'info': engine.info,
    });
  } catch (e) {
    init.reply.send(<String, dynamic>{'ok': false, 'error': '$e'});
    return;
  }

  port.listen((dynamic raw) {
    final m = raw as List<dynamic>;
    final id = m[0] as int;
    try {
      final dets = engine.run(
        srcW: m[1] as int,
        srcH: m[2] as int,
        sensor: m[3] as int,
        minConf: m[4] as double,
        yB: (m[5] as TransferableTypedData).materialize().asUint8List(),
        uB: (m[6] as TransferableTypedData).materialize().asUint8List(),
        vB: (m[7] as TransferableTypedData).materialize().asUint8List(),
        yRow: m[8] as int,
        uRow: m[9] as int,
        uPix: m[10] as int,
        vRow: m[11] as int,
        vPix: m[12] as int,
      );
      init.reply.send(<dynamic>[id, null, dets]);
    } catch (e) {
      init.reply.send(<dynamic>[id, '$e', const <dynamic>[]]);
    }
  });
}

class _Box {
  final String label;
  final double conf, l, t, r, b;
  _Box(this.label, this.conf, this.l, this.t, this.r, this.b);
}

class _Engine {
  final Uint8List _modelBytes; // keep alive while the interpreter uses it
  final List<String> labels;
  late final Interpreter _interpreter;
  late final bool _nchw;
  late final int _inSize;
  late final Float32List _input;
  late final Uint8List _inputBytes;
  late final List<int> _outShape;
  Float32List _out = Float32List(0);
  late final String info;

  // 0..255 -> 0..1
  static final Float32List _lut = () {
    final l = Float32List(256);
    for (var i = 0; i < 256; i++) {
      l[i] = i / 255;
    }
    return l;
  }();

  _Engine(this._modelBytes, this.labels) {
    _interpreter = Interpreter.fromBuffer(
      _modelBytes,
      options: InterpreterOptions()..threads = 4,
    );
    final inT = _interpreter.getInputTensor(0);
    final inShape = inT.shape;
    if (inShape.length != 4) {
      throw StateError('Unexpected model input shape $inShape');
    }
    if (inT.type != TensorType.float32) {
      throw StateError('Model input is ${inT.type}, expected float32. '
          'Re-export the model without int8 quantization.');
    }
    _nchw = inShape[1] == 3 && inShape[3] != 3;
    _inSize = _nchw ? inShape[2] : inShape[1];
    _input = Float32List(_inSize * _inSize * 3);
    _inputBytes = _input.buffer.asUint8List();
    _outShape = _interpreter.getOutputTensor(0).shape;
    _out = Float32List(_outShape.fold<int>(1, (a, b) => a * b));
    info = 'input=$inShape ${inT.type} (${_nchw ? "NCHW" : "NHWC"}) '
        'output=$_outShape labels=${labels.length}';
  }

  List<List<dynamic>> run({
    required int srcW,
    required int srcH,
    required int sensor,
    required double minConf,
    required Uint8List yB,
    required Uint8List uB,
    required Uint8List vB,
    required int yRow,
    required int uRow,
    required int uPix,
    required int vRow,
    required int vPix,
  }) {
    _fill(srcW, srcH, sensor, yB, uB, vB, yRow, uRow, uPix, vRow, vPix);

    _interpreter.runInference([_inputBytes]);
    final bytes = _interpreter.getOutputTensor(0).data;
    final floats = _asFloats(bytes);
    if (_out.length != floats.length) _out = Float32List(floats.length);
    _out.setRange(0, floats.length, floats);

    final boxes = _decode(minConf);
    return [
      for (final b in boxes) <dynamic>[b.label, b.conf, b.l, b.t, b.r, b.b],
    ];
  }

  Float32List _asFloats(Uint8List b) {
    if (b.offsetInBytes % 4 == 0) {
      return b.buffer.asFloat32List(b.offsetInBytes, b.lengthInBytes ~/ 4);
    }
    return Uint8List.fromList(b).buffer.asFloat32List();
  }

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

  // ---- camera frame -> model input ----------------------------------------
  /// YUV420 -> RGB (0..1), rotated upright and resized (nearest neighbour),
  /// written in the layout the model expects. Integer maths + lookup table.
  void _fill(int srcW, int srcH, int sensor, Uint8List yB, Uint8List uB,
      Uint8List vB, int yRow, int uRow, int uPix, int vRow, int vPix) {
    final s = _inSize;
    final plane = s * s;

    final landscape = srcW > srcH;
    final rotate90 = landscape && sensor == 90;
    final rotate270 = landscape && sensor == 270;
    final rotated = rotate90 || rotate270;
    final rw = rotated ? srcH : srcW; // upright width
    final rh = rotated ? srcW : srcH; // upright height

    final rxMap = Int32List(s);
    for (var ox = 0; ox < s; ox++) {
      rxMap[ox] = (ox * rw) ~/ s;
    }

    final lut = _lut;
    final input = _input;
    final nchw = _nchw;

    for (var oy = 0; oy < s; oy++) {
      final ry = (oy * rh) ~/ s;
      final rowBase = oy * s;
      for (var ox = 0; ox < s; ox++) {
        final rx = rxMap[ox];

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

        final yv = yB[sy * yRow + sx];
        final u = uB[(sy >> 1) * uRow + (sx >> 1) * uPix] - 128;
        final v = vB[(sy >> 1) * vRow + (sx >> 1) * vPix] - 128;

        var r = yv + ((1436 * v) >> 10);
        var g = yv - ((352 * u + 731 * v) >> 10);
        var b = yv + ((1815 * u) >> 10);
        r = r < 0 ? 0 : (r > 255 ? 255 : r);
        g = g < 0 ? 0 : (g > 255 ? 255 : g);
        b = b < 0 ? 0 : (b > 255 ? 255 : b);

        final p = rowBase + ox;
        if (nchw) {
          input[p] = lut[r];
          input[plane + p] = lut[g];
          input[2 * plane + p] = lut[b];
        } else {
          final q = p * 3;
          input[q] = lut[r];
          input[q + 1] = lut[g];
          input[q + 2] = lut[b];
        }
      }
    }
  }

  // ---- output decoding ----------------------------------------------------
  List<_Box> _decode(double minConf) {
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
      if (channelsFirst) {
        for (var c = 0; c < nc; c++) {
          final sc = _out[(4 + c) * n + i];
          if (sc > best) {
            best = sc;
            cls = c;
          }
        }
      } else {
        final base = i * ch + 4;
        for (var c = 0; c < nc; c++) {
          final sc = _out[base + c];
          if (sc > best) {
            best = sc;
            cls = c;
          }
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
    final dets = <_Box>[];
    for (final r in raw) {
      dets.add(_Box(
        _mapLabel(labels[r[5].toInt()]),
        r[4],
        ((r[0] - r[2] / 2) / scale).clamp(0.0, 1.0).toDouble(),
        ((r[1] - r[3] / 2) / scale).clamp(0.0, 1.0).toDouble(),
        ((r[0] + r[2] / 2) / scale).clamp(0.0, 1.0).toDouble(),
        ((r[1] + r[3] / 2) / scale).clamp(0.0, 1.0).toDouble(),
      ));
    }
    return _nms(dets);
  }

  List<_Box> _decodeEndToEnd(int n, double minConf) {
    var maxCoord = 0.0;
    for (var i = 0; i < n; i++) {
      maxCoord = max(maxCoord, max(_out[i * 6 + 2], _out[i * 6 + 3]));
    }
    final scale = maxCoord > 1.5 ? _inSize.toDouble() : 1.0;
    final res = <_Box>[];
    for (var i = 0; i < n; i++) {
      final o = i * 6;
      final score = _out[o + 4];
      if (score < minConf) continue;
      final cls = _out[o + 5].round();
      if (cls < 0 || cls >= labels.length) continue;
      res.add(_Box(
        _mapLabel(labels[cls]),
        score,
        (_out[o] / scale).clamp(0.0, 1.0).toDouble(),
        (_out[o + 1] / scale).clamp(0.0, 1.0).toDouble(),
        (_out[o + 2] / scale).clamp(0.0, 1.0).toDouble(),
        (_out[o + 3] / scale).clamp(0.0, 1.0).toDouble(),
      ));
    }
    return res;
  }

  // ---- non-maximum suppression -------------------------------------------
  List<_Box> _nms(List<_Box> dets, {double iouThr = 0.45}) {
    dets.sort((a, b) => b.conf.compareTo(a.conf));
    final keep = <_Box>[];
    for (final d in dets) {
      var ok = true;
      for (final k in keep) {
        if (k.label == d.label && _iou(k, d) > iouThr) {
          ok = false;
          break;
        }
      }
      if (ok) keep.add(d);
      if (keep.length >= 30) break;
    }
    return keep;
  }

  double _iou(_Box a, _Box b) {
    final iw = min(a.r, b.r) - max(a.l, b.l);
    final ih = min(a.b, b.b) - max(a.t, b.t);
    if (iw <= 0 || ih <= 0) return 0;
    final inter = iw * ih;
    final union =
        (a.r - a.l) * (a.b - a.t) + (b.r - b.l) * (b.b - b.t) - inter;
    return union <= 0 ? 0 : inter / union;
  }
}
