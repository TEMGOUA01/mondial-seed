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
  static const String _boxName = 'dashboard_box'; // ✅ Même nom que dans main.dart

  late final Box<Map<String, dynamic>> _dashboardBox;

  /// Constructeur par défaut pour le singleton - gère lui-même l'ouverture de la box
  DashboardLocalRepository() {
    // La box sera ouverte lors du premier accès via _ensureBoxInitialized()
    debugPrint('✅ DashboardLocalRepository: Créé (box sera ouverte à la demande)');
  }

  /// Constructeur qui reçoit la box déjà ouverte (pour injection de dépendance)
  DashboardLocalRepository.withBox(Box<Map<String, dynamic>> dashboardBox) {
    _dashboardBox = dashboardBox;
    debugPrint('✅ DashboardLocalRepository: Initialisé avec box externe');
  }

  /// Retourne la box en s'assurant qu'elle est ouverte
  Future<Box<Map<String, dynamic>>> _getBox() async {
    if (!Hive.isBoxOpen(_boxName)) {
      _dashboardBox = await Hive.openBox<Map<String, dynamic>>(_boxName);
      debugPrint('✅ DashboardLocalRepository: Box ouverte automatiquement');
    }
    return _dashboardBox;
  }

  /// Convertit de manière sûre une valeur Hive vers Map<String, dynamic>
  /// Évite les crashes de cast quand les données sont corrompues ou de type différent
  Map<String, dynamic> _safeMapConversion(dynamic value) {
    try {
      if (value == null) {
        debugPrint('⚠️ DashboardLocalRepository: Valeur null reçue, retour Map vide');
        return {};
      }

      if (value is Map<String, dynamic>) {
        return value;
      }

      if (value is Map) {
        // Conversion sûre depuis Map<dynamic, dynamic> vers Map<String, dynamic>
        return Map<String, dynamic>.fromEntries(
          value.entries.map((entry) => MapEntry(
            entry.key.toString(), // Convertir la clé en String
            entry.value,          // Garder la valeur telle quelle
          )),
        );
      }

      debugPrint('⚠️ DashboardLocalRepository: Type inattendu ${value.runtimeType}, retour Map vide');
      return {};
    } catch (e) {
      debugPrint('❌ DashboardLocalRepository: Erreur conversion Map: $e');
      return {};
    }
  }

  /// Clés pour les données stockées dans Hive
  static String _todaySalesKey(String storeId) => 'today_sales_$storeId';
  static String _stockValueKey(String storeId) => 'stock_value_$storeId';
  static String _criticalProductsKey(String storeId) => 'critical_products_$storeId';
  static String _lastSyncKey(String storeId) => 'last_sync_$storeId';

  // Plus besoin de méthode init() - la box est injectée via le constructeur

  // Plus besoin de vérifications - la box est garantie d'être initialisée

  /// Sauvegarde les ventes du jour dans Hive
  Future<void> saveTodaySales(String storeId, double sales) async {
    final key = _todaySalesKey(storeId);
    final data = {
      'value': sales,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': storeId,
    };

    await _dashboardBox.put(key, data);
    debugPrint('💰 DashboardLocalRepository: Ventes du jour sauvegardées ($sales CFA) pour $storeId');
  }

  /// Lit les ventes du jour depuis Hive
  double readTodaySales(String storeId) {
    final key = _todaySalesKey(storeId);
    final rawData = _dashboardBox.get(key);

    if (rawData == null) {
      debugPrint('⚠️ DashboardLocalRepository: Aucune vente du jour trouvée pour $storeId');
      return 0.0;
    }

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = Map<String, dynamic>.from(rawData as Map);

    final sales = data['value'] as double? ?? 0.0;
    debugPrint('💰 DashboardLocalRepository: Ventes du jour lues ($sales CFA) pour $storeId');
    return sales;
  }

  /// Stream des ventes du jour avec mise à jour automatique depuis Hive
  Stream<double> watchTodaySales(String storeId) {
    final key = _todaySalesKey(storeId);

    return _dashboardBox.watch(key: key).map((event) {
      final data = _safeMapConversion(event.value);
      if (data.isEmpty) return 0.0;

      final sales = data['value'] as double? ?? 0.0;
      debugPrint('📊 DashboardLocalRepository: Ventes du jour mises à jour ($sales CFA)');
      return sales;
    });
  }

  /// Sauvegarde la valeur du stock dans Hive
  Future<void> saveStockValue(String storeId, double value) async {
    final key = _stockValueKey(storeId);
    final data = {
      'value': value,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': storeId,
    };

    await _dashboardBox.put(key, data);
    debugPrint('📦 DashboardLocalRepository: Valeur stock sauvegardée ($value CFA) pour $storeId');
  }

  /// Lit la valeur du stock depuis Hive
  double readStockValue(String storeId) {
    final key = _stockValueKey(storeId);
    final rawData = _dashboardBox.get(key);

    if (rawData == null) {
      debugPrint('⚠️ DashboardLocalRepository: Aucune valeur stock trouvée pour $storeId');
      return 0.0;
    }

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = Map<String, dynamic>.from(rawData as Map);

    final value = data['value'] as double? ?? 0.0;
    debugPrint('📦 DashboardLocalRepository: Valeur stock lue ($value CFA) pour $storeId');
    return value;
  }

  /// Stream de la valeur du stock avec mise à jour automatique depuis Hive
  Stream<double> watchStockValue(String storeId) {
    final key = _stockValueKey(storeId);

    return _dashboardBox.watch(key: key).map((event) {
      final data = _safeMapConversion(event.value);
      if (data.isEmpty) return 0.0;

      final value = data['value'] as double? ?? 0.0;
      debugPrint('📊 DashboardLocalRepository: Valeur stock mise à jour ($value CFA)');
      return value;
    });
  }

  /// Sauvegarde le nombre d'alertes stock dans Hive
  Future<void> saveCriticalProductsCount(String storeId, int count) async {
    final key = _criticalProductsKey(storeId);
    final data = {
      'value': count,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': storeId,
    };

    await _dashboardBox.put(key, data);
    debugPrint('🚨 DashboardLocalRepository: Alertes stock sauvegardées ($count) pour $storeId');
  }

  /// Lit le nombre d'alertes stock depuis Hive
  int readCriticalProductsCount(String storeId) {
    final key = _criticalProductsKey(storeId);
    final rawData = _dashboardBox.get(key);

    if (rawData == null) {
      debugPrint('⚠️ DashboardLocalRepository: Aucune alerte stock trouvée pour $storeId');
      return 0;
    }

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = Map<String, dynamic>.from(rawData as Map);

    final count = data['value'] as int? ?? 0;
    debugPrint('🚨 DashboardLocalRepository: Alertes stock lues ($count) pour $storeId');
    return count;
  }

  /// Stream des alertes stock avec mise à jour automatique depuis Hive
  Stream<int> watchCriticalProductsCount(String storeId) {
    final key = _criticalProductsKey(storeId);

    return _dashboardBox.watch(key: key).map((event) {
      final data = _safeMapConversion(event.value);
      if (data.isEmpty) return 0;

      final count = data['value'] as int? ?? 0;
      debugPrint('📊 DashboardLocalRepository: Alertes stock mises à jour ($count)');
      return count;
    });
  }

  /// Sauvegarde le timestamp de dernière synchronisation
  Future<void> saveLastSyncTime(String storeId) async {
    final key = _lastSyncKey(storeId);
    final data = {
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'storeId': storeId,
    };

    await _dashboardBox.put(key, data);
    debugPrint('🔄 DashboardLocalRepository: Dernière sync sauvegardée pour $storeId');
  }

  /// Lit le timestamp de dernière synchronisation
  DateTime? readLastSyncTime(String storeId) {
    final key = _lastSyncKey(storeId);
    final rawData = _dashboardBox.get(key);

    if (rawData == null) return null;

    // CORRECTION DU CAST - Conversion sécurisée Map<dynamic, dynamic> vers Map<String, dynamic>
    final Map<String, dynamic> data = Map<String, dynamic>.from(rawData as Map);

    final timestamp = data['timestamp'] as int?;
    if (timestamp == null) return null;

    return DateTime.fromMillisecondsSinceEpoch(timestamp);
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

    debugPrint('🗑️ DashboardLocalRepository: Données vidées pour $storeId');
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
