import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_service.dart';
import 'settings_service.dart';

class HistoryItem {
  final String type; // 'scene' | 'ocr' | 'alert'
  final String text;
  final DateTime time;
  String? cloudId;
  HistoryItem(this.type, this.text, this.time, {this.cloudId});

  Map<String, dynamic> toJson() =>
      {'t': type, 'x': text, 'd': time.toIso8601String(), 'c': cloudId};

  factory HistoryItem.fromJson(Map<String, dynamic> j) =>
      HistoryItem(j['t'], j['x'], DateTime.parse(j['d']), cloudId: j['c']);
}

class HistoryService extends ChangeNotifier {
  HistoryService._();
  static final HistoryService instance = HistoryService._();
  static const _key = 'history_v1';
  static const _max = 100;

  late SharedPreferences _p;
  List<HistoryItem> items = [];

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final raw = _p.getString(_key);
    if (raw != null) {
      try {
        items = (jsonDecode(raw) as List)
            .map((e) => HistoryItem.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        items = [];
      }
    }
  }

  Future<void> _save() =>
      _p.setString(_key, jsonEncode(items.map((e) => e.toJson()).toList()));

  Future<void> add(String type, String text) async {
    if (!SettingsService.instance.saveHistory) return;
    final item = HistoryItem(type, text, DateTime.now());

    // Assigns item.cloudId right away and queues the upload (works offline).
    CloudService.instance.addHistory(item);

    items.insert(0, item);
    if (items.length > _max) items = items.sublist(0, _max);
    await _save();
    notifyListeners();
  }

  Future<void> remove(HistoryItem item) async {
    items.remove(item);
    await _save();
    notifyListeners();
    CloudService.instance.deleteHistory(item.cloudId);
  }

  Future<void> clear() async {
    items = [];
    await _save();
    notifyListeners();
    CloudService.instance.clearHistory();
  }

  /// Local only (used on sign-out so the next user doesn't see it).
  Future<void> clearLocal() async {
    items = [];
    await _save();
    notifyListeners();
  }

  /// Queue uploads for anything saved while signed out, then pull the
  /// cloud copy. If the cloud is unreachable the local list is kept.
  Future<void> syncFromCloud() async {
    var changed = false;
    for (final it in items) {
      if (it.cloudId == null) {
        CloudService.instance.addHistory(it);
        if (it.cloudId != null) changed = true;
      }
    }
    if (changed) await _save();

    final cloud = await CloudService.instance.fetchHistory();
    if (cloud == null) return;
    items = cloud;
    await _save();
    notifyListeners();
  }
}