import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppearanceController extends ChangeNotifier {
  AppearanceController(this._mode);

  static const _key = 'appearance_mode';
  final _preferences = SharedPreferencesAsync();
  ThemeMode _mode;
  Future<void> _pending = Future<void>.value();

  ThemeMode get mode => _mode;

  static Future<ThemeMode> savedMode() async {
    try {
      return switch (await SharedPreferencesAsync().getString(_key)) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
    } catch (_) {
      return ThemeMode.light;
    }
  }

  Future<bool> setMode(ThemeMode mode) async {
    if (mode != _mode) {
      _mode = mode;
      notifyListeners();
    }
    // Keep rapid changes in selection order even when writes take different
    // amounts of time. A failed write must not block the next choice.
    final saved = _pending.then((_) => _preferences.setString(_key, mode.name));
    _pending = saved.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    try {
      await saved;
      return true;
    } catch (_) {
      return false;
    }
  }
}
