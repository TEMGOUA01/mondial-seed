import 'dart:async';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/foundation.dart';

/// Provider pour le repository (injecté via Provider pattern)
class DashboardRepositoryProvider {
  static DashboardLocalRepository? _instance;

  static DashboardLocalRepository get instance {
    _instance ??= DashboardLocalRepository();
    return _instance!;
  }

  // Méthode pour injecter une instance depuis Provider si nécessaire
  static void setInstance(DashboardLocalRepository repository) {
    _instance = repository;
  }
}

/// Repository local pour les données du dashboard
///
/// ARCHITECTURE OFFLINE-FIRST:
/// ========================
/// Hive est la SEULE source de vérité pour l'écran d'accueil.
/// Les données persistent offline/online/redémarrage.
///
/// WORKFLOW:
/// 1. Dashboard lit UNIQUEMENT depuis Hive
/// 2. Services calculent et sauvegardent automatiquement dans ce repository
/// 3. Firestore ne sert qu'à la synchronisation (mise à jour des données sources)
///
/// DONNÉES STOCKÉES:
/// - Ventes du jour (calculées depuis HybridSaleService)
/// - Valeur totale du stock (calculée depuis ProductService)
/// - Nombre d'alertes stock (calculé depuis ProductService)
/// - Timestamp de dernière synchronisation
///
/// Thread-safe et optimisé pour les performances UI.
class DashboardLocalRepository {
  static const String _boxName =
      'dashboard_box'; // ✅ Même nom que dans main.dart

  late final Box<dynamic> _dashboardBox;

  static const bool _verboseLogs = false;

  /// Constructeur par défaut pour le singleton - gère lui-même l'ouverture de la box
  DashboardLocalRepository() {
    // La box sera ouverte lors du premier accès via _ensureBoxInitialized()
    if (_verboseLogs) {
      debugPrint(
        '✅ DashboardLocalRepository: Créé (box sera ouverte à la demande)',
      );
    }
  }

  /// Constructeur qui reçoit la box déjà ouverte (pour injection de dépendance)
  DashboardLocalRepository.withBox(Box<dynamic> dashboardBox) {
    _dashboardBox = dashboardBox;
    if (_verboseLogs) {
      debugPrint('✅ DashboardLocalRepository: Initialisé avec box externe');
    }
  }

  /// Convertit de manière sûre une valeur Hive vers une Map de String vers dynamic
  /// Évite les crashes de cast quand les données sont corrompues ou de type différent
  Map<String, dynamic> _safeMapConversion(dynamic value) {
    try {
      if (value == null) {
        if (_verboseLogs) {
          debugPrint(
            '⚠️ DashboardLocalRepository: Valeur null reçue, retour Map vide',
          );
        }
        return {};
      }

      if (value is Map<String, dynamic>) {
        return value;
      }

      if (value is Map) {
        // Conversion sûre depuis Map<dynamic, dynamic> vers Map<String, dynamic>
        return Map<String, dynamic>.fromEntries(
          value.entries.map(
            (entry) => MapEntry(
              entry.key.toString(), // Convertir la clé en String
              entry.value, // Garder la valeur telle quelle
            ),
          ),
        );
      }

      if (_verboseLogs) {
        debugPrint(
          '⚠️ DashboardLocalRepository: Type inattendu ${value.runtimeType}, retour Map vide',
        );
      }
      return {};
    } catch (e) {
      debugPrint('❌ DashboardLocalRepository: Erreur conversion Map: $e');
      return {};
    }
  }

  /// Clés pour les données stockées dans Hive
  static String _todaySalesKey(String storeId) => 'today_sales_${storeId.trim()}';
  static String _stockValueKey(String storeId) => 'stock_value_${storeId.trim()}';
  static String _criticalProductsKey(String storeId) =>
      'critical_products_${storeId.trim()}';
  static String _lastSyncKey(String storeId) => 'last_sync_${storeId.trim()}';

  double _readDoubleWithFallback({
    required String primaryStoreId,
    String? fallbackStoreId,
    required double Function(String storeId) reader,
  }) {
    final primary = reader(primaryStoreId);
    if (primary != 0.0) return primary;
    final fb = (fallbackStoreId ?? '').trim();
    if (fb.isEmpty || fb == primaryStoreId) return primary;
    final fallback = reader(fb);
    return fallback != 0.0 ? fallback : primary;
  }

