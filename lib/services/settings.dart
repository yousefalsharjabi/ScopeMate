import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'server_url.dart' as url;

String? serverBaseOf(String raw) => url.serverBase(raw);

enum UserMode { student, resident }

class AppSettings extends ChangeNotifier {
  AppSettings._(this._p);
  final SharedPreferences _p;

  static Future<AppSettings> load() async =>
      AppSettings._(await SharedPreferences.getInstance());

  UserMode get userMode =>
      _p.getString('userMode') == 'resident' ? UserMode.resident : UserMode.student;
  /// What the user typed in Settings -> Advanced (empty = use the built-in one).
  String get aiEndpointCustom => _p.getString('aiEndpoint') ?? '';
  String get aiTokenCustom => _p.getString('aiToken') ?? '';

  /// Effective values: the user's own if set, otherwise the built-in defaults.
  String get aiEndpoint =>
      aiEndpointCustom.trim().isNotEmpty ? aiEndpointCustom : kDefaultServer;
  String get aiToken =>
      aiTokenCustom.trim().isNotEmpty ? aiTokenCustom : kDefaultAiToken;

  /// Clean server address (https://xxx.workers.dev) used for AI and the online
  /// library, or null if none was entered.
  String? get serverBase => serverBaseOf(aiEndpoint);
  bool get remindersEnabled => _p.getBool('remindersEnabled') ?? false;
  int get reminderHour => _p.getInt('reminderHour') ?? 20;
  int get reminderMinute => _p.getInt('reminderMinute') ?? 0;

  /// Auto-capture: minimum Laplacian variance considered "sharp enough".
  /// Needs calibrating per microscope/phone (see README).
  double get minSharpness => _p.getDouble('minSharpness') ?? 30;

  /// Auto-capture: how long the image must stay sharp and steady.
  double get holdSeconds => _p.getDouble('holdSeconds') ?? 1.2;

  Future<void> _set(Future<bool> write) async {
    await write;
    notifyListeners();
  }

  Future<void> setUserMode(UserMode m) => _set(_p.setString('userMode', m.name));
  Future<void> setAiEndpoint(String v) => _set(_p.setString('aiEndpoint', v.trim()));
  Future<void> setAiToken(String v) => _set(_p.setString('aiToken', v.trim()));
  Future<void> setRemindersEnabled(bool v) => _set(_p.setBool('remindersEnabled', v));
  Future<void> setReminderTime(int h, int m) async {
    await _p.setInt('reminderHour', h);
    await _set(_p.setInt('reminderMinute', m));
  }

  Future<void> setMinSharpness(double v) => _set(_p.setDouble('minSharpness', v));
  Future<void> setHoldSeconds(double v) => _set(_p.setDouble('holdSeconds', v));
}
