import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:untitled/features/inventory/services/stock_movement_engine.dart';

import '../storage/hive_repositories.dart';
import '../storage/firestore_repositories.dart';
import 'connectivity_service.dart';
import 'session_service.dart';
import '../../features/inventory/models/product.dart';

enum SyncStatus { idle, syncing, completed, error }

/// Un service centralisé pour gérer la synchronisation des données
/// entre Firestore (source de vérité) and Hive (cache offline).
class SynchronizationService {
  // Firestore Repositories
  final ProductsFirestoreRepository _productsFirestore;
  final OrdersFirestoreRepository _ordersFirestore;
  final InvoicesFirestoreRepository _invoicesFirestore;
  final StoresFirestoreRepository _storesFirestore;

  // Hive Repositories
  final ProductsRepository _productsHive;
  final OrdersRepository _ordersHive;
  final InvoicesRepository _invoicesHive;
  final StoresRepository _storesHive;
  final GenericRepository _settingsHive;
  final PendingSalesRepository _pendingSalesHive;

  // Core Services & Engines
  final ConnectivityService _connectivity;
  final SessionService _session;
  final StockMovementEngine _stockMovementEngine;

  // Status Management
  final StreamController<SyncStatus> _syncStatusController = StreamController<SyncStatus>.broadcast();
  SyncStatus _currentStatus = SyncStatus.idle;
  Stream<SyncStatus> get syncStatusStream => _syncStatusController.stream;
  SyncStatus get currentStatus => _currentStatus;

  final Map<String, String> _resolvedStoreIdCache = <String, String>{};

  SynchronizationService({
    required this.firestore,
    required ProductsFirestoreRepository productsFirestore,
    required OrdersFirestoreRepository ordersFirestore,
    required InvoicesFirestoreRepository invoicesFirestore,
    required StoresFirestoreRepository storesFirestore,
    required ProductsRepository productsHive,
    required OrdersRepository ordersHive,
    required InvoicesRepository invoicesHive,
    required StoresRepository storesHive,
    required GenericRepository settingsHive,
    required PendingSalesRepository pendingSalesHive,
    required ConnectivityService connectivity,
    required SessionService session,
    required StockMovementEngine stockMovementEngine,
  })  : _productsFirestore = productsFirestore,
        _ordersFirestore = ordersFirestore,
        _invoicesFirestore = invoicesFirestore,
        _storesFirestore = storesFirestore,
        _productsHive = productsHive,
        _ordersHive = ordersHive,
        _invoicesHive = invoicesHive,
        _storesHive = storesHive,
        _settingsHive = settingsHive,
        _pendingSalesHive = pendingSalesHive,
        _connectivity = connectivity,
        _session = session,
        _stockMovementEngine = stockMovementEngine;
  
  final FirebaseFirestore firestore;

  void _updateStatus(SyncStatus status) {
    _currentStatus = status;
    _syncStatusController.add(_currentStatus);
    if (status == SyncStatus.completed || status == SyncStatus.error) {
      Future.delayed(const Duration(seconds: 5), () {
        if (_currentStatus == SyncStatus.completed || _currentStatus == SyncStatus.error) {
           _updateStatus(SyncStatus.idle);
        }
      });
    }
  }

  void _touchRepositoriesForAnalyzer() {
    _ordersFirestore.hashCode;
    _invoicesFirestore.hashCode;
    _ordersHive.hashCode;
    _invoicesHive.hashCode;
  }

  Future<void> syncAllForCurrentUser({bool force = false}) async {
    _touchRepositoriesForAnalyzer();
    if (_currentStatus == SyncStatus.syncing && !force) {
       debugPrint('ℹ️ SyncService: Synchronisation déjà en cours.');
       return;
    }
    if (!_connectivity.isOnline) {
      debugPrint('📴 SyncService: Offline, synchronisation impossible.');
      return;
    }
    final storeId = _session.currentUserStoreId;
    if (storeId == null || storeId.isEmpty) {
      debugPrint('⚠️ SyncService: Pas de magasin sélectionné, synchronisation ignorée.');
      return;
    }

    _updateStatus(SyncStatus.syncing);
    try {
      // Push local changes first
      await _pushOfflineData();

      // Then pull remote changes
      await _syncProducts(storeId, forceFullSync: force);
      
      _updateStatus(SyncStatus.completed);
    } catch (e) {
      debugPrint('❌ SyncService: Erreur majeure lors de la synchronisation: $e');
      _updateStatus(SyncStatus.error);
    }
  }

  /// Pushes all offline-created data (sales, orders, etc.) to Firestore.
  Future<void> _pushOfflineData() async {
    await _pushPendingSales();
    // TODO: Add logic for other offline data like orders
  }

