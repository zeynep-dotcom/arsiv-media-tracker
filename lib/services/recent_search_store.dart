import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arsiv_app/core/text_normalizer.dart';

/// Son aramalar (Abdulkadir): en fazla 10 arama telefonda
/// (shared_preferences) saklanır. Aynı arama tekrar yapılınca listenin
/// başına çıkar; "SEFİLLER" ile "sefiller" Ahmet'in normalize fonksiyonuyla
/// aynı arama sayılır.
class RecentSearchStore extends ChangeNotifier {
  RecentSearchStore._();
  static final instance = RecentSearchStore._();

  static const maxItems = 10;
  static const _key = 'recent_searches';

  List<String> _items = const [];
  bool _loaded = false;

  /// En yeni arama başta.
  List<String> get items => List.unmodifiable(_items);

  /// Kayıtlı aramaları telefondan okur (bir kez).
  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _items = prefs.getStringList(_key) ?? const [];
    _loaded = true;
    notifyListeners();
  }

  /// Aramayı listenin başına ekler; 2 harften kısa aramaları kaydetmez.
  Future<void> add(String query) async {
    final q = query.trim();
    final key = normalize(q);
    if (key.length < 2) return;
    await load();
    _items = [
      q,
      ..._items.where((e) => normalize(e) != key),
    ].take(maxItems).toList();
    await _save();
  }

  Future<void> remove(String query) async {
    await load();
    final key = normalize(query);
    _items = _items.where((e) => normalize(e) != key).toList();
    await _save();
  }

  Future<void> clear() async {
    _items = const [];
    _loaded = true;
    await _save();
  }

  Future<void> _save() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, _items);
  }

  /// Testlerde her testten önce sıfırlamak için.
  @visibleForTesting
  void resetForTest() {
    _items = const [];
    _loaded = false;
  }
}