  int _readIntWithFallback({
    required String primaryStoreId,
    String? fallbackStoreId,
    required int Function(String storeId) reader,
  }) {
    final primary = reader(primaryStoreId);
    if (primary != 0) return primary;
    final fb = (fallbackStoreId ?? '').trim();
    if (fb.isEmpty || fb == primaryStoreId) return primary;
    final fallback = reader(fb);
    return fallback != 0 ? fallback : primary;
  }

  DateTime? _readDateTimeWithFallback({
    required String primaryStoreId,
    String? fallbackStoreId,
    required DateTime? Function(String storeId) reader,
  }) {
    final primary = reader(primaryStoreId);
    if (primary != null) return primary;
    final fb = (fallbackStoreId ?? '').trim();
    if (fb.isEmpty || fb == primaryStoreId) return primary;
    return reader(fb);
  }

  // Plus besoin de méthode init() - la box est injectée via le constructeur

  // Plus besoin de vérifications - la box est garantie d'être initialisée

  /// Sauvegarde les ventes du jour dans Hive
  Future<void> saveTodaySales(String storeId, double sales) async {
    final sid = storeId.trim();
    // Ne pas écraser une valeur cache non-nulle par un 0 transitoire au démarrage
    if (sales == 0.0) {
      final existing = readTodaySales(sid);
      if (existing > 0) return;
    }
    final key = _todaySalesKey(sid);
    final data = {
      'value': sales,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': sid,
    };

    await _dashboardBox.put(key, data);
    if (_verboseLogs) {
      debugPrint(
        '💰 DashboardLocalRepository: Ventes du jour sauvegardées ($sales CFA) pour $storeId',
      );
    }
  }

  /// Lit les ventes du jour depuis Hive
  double readTodaySales(String storeId) {
    final key = _todaySalesKey(storeId.trim());
    final rawData = _dashboardBox.get(key);

    if (rawData == null) {
      return 0.0;
    }

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = _safeMapConversion(rawData);

    final v = data['value'];
    if (v is num) return v.toDouble();
    return 0.0;
  }

  /// Stream des ventes du jour avec mise à jour automatique depuis Hive
  Stream<double> watchTodaySales(String storeId) {
    final sid = storeId.trim();
    final key = _todaySalesKey(sid);

    return Stream<double>.multi((controller) {
      controller.add(readTodaySales(sid));

      final sub = _dashboardBox.watch(key: key).listen((event) {
        final data = _safeMapConversion(event.value);
        if (data.isEmpty) {
          controller.add(0.0);
          return;
        }

        final v = data['value'];
        controller.add(v is num ? v.toDouble() : 0.0);
      });

      controller.onCancel = sub.cancel;
    });
  }

  double readStockValueWithFallback({
    required String storeId,
    String? fallbackStoreId,
  }) {
    return _readDoubleWithFallback(
      primaryStoreId: storeId,
      fallbackStoreId: fallbackStoreId,
      reader: readStockValue,
    );
  }

  Stream<double> watchStockValueWithFallback({
    required String storeId,
    String? fallbackStoreId,
  }) {
    final primaryId = storeId.trim();
    final fallbackId = (fallbackStoreId ?? '').trim();

    final primaryKey = _stockValueKey(primaryId);
    final fallbackKey = _stockValueKey(fallbackId);

    return Stream<double>.multi((controller) {
      void emit() {
        controller.add(
          readStockValueWithFallback(
            storeId: primaryId,
            fallbackStoreId: fallbackId,
          ),
        );
      }

      emit();

      final subs = <StreamSubscription<BoxEvent>>[];
      subs.add(_dashboardBox.watch(key: primaryKey).listen((_) => emit()));
      if (fallbackId.isNotEmpty && fallbackId != primaryId) {
        subs.add(_dashboardBox.watch(key: fallbackKey).listen((_) => emit()));
      }

      controller.onCancel = () async {
        for (final s in subs) {
          await s.cancel();
        }
      };
    });
  }

  double readTodaySalesWithFallback({
    required String storeId,
    String? fallbackStoreId,
  }) {
    return _readDoubleWithFallback(
      primaryStoreId: storeId,
      fallbackStoreId: fallbackStoreId,
      reader: readTodaySales,
    );
  }

