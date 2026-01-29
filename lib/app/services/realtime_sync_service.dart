import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../features/inventory/services/product_service.dart';
import '../../features/orders/services/order_service.dart';
import '../../features/stores/services/store_service.dart';
import '../../core/storage/hive_repositories.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/session_service.dart';

class RealtimeSyncService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ConnectivityService _connectivityService;
  final SessionService _sessionService;
  final ProductService _productService;
  final OrderService _orderService;
  final StoreService _storeService;

  StreamSubscription<bool>? _connectivitySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _productsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _productsLegacySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _ordersSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _salesSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _storesSub;

  Timer? _productsDebounce;
  Timer? _ordersDebounce;
  Timer? _storesDebounce;
  Timer? _sessionCheckTimer;

  String? _activeStoreId;
  bool _isResolvingStoreId = false;
  bool _isSyncingProducts = false;
  bool _isSyncingOrders = false;
  bool _isSyncingStores = false;

  RealtimeSyncService({
    required ConnectivityService connectivityService,
    required SessionService sessionService,
    required ProductService productService,
    required OrderService orderService,
    required StoreService storeService,
  })  : _connectivityService = connectivityService,
        _sessionService = sessionService,
        _productService = productService,
        _orderService = orderService,
        _storeService = storeService;

  void initialize() {
    _connectivitySub ??=
        _connectivityService.connectivityStream.listen((isOnline) {
      if (isOnline) {
        _startForCurrentSession();
      } else {
        stop();
      }
    });

    _sessionCheckTimer ??= Timer.periodic(const Duration(seconds: 3), (_) {
      if (_connectivityService.isOnline) {
        _startForCurrentSession();
      }
    });

    if (_connectivityService.isOnline) {
      _startForCurrentSession();
    }
  }

  Future<void> _startForCurrentSession() async {
    if (_isResolvingStoreId) {
      return;
    }

    final rawStoreId = _sessionService.currentUserStoreId;
    if (rawStoreId == null || rawStoreId.isEmpty) {
      return;
    }

    _isResolvingStoreId = true;
    String storeId;
    try {
      storeId = await _productService.resolveStoreId(rawStoreId);
    } catch (_) {
      storeId = rawStoreId;
    } finally {
      _isResolvingStoreId = false;
    }

    if (storeId.isEmpty) {
      return;
    }

    if (_activeStoreId == storeId && _productsSub != null) {
      return;
    }

    debugPrint('🔄 RealtimeSync: Démarrage listeners Firestore (storeId=$storeId)');

    _activeStoreId = storeId;

    _cancelFirestoreSubs();

    // Stores: pas de filtre par storeId (nécessaire pour la gestion multi-magasin côté boss)
    _storesSub = _firestore
        .collection('stores')
        .snapshots()
        .listen((_) => _scheduleStoresSync());

    // Products: écouter le storeId canonique (docId) et aussi l'alias legacy (rawStoreId)
    // si différent. Certains anciens produits gardent products.storeId = "yassa" par ex.
    _productsSub = _firestore
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .listen((_) => _scheduleProductsSync(storeId));

    if (rawStoreId.trim().isNotEmpty && rawStoreId.trim() != storeId) {
      _productsLegacySub = _firestore
          .collection('products')
          .where('storeId', isEqualTo: rawStoreId.trim())
          .snapshots()
          .listen((_) => _scheduleProductsSync(storeId));
    }

    _ordersSub = _firestore
        .collection('orders')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .listen((_) => _scheduleOrdersSync());

    _salesSub = _firestore
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .listen((_) => _scheduleOrdersSync());

    bool shouldForceFullSync = false;
    try {
      final productsRepo = HiveRepositoryProvider.products;
      if (!productsRepo.isReady) {
        await productsRepo.initialize();
      }
      if (productsRepo.isReady) {
        final local = await productsRepo.getByStoreId(storeId);
        shouldForceFullSync = local.isEmpty;
      }
    } catch (_) {
      // ignore
    }

    _scheduleProductsSync(storeId, forceFullSync: shouldForceFullSync);
    _scheduleOrdersSync();
    _scheduleStoresSync();
  }

  void _scheduleStoresSync() {
    _storesDebounce?.cancel();
    _storesDebounce = Timer(const Duration(seconds: 3), () async {
      if (!_connectivityService.isOnline) return;
      if (_isSyncingStores) return;

      _isSyncingStores = true;
      try {
        debugPrint('🔁 RealtimeSync: Sync magasins déclenchée');
        await _storeService.syncStoresOnce();
      } catch (e) {
        debugPrint('❌ RealtimeSync: Erreur sync magasins: $e');
      } finally {
        _isSyncingStores = false;
      }
    });
  }

  void _scheduleProductsSync(String storeId, {bool forceFullSync = false}) {
    _productsDebounce?.cancel();
    _productsDebounce = Timer(const Duration(seconds: 3), () async {
      if (!_connectivityService.isOnline) return;
      if (_isSyncingProducts) return;

      _isSyncingProducts = true;
      try {
        debugPrint('🔁 RealtimeSync: Sync produits déclenchée');
        await _productService.syncProductsOnce(storeId, forceFullSync: forceFullSync);
        await _productService.updateDashboardMetrics(storeId);
      } catch (e) {
        debugPrint('❌ RealtimeSync: Erreur sync produits: $e');
      } finally {
        _isSyncingProducts = false;
      }
    });
  }

  void _scheduleOrdersSync() {
    _ordersDebounce?.cancel();
    _ordersDebounce = Timer(const Duration(seconds: 3), () async {
      if (!_connectivityService.isOnline) return;
      if (_isSyncingOrders) return;

      _isSyncingOrders = true;
      try {
        debugPrint('🔁 RealtimeSync: Sync commandes déclenchée');
        final storeId = _activeStoreId;
        final legacyStoreId = _sessionService.currentUserRawStoreId;
        await _orderService.syncAllOrdersFromFirestore(
          storeIdOverride: storeId,
          legacyStoreId: legacyStoreId,
        );
      } catch (e) {
        debugPrint('❌ RealtimeSync: Erreur sync commandes: $e');
      } finally {
        _isSyncingOrders = false;
      }
    });
  }

  void _cancelFirestoreSubs() {
    _productsSub?.cancel();
    _productsSub = null;

    _productsLegacySub?.cancel();
    _productsLegacySub = null;

    _ordersSub?.cancel();
    _ordersSub = null;

    _salesSub?.cancel();
    _salesSub = null;

    _storesSub?.cancel();
    _storesSub = null;
  }

  void stop() {
    _activeStoreId = null;
    debugPrint('⏹️ RealtimeSync: Stop listeners Firestore');
    _productsDebounce?.cancel();
    _productsDebounce = null;

    _ordersDebounce?.cancel();
    _ordersDebounce = null;

    _storesDebounce?.cancel();
    _storesDebounce = null;

    _cancelFirestoreSubs();
  }

  void dispose() {
    stop();
    _sessionCheckTimer?.cancel();
    _sessionCheckTimer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }
}
