import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService extends ChangeNotifier {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  late SharedPreferences _p;

  double speechRate = 0.5;
  double volume = 1.0;
  double confidence = 0.5;
  bool haptics = true;
  bool voiceCommands = true;
  bool saveHistory = true;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    speechRate = _p.getDouble('rate') ?? 0.5;
    volume = _p.getDouble('volume') ?? 1.0;
    confidence = _p.getDouble('conf') ?? 0.5;
    haptics = _p.getBool('haptics') ?? true;
    voiceCommands = _p.getBool('voice') ?? true;
    saveHistory = _p.getBool('history') ?? true;
  }

  void setSpeechRate(double v) {
    speechRate = v;
    _p.setDouble('rate', v);
    notifyListeners();
  }

  void setVolume(double v) {
    volume = v;
    _p.setDouble('volume', v);
    notifyListeners();
  }

  void setConfidence(double v) {
    confidence = v;
    _p.setDouble('conf', v);
    notifyListeners();
  }

  void setHaptics(bool v) {
    haptics = v;
    _p.setBool('haptics', v);
    notifyListeners();
  }

  void setVoiceCommands(bool v) {
    voiceCommands = v;
    _p.setBool('voice', v);
    notifyListeners();
  }

  void setSaveHistory(bool v) {
    saveHistory = v;
    _p.setBool('history', v);
    notifyListeners();
  }
}