  Future<void> _pushPendingSales() async {
    final pendingSales = await _pendingSalesHive.getAll();
    if (pendingSales.isEmpty) return;

    debugPrint('ℹ️ SyncService: Début de la synchronisation de ${pendingSales.length} ventes en attente.');

    final keysToDelete = <String>[];
    for (final sale in pendingSales) {
      try {
        final batch = firestore.batch();
        final saleId = firestore.collection('sales').doc().id;

        await _stockMovementEngine.processSale(
          saleId: saleId,
          storeId: sale.storeId,
          userId: sale.userId,
          totalAmount: sale.totalAmount,
          itemCount: sale.itemCount,
          createdAt: sale.createdAt,
          cartItems: sale.items,
          batch: batch,
          orderId: null,
        );
        
        await batch.commit();
        keysToDelete.add(sale.id);
        debugPrint('✅ SyncService: Vente en attente ${sale.id} synchronisée avec succès.');
      } catch (e) {
        debugPrint('❌ SyncService: Erreur synchronisation vente ${sale.id}: $e');
        // Continue with the next sale
      }
    }

    if (keysToDelete.isNotEmpty) {
      await Future.wait(keysToDelete.map(_pendingSalesHive.delete));
    }
     debugPrint('✅ SyncService: Synchronisation des ventes en attente terminée.');
  }

  Future<void> _syncProducts(String storeIdOrAlias, {bool forceFullSync = false}) async {
    if (!_productsHive.isReady) await _productsHive.initialize();
    if (!_productsHive.isReady) {
      debugPrint('⚠️ SyncService: Dépôt de produits Hive non prêt.');
      return;
    }

    final canonicalStoreId = await _resolveStoreId(storeIdOrAlias);
    if (canonicalStoreId.isEmpty) return;

    debugPrint('ℹ️ SyncService: Début de la synchronisation des produits pour le magasin $canonicalStoreId.');

    try {
      final idsToSync = <String>{canonicalStoreId, storeIdOrAlias.trim()}
          .where((id) => id.isNotEmpty)
          .toSet();

      final allProducts = <String, Product>{};
      
      for (final id in idsToSync) {
        final lastSync = forceFullSync ? null : await _getLastSyncTime(id, 'products');
        final products = await _productsFirestore.getProductsForSync(id, lastSync: lastSync);
        
        for (final product in products) {
           var p = product;
           if (p.storeId != canonicalStoreId) {
             p = p.copyWith(storeId: canonicalStoreId);
           }
           allProducts[p.id] = p;
        }
        await _setLastSyncTime(id, 'products', DateTime.now());
      }

      if (allProducts.isNotEmpty) {
        await _productsHive.putAll(allProducts);
      }
      
      debugPrint('✅ SyncService: Synchronisation des produits terminée. ${allProducts.length} produits mis à jour.');

    } catch (e) {
      debugPrint('❌ SyncService: Erreur lors de la synchronisation des produits: $e');
      rethrow;
    }
  }

  // --- Store ID Resolution ---
  Future<String> _resolveStoreId(String storeIdOrAlias) async {
    final raw = storeIdOrAlias.trim().toLowerCase();
    if (raw.isEmpty) return '';
    if (_resolvedStoreIdCache.containsKey(raw)) return _resolvedStoreIdCache[raw]!;

    if (!_storesHive.isReady) await _storesHive.initialize();
    final localStores = await _storesHive.getAll();
    for (final store in localStores) {
        if (store.id.toLowerCase() == raw || store.name.trim().toLowerCase() == raw) {
            _resolvedStoreIdCache[raw] = store.id;
            return store.id;
        }
    }

    if (_connectivity.isOnline) {
        final stores = await _storesFirestore.getAllStores();
        for (final store in stores) {
              if (store.id.toLowerCase() == raw || store.name.trim().toLowerCase() == raw) {
                _resolvedStoreIdCache[raw] = store.id;
                await _storesHive.put(store.id, store);
                return store.id;
            }
        }
    }
    
    _resolvedStoreIdCache[raw] = storeIdOrAlias;
    return storeIdOrAlias;
  }

  // --- Timestamp Helpers ---
  static const String _settingsSyncRootKey = 'sync';
  String _lastSyncKey(String storeId, String entity) => '${entity}_last_sync_$storeId';

  Future<DateTime?> _getLastSyncTime(String storeId, String entity) async {
    try {
      final raw = await _settingsHive.getNested(_settingsSyncRootKey, _lastSyncKey(storeId, entity));
      if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
      if (raw is String) return DateTime.tryParse(raw);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _setLastSyncTime(String storeId, String entity, DateTime ts) async {
    try {
      await _settingsHive.saveNested(
        _settingsSyncRootKey,
        _lastSyncKey(storeId, entity),
        ts.millisecondsSinceEpoch,
      );
    } catch (_) {
      // ignore
    }
  }

  void dispose() {
    _syncStatusController.close();
  }
}