import '../models/detection.dart';

class AnnouncementEngine {
  /// Frames an object must persist in (out of recent ones) before speaking.
  static const int _stableFrames = 3;
  static const Duration _hazardCooldown = Duration(seconds: 4);
  static const Duration _normalCooldown = Duration(seconds: 10);

  final Map<String, int> _stable = {};
  final Map<String, DateTime> _lastSpoken = {};

  /// True when the last message returned contained a hazard.
  bool lastWasHazard = false;

  void reset() {
    _stable.clear();
    _lastSpoken.clear();
  }

  /// Returns a message to speak, or null if nothing new should be said.
  String? process(List<Detection> dets, {required double threshold}) {
    final now = DateTime.now();

    // 1. Confidence filter (hazards get a slightly lower bar: recall first).
    final valid = dets
        .where((d) => d.confidence >= (d.isHazard ? threshold - 0.1 : threshold))
        .toList();

    // 2. Stability filter.
    final current = <String, Detection>{};
    for (final d in valid) {
      final key = '${d.label}|${d.direction.name}';
      final prev = current[key];
      if (prev == null || d.area > prev.area) current[key] = d;
    }
    for (final k in current.keys) {
      _stable[k] = ((_stable[k] ?? 0) + 1).clamp(0, 10);
    }
    for (final k in _stable.keys.toList()) {
      if (!current.containsKey(k)) {
        final v = _stable[k]! - 1;
        if (v <= 0) {
          _stable.remove(k);
        } else {
          _stable[k] = v;
        }
      }
    }

    // 3. Cooldown filter.
    final candidates = <Detection>[];
    current.forEach((k, d) {
      if ((_stable[k] ?? 0) < _stableFrames) return;
      final last = _lastSpoken[k];
      final cd = d.isHazard ? _hazardCooldown : _normalCooldown;
      if (last == null || now.difference(last) > cd) candidates.add(d);
    });
    if (candidates.isEmpty) return null;

    // 4. Hazard-first, then biggest (closest) first. Max two per message.
    candidates.sort((a, b) {
      if (a.isHazard != b.isHazard) return a.isHazard ? -1 : 1;
      return b.area.compareTo(a.area);
    });
    final chosen = candidates.take(2).toList();
    for (final d in chosen) {
      _lastSpoken['${d.label}|${d.direction.name}'] = now;
    }
    lastWasHazard = chosen.any((d) => d.isHazard);

    final parts = chosen.map(_phrase).toList();
    return parts.join('. ');
  }

  String _phrase(Detection d) {
    final name = _name(d.label);
    if (d.isHazard) {
      final where = d.direction == Direction.ahead
          ? d.proximity == 'ahead'
          ? 'ahead'
          : '${d.proximity} ahead'
          : d.directionText;
      return 'Warning, $name $where';
    }
    return '${_cap(name)} ${d.directionText}';
  }

  /// One-tap description of everything currently visible.
  String describe(List<Detection> dets, {required double threshold}) {
    final valid = dets
        .where((d) => d.confidence >= (d.isHazard ? threshold - 0.1 : threshold))
        .toList();
    if (valid.isEmpty) {
      return 'I cannot see any known objects right now. '
          'Move the phone slowly to scan around.';
    }
    valid.sort((a, b) {
      if (a.isHazard != b.isHazard) return a.isHazard ? -1 : 1;
      return b.area.compareTo(a.area);
    });

    final groups = <String, int>{};
    final order = <String, Detection>{};
    for (final d in valid) {
      final k = '${d.label}|${d.direction.name}';
      groups[k] = (groups[k] ?? 0) + 1;
      order.putIfAbsent(k, () => d);
    }

    final phrases = <String>[];
    groups.forEach((k, n) {
      final d = order[k]!;
      final noun = n == 1 ? 'a ${_name(d.label)}' : '$n ${_plural(d.label)}';
      phrases.add('$noun ${d.directionText}');
    });

    final hazard = valid.any((d) => d.isHazard) ? 'Caution. ' : '';
    return '$hazard I can see ${phrases.take(6).join(', ')}. '
        'Distances are approximate.'
        .trim();
  }

  String _name(String l) => l == 'person' ? 'person' : l;

  String _plural(String l) {
    switch (l) {
      case 'person':
        return 'people';
      case 'knife':
        return 'knives';
      case 'sheep':
        return 'sheep';
      default:
        if (l.endsWith('s') || l.endsWith('x') || l.endsWith('ch') || l.endsWith('sh')) {
          return '${l}es';
        }
        return '${l}s';
    }
  }

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}