  Stream<double> watchTodaySalesWithFallback({
    required String storeId,
    String? fallbackStoreId,
  }) {
    final primaryId = storeId.trim();
    final fallbackId = (fallbackStoreId ?? '').trim();

    final primaryKey = _todaySalesKey(primaryId);
    final fallbackKey = _todaySalesKey(fallbackId);

    return Stream<double>.multi((controller) {
      void emit() {
        controller.add(
          readTodaySalesWithFallback(
            storeId: primaryId,
            fallbackStoreId: fallbackId,
          ),
        );
      }

      emit();

      final subs = <StreamSubscription<BoxEvent>>[];
      subs.add(_dashboardBox.watch(key: primaryKey).listen((_) => emit()));
      if (fallbackId.isNotEmpty && fallbackId != primaryId) {
        subs.add(_dashboardBox.watch(key: fallbackKey).listen((_) => emit()));
      }

      controller.onCancel = () async {
        for (final s in subs) {
          await s.cancel();
        }
      };
    });
  }

  /// Sauvegarde la valeur du stock dans Hive
  Future<void> saveStockValue(String storeId, double value) async {
    final sid = storeId.trim();
    // Ne pas écraser une valeur cache non-nulle par un 0 transitoire au démarrage
    if (value == 0.0) {
      final existing = readStockValue(sid);
      if (existing > 0) return;
    }
    final key = _stockValueKey(sid);
    final data = {
      'value': value,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': sid,
    };

    await _dashboardBox.put(key, data);
    if (_verboseLogs) {
      debugPrint(
        '📦 DashboardLocalRepository: Valeur stock sauvegardée ($value CFA) pour $storeId',
      );
    }
  }

  /// Lit la valeur du stock depuis Hive
  double readStockValue(String storeId) {
    final key = _stockValueKey(storeId.trim());
    final rawData = _dashboardBox.get(key);

    if (rawData == null) {
      return 0.0;
    }

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = _safeMapConversion(rawData);

    final v = data['value'];
    if (v is num) return v.toDouble();
    return 0.0;
  }

  /// Stream de la valeur du stock avec mise à jour automatique depuis Hive
  Stream<double> watchStockValue(String storeId) {
    final sid = storeId.trim();
    final key = _stockValueKey(sid);

    return Stream<double>.multi((controller) {
      controller.add(readStockValue(sid));

      final sub = _dashboardBox.watch(key: key).listen((event) {
        final data = _safeMapConversion(event.value);
        if (data.isEmpty) {
          controller.add(0.0);
          return;
        }

        final v = data['value'];
        controller.add(v is num ? v.toDouble() : 0.0);
      });

      controller.onCancel = sub.cancel;
    });
  }

  /// Sauvegarde le nombre d'alertes stock dans Hive
  Future<void> saveCriticalProductsCount(String storeId, int count) async {
    final sid = storeId.trim();
    // Ne pas écraser une valeur cache non-nulle par un 0 transitoire au démarrage
    if (count == 0) {
      final existing = readCriticalProductsCount(sid);
      if (existing > 0) return;
    }
    final key = _criticalProductsKey(sid);
    final data = {
      'value': count,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': sid,
    };

    await _dashboardBox.put(key, data);
    if (_verboseLogs) {
      debugPrint(
        '🚨 DashboardLocalRepository: Alertes stock sauvegardées ($count) pour $storeId',
      );
    }
  }

  /// Lit le nombre d'alertes stock depuis Hive
  int readCriticalProductsCount(String storeId) {
    final key = _criticalProductsKey(storeId.trim());
    final rawData = _dashboardBox.get(key);

    if (rawData == null) {
      return 0;
    }

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = _safeMapConversion(rawData);

    final count = data['value'] as int? ?? 0;
    return count;
  }

  /// Stream des alertes stock avec mise à jour automatique depuis Hive
  Stream<int> watchCriticalProductsCount(String storeId) {
    final sid = storeId.trim();
    final key = _criticalProductsKey(sid);

    return Stream<int>.multi((controller) {
      controller.add(readCriticalProductsCount(sid));

      final sub = _dashboardBox.watch(key: key).listen((event) {
        final data = _safeMapConversion(event.value);
        if (data.isEmpty) {
          controller.add(0);
          return;
        }

        final count = data['value'] as int? ?? 0;
        controller.add(count);
      });

      controller.onCancel = sub.cancel;
    });
  }

  int readCriticalProductsCountWithFallback({
    required String storeId,
    String? fallbackStoreId,
  }) {
    return _readIntWithFallback(
      primaryStoreId: storeId,
      fallbackStoreId: fallbackStoreId,
      reader: readCriticalProductsCount,
    );
  }

