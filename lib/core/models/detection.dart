import 'dart:ui';

enum Direction { left, ahead, right }

class Detection {
  final String label;
  final double confidence;

  /// Normalized (0..1) box in the upright camera image.
  final Rect box;

  const Detection(this.label, this.confidence, this.box);

  /// Things worth a spoken warning (custom classes + COCO vehicles).
  static const hazardLabels = {
    'stairs',
    'pole',
    'vehicle',
    'car',
    'bus',
    'truck',
    'motorcycle',
    'bicycle',
    'train',
    'fire hydrant',
  };

  bool get isHazard => hazardLabels.contains(label);

  Direction get direction {
    final cx = box.center.dx;
    if (cx < 0.35) return Direction.left;
    if (cx > 0.65) return Direction.right;
    return Direction.ahead;
  }

  String get directionText => switch (direction) {
    Direction.left => 'on your left',
    Direction.right => 'on your right',
    Direction.ahead => 'ahead',
  };

  /// Rough proximity guess from box height only. Not a real distance.
  String get proximity {
    final h = box.height;
    if (h > 0.6) return 'very close';
    if (h > 0.3) return 'close';
    return 'ahead';
  }

  double get area => box.width * box.height;
}