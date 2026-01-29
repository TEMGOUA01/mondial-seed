import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/orders/services/order_service.dart';
import '../../features/sales/services/sync_service.dart' as sales_sync;
import '../../core/services/connectivity_service.dart';
import '../../core/services/session_service.dart';

class OfflineQueueSyncService {
  final ConnectivityService _connectivityService;
  final SessionService _sessionService;
  final OrderService _orderService;
  final sales_sync.SyncService _salesSyncService;

  StreamSubscription<bool>? _connectivitySub;
  bool _isFlushing = false;
  Timer? _debounce;

  OfflineQueueSyncService({
    required ConnectivityService connectivityService,
    required SessionService sessionService,
    required OrderService orderService,
    required sales_sync.SyncService salesSyncService,
  })  : _connectivityService = connectivityService,
        _sessionService = sessionService,
        _orderService = orderService,
        _salesSyncService = salesSyncService;

  void initialize() {
    _connectivitySub ??=
        _connectivityService.connectivityStream.listen((isOnline) {
      if (isOnline) {
        _scheduleFlush();
      }
    });

    if (_connectivityService.isOnline) {
      _scheduleFlush();
    }
  }

  void _scheduleFlush() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _flush);
  }

  Future<void> _flush() async {
    if (!_connectivityService.isOnline) return;
    if (_isFlushing) return;

    final storeId = _sessionService.currentUserStoreId;
    if (storeId == null || storeId.isEmpty) return;

    _isFlushing = true;
    try {
      debugPrint('🔄 OfflineQueueSync: Flush offline queues (storeId=$storeId)');

      await _salesSyncService.syncPendingSales();
      await _orderService.syncPendingOrders();

      debugPrint('✅ OfflineQueueSync: Flush terminé');
    } catch (e) {
      debugPrint('❌ OfflineQueueSync: Erreur flush: $e');
    } finally {
      _isFlushing = false;
    }
  }

  void dispose() {
    _debounce?.cancel();
    _debounce = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }
}
