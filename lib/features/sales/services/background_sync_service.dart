import 'package:flutter/foundation.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/storage/hive_repositories.dart';
import '../../orders/services/order_service.dart';


/// Service de synchronisation en arrière-plan pour les commandes hors-ligne
class BackgroundSyncService {
  final ConnectivityService _connectivityService;
  final SessionService _sessionService;
  final OrdersRepository _ordersRepository;
  final OrderService _orderService;

  bool _isSyncing = false;

  BackgroundSyncService({
    required ConnectivityService connectivityService,
    required SessionService sessionService,
    required OrdersRepository ordersRepository,
    required OrderService orderService,
  }) :
    _connectivityService = connectivityService,
    _sessionService = sessionService,
    _ordersRepository = ordersRepository,
    _orderService = orderService;

  /// Initialise le service de synchronisation en arrière-plan
  void initialize() {
    // Écouter les changements de connectivité
    _connectivityService.connectivityStream.listen((isOnline) {
      if (isOnline) {
        debugPrint('📡 BackgroundSync: Connexion détectée, lancement synchronisation');
        syncPendingOrders();
      }
    });
  }

  /// Synchronise toutes les commandes non synchronisées vers Firestore
  Future<void> syncPendingOrders() async {
    if (_isSyncing) {
      return;
    }

    if (!_connectivityService.isOnline) {
      debugPrint('📡 BackgroundSync: Pas de connexion, synchronisation ignorée');
      return;
    }

    try {
      _isSyncing = true;

      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) {
        debugPrint('📡 BackgroundSync: StoreId non défini, synchronisation ignorée');
        return;
      }

      // Récupérer toutes les commandes non synchronisées
      final allOrders = await _ordersRepository.getAll();
      final pendingOrders = allOrders.where((order) => !order.synced && order.storeId == storeId).toList();

      if (pendingOrders.isEmpty) {
        debugPrint('📡 BackgroundSync: Aucune commande à synchroniser pour store: $storeId');
        return;
      }

      debugPrint('📡 BackgroundSync: ${pendingOrders.length} commandes à synchroniser');

      // Déléguer au flux robuste de OrderService pour éviter les doublons
      await _orderService.syncPendingOrders();

      debugPrint('✅ BackgroundSync: Synchronisation terminée');

    } catch (e) {
      debugPrint('❌ BackgroundSync: Erreur générale lors de la synchronisation: $e');
    } finally {
      _isSyncing = false;
    }
  }
}