  Stream<int> watchCriticalProductsCountWithFallback({
    required String storeId,
    String? fallbackStoreId,
  }) {
    final primaryId = storeId.trim();
    final fallbackId = (fallbackStoreId ?? '').trim();

    final primaryKey = _criticalProductsKey(primaryId);
    final fallbackKey = _criticalProductsKey(fallbackId);

    return Stream<int>.multi((controller) {
      void emit() {
        controller.add(
          readCriticalProductsCountWithFallback(
            storeId: primaryId,
            fallbackStoreId: fallbackId,
          ),
        );
      }

      emit();

      final subs = <StreamSubscription<BoxEvent>>[];
      subs.add(_dashboardBox.watch(key: primaryKey).listen((_) => emit()));
      if (fallbackId.isNotEmpty && fallbackId != primaryId) {
        subs.add(_dashboardBox.watch(key: fallbackKey).listen((_) => emit()));
      }

      controller.onCancel = () async {
        for (final s in subs) {
          await s.cancel();
        }
      };
    });
  }

  /// Sauvegarde le timestamp de dernière synchronisation
  Future<void> saveLastSyncTime(String storeId) async {
    final sid = storeId.trim();
    final key = _lastSyncKey(sid);
    final data = {
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': sid,
    };

    await _dashboardBox.put(key, data);
    if (_verboseLogs) {
      debugPrint(
        '🔄 DashboardLocalRepository: Dernière sync sauvegardée pour $storeId',
      );
    }
  }

  /// Lit le timestamp de dernière synchronisation
  DateTime? readLastSyncTime(String storeId) {
    final key = _lastSyncKey(storeId);
    final rawData = _dashboardBox.get(key);

    if (rawData == null) return null;

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = _safeMapConversion(rawData);

    final timestamp = data['timestamp'] as int?;
    if (timestamp == null) return null;

    return DateTime.fromMillisecondsSinceEpoch(timestamp);
  }

  DateTime? readLastSyncTimeWithFallback({
    required String storeId,
    String? fallbackStoreId,
  }) {
    return _readDateTimeWithFallback(
      primaryStoreId: storeId,
      fallbackStoreId: fallbackStoreId,
      reader: readLastSyncTime,
    );
  }

  /// Vérifie si les données sont périmées (plus de 1 heure)
  bool areDataStale(String storeId) {
    final lastSync = readLastSyncTime(storeId);
    if (lastSync == null) return true;

    final now = DateTime.now();
    final difference = now.difference(lastSync);
    return difference.inHours >= 1;
  }

  /// Vide toutes les données du dashboard pour un magasin
  Future<void> clearStoreData(String storeId) async {
    final keysToDelete = _dashboardBox.keys.where((key) {
      if (key is! String) return false;
      return key.contains(storeId);
    }).toList();

    for (final key in keysToDelete) {
      await _dashboardBox.delete(key);
    }

    if (_verboseLogs) {
      debugPrint('🗑️ DashboardLocalRepository: Données vidées pour $storeId');
    }
  }

  /// Vérifie si les données sont disponibles pour un magasin
  bool hasDataForStore(String storeId) {
    return readTodaySales(storeId) > 0 ||
        readStockValue(storeId) > 0 ||
        readCriticalProductsCount(storeId) > 0;
  }

  /// Obtient un résumé des données pour debug
  Map<String, dynamic> getStoreSummary(String storeId) {
    return {
      'storeId': storeId,
      'todaySales': readTodaySales(storeId),
      'stockValue': readStockValue(storeId),
      'criticalProducts': readCriticalProductsCount(storeId),
      'lastSync': readLastSyncTime(storeId)?.toIso8601String(),
      'hasData': hasDataForStore(storeId),
      'isStale': areDataStale(storeId),
    };
  }

  /// Statistiques de debug pour la box
  Map<String, dynamic> getDebugStats() {
    final keys = _dashboardBox.keys.toList();
    final storeIds = <String>{};

    for (final key in keys) {
      if (key is String) {
        // Extraire le storeId des clés
        final parts = key.split('_');
        if (parts.length >= 2) {
          storeIds.add(parts.last);
        }
      }
    }

    return {
      'box_name': _boxName,
      'total_keys': keys.length,
      'store_ids': storeIds.toList(),
      'is_open': _dashboardBox.isOpen,
    };
  }
}
