import 'dart:async';

/// Entrée de cache avec expiration
class CacheEntry<T> {
  final T data;
  final DateTime timestamp;
  final Duration ttl;

  CacheEntry(this.data, this.timestamp, this.ttl);

  bool get isExpired => DateTime.now().difference(timestamp) > ttl;

  T get value => data;
}

/// Service de cache simple pour les données fréquemment utilisées
class CacheService {
  static final CacheService _instance = CacheService._internal();
  factory CacheService() => _instance;
  CacheService._internal();

  final Map<String, CacheEntry<dynamic>> _cache = {};
  final Map<String, StreamController<dynamic>> _streamControllers = {};

  /// Stocke une valeur dans le cache avec une durée de vie
  void set<T>(String key, T value, {Duration ttl = const Duration(minutes: 5)}) {
    _cache[key] = CacheEntry<T>(value, DateTime.now(), ttl);

    // Notifier les listeners si il y en a
    if (_streamControllers.containsKey(key)) {
      _streamControllers[key]!.add(value);
    }
  }

  /// Récupère une valeur du cache si elle existe et n'est pas expirée
  T? get<T>(String key) {
    final entry = _cache[key];
    if (entry == null || entry.isExpired) {
      _cache.remove(key); // Nettoyer l'entrée expirée
      return null;
    }
    return entry.value as T;
  }

  /// Vérifie si une clé existe dans le cache et n'est pas expirée
  bool has(String key) {
    final entry = _cache[key];
    return entry != null && !entry.isExpired;
  }

  /// Supprime une entrée du cache
  void remove(String key) {
    _cache.remove(key);
    _streamControllers.remove(key);
  }

  /// Vide tout le cache
  void clear() {
    _cache.clear();
    for (final controller in _streamControllers.values) {
      controller.close();
    }
    _streamControllers.clear();
  }

  /// Obtient un Stream pour une clé (pour les données temps réel)
  Stream<T?> watch<T>(String key) {
    if (!_streamControllers.containsKey(key)) {
      _streamControllers[key] = StreamController<T?>.broadcast();
    }

    // Émettre la valeur actuelle si elle existe
    final currentValue = get<T>(key);
    if (currentValue != null) {
      Future.microtask(() => _streamControllers[key]!.add(currentValue));
    }

    return _streamControllers[key]!.stream as Stream<T?>;
  }

  /// Invalide toutes les entrées expirées
  void cleanExpired() {
    final expiredKeys = _cache.entries
        .where((entry) => entry.value.isExpired)
        .map((entry) => entry.key)
        .toList();

    for (final key in expiredKeys) {
      _cache.remove(key);
    }
  }

  /// Statistiques du cache (pour debug)
  Map<String, dynamic> get stats {
    final totalEntries = _cache.length;
    final expiredEntries = _cache.values.where((entry) => entry.isExpired).length;
    final activeEntries = totalEntries - expiredEntries;

    return {
      'total_entries': totalEntries,
      'active_entries': activeEntries,
      'expired_entries': expiredEntries,
      'stream_listeners': _streamControllers.length,
    };
  }
}
