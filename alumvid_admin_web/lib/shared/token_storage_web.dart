import 'package:web/web.dart' as web;
import 'package:shared_preferences/shared_preferences.dart';

class TokenStorage {
  static Future<String?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
    return web.window.sessionStorage.getItem(key);
  }

  static Future<void> write(String key, String value) async {
    web.window.sessionStorage.setItem(key, value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  static Future<void> delete(String key) async {
    web.window.sessionStorage.removeItem(key);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
