import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Daily exchange rates (units of each currency per 1 USD), cached on the phone.
/// Rates By Exchange Rate API - https://www.exchangerate-api.com
class Rates {
  static Map<String, double> perUsd = {};
  static DateTime? updated;
  static const _k = 'sabaar_rates_v1';

  static Future<void> loadCached() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      perUsd = (j['r'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toDouble()));
      updated = DateTime.fromMillisecondsSinceEpoch(j['t'] as int);
    } catch (_) {}
  }

  /// Returns true when new rates were downloaded. Safe to call often: it only
  /// goes online when the saved rates are older than 12 hours.
  static Future<bool> refresh({bool force = false}) async {
    final u = updated;
    if (!force && u != null && DateTime.now().difference(u).inHours < 12 && perUsd.isNotEmpty) return false;
    try {
      final res = await http.get(Uri.parse('https://open.er-api.com/v6/latest/USD')).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return false;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      if (j['result'] != 'success') return false;
      final r = (j['rates'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toDouble()));
      if (r.isEmpty) return false;
      perUsd = r;
      updated = DateTime.now();
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode({'r': r, 't': updated!.millisecondsSinceEpoch}));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// null when a rate is not known yet (first launch while offline).
  static double? convert(double amount, String from, String to) {
    if (from == to) return amount;
    final a = perUsd[from], b = perUsd[to];
    if (a == null || b == null || a == 0) return null;
    return amount / a * b;
  }
}
