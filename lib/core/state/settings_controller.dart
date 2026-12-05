import 'package:flutter/foundation.dart';

import '../storage/app_storage.dart';

/// 设置状态：主题明暗、音质。
class SettingsController extends ChangeNotifier {
  SettingsController(this._storage);

  final AppStorage _storage;

  String _brightness = 'dark';
  int _quality = 320000;

  String get brightness => _brightness;
  int get quality => _quality;
  bool get isDark => _brightness == 'dark';

  Future<void> load() async {
    _brightness = _storage.brightness;
    _quality = _storage.quality;
    notifyListeners();
  }

  Future<void> toggleBrightness() async {
    _brightness = _brightness == 'dark' ? 'light' : 'dark';
    await _storage.setBrightness(_brightness);
    notifyListeners();
  }

  Future<void> setQuality(int v) async {
    _quality = v;
    await _storage.setQuality(v);
    notifyListeners();
  }
}
