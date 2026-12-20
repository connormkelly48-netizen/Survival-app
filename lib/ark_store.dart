import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ArkStore extends ChangeNotifier {
  ArkStore(this._prefs);
  final SharedPreferences _prefs;
  static const key = 'ark_data_v1';
  List<Map<String, dynamic>> notes = [];
  List<Map<String, dynamic>> tasks = [];
  List<Map<String, dynamic>> supplies = [];
  List<Map<String, dynamic>> events = [];
  Map<String, String> profile = {'name': '', 'contact': '', 'medical': ''};
  bool lowPower = false;
  String get nextId => DateTime.now().microsecondsSinceEpoch.toString();
  int get completedTasks => tasks.where((e) => e['done'] == true).length;

  static Future<ArkStore> open() async {
    final store = ArkStore(await SharedPreferences.getInstance());
    final raw = store._prefs.getString(key);
    if (raw != null) store.restore(raw);
    return store;
  }

  Map<String, dynamic> get data => {
    'version': 2, 'notes': notes, 'tasks': tasks, 'supplies': supplies, 'events': events,
    'profile': profile, 'lowPower': lowPower,
  };
  String export() => const JsonEncoder.withIndent('  ').convert(data);
  Future<void> save() async {
    final ok = await _prefs.setString(key, export());
    if (!ok) throw StateError('Unable to write the local database.');
    notifyListeners();
  }

  // Validate the entire backup before modifying any current data.
  void restore(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map || (decoded['version'] != 1 && decoded['version'] != 2)) {
      throw const FormatException('Unsupported ARK backup.');
    }
    List<Map<String, dynamic>> records(String name, Map<String, Type> fields) {
      final value = decoded[name];
      if (value is! List) throw FormatException('Invalid $name data.');
      final result = <Map<String, dynamic>>[];
      final ids = <String>{};
      for (final item in value) {
        if (item is! Map || item['id'] is! String || !ids.add(item['id'] as String)) {
          throw FormatException('Invalid $name record.');
        }
        for (final e in fields.entries) {
          final v = item[e.key];
          final valid = e.value == String ? v is String : e.value == bool ? v is bool : e.value == num && v is num && v.isFinite && v >= 0;
          if (!valid) throw FormatException('Invalid ${e.key}.');
        }
        result.add(Map<String, dynamic>.from(item));
      }
      return result;
    }
    final n = records('notes', {'title': String, 'body': String});
    final t = records('tasks', {'title': String, 'done': bool});
    final s = records('supplies', {'name': String, 'quantity': num, 'unit': String, 'expiry': String});
    final e = decoded['version'] == 1 ? <Map<String, dynamic>>[] : records('events', {'title': String, 'start': String, 'note': String});
    for (final event in e) {
      final date = DateTime.tryParse(event['start'] as String);
      if (date == null || date.isUtc || date.year < 1900 || date.year > 2200) {
        throw const FormatException('Invalid event date.');
      }
    }
    final p = decoded['profile'];
    if (p is! Map || ['name','contact','medical'].any((k) => p[k] is! String) || decoded['lowPower'] is! bool) {
      throw const FormatException('Invalid profile or settings.');
    }
    notes = n; tasks = t; supplies = s; events = e;
    profile = {for (final k in ['name','contact','medical']) k: p[k] as String};
    lowPower = decoded['lowPower'] as bool;
  }

  Future<void> import(String raw) async {
    final previous = export();
    restore(raw);
    try { await save(); } catch (_) { restore(previous); rethrow; }
  }
}
