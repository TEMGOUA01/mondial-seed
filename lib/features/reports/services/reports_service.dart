import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/services/session_service.dart';
import '../../../core/storage/hive_safe_wrapper.dart';
import '../../sales/models/pending_sale.dart';
import '../../orders/models/order_hive_model.dart';

class ReportsService {
  final SessionService _sessionService;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  ReportsService(this._sessionService);

  Future<Map<String, dynamic>> getInstantReport() async {
    try {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) return _emptyData();

      // 1. CALCUL SÉCURISÉ DEPUIS HIVE (Ventes pas encore synchro + commandes locales)
      double totalLocal = 0.0;

      // Ventes en attente pour ce magasin - ACCÈS SÉCURISÉ
      final pendingSalesBox = HiveSafe.box<PendingSale>('pending_sales');
      if (pendingSalesBox != null) {
        final allPendingSales =
            pendingSalesBox.valuesSafe; // ✅ .toList() sécurisé
        final pendingSales = allPendingSales.where(
          (sale) => sale.storeId == storeId,
        );
        for (var sale in pendingSales) {
          totalLocal += (sale.totalAmount ?? 0.0);
        }
      }

      // Commandes en attente pour ce magasin - ACCÈS SÉCURISÉ
      final ordersBox = HiveSafe.box<OrderHiveModel>('orders_pending');
      if (ordersBox != null) {
        final allOrders = ordersBox.valuesSafe; // ✅ .toList() sécurisé
        final pendingOrders = allOrders.where(
          (order) => order.storeId == storeId,
        );
        for (var order in pendingOrders) {
          totalLocal += (order.totalAmount ?? 0.0);
        }
      }

      // 2. TENTATIVE FIREBASE (Optionnelle, avec timeout)
      double totalFirebase = 0.0;
      try {
        final snap = await _firestore
            .collection('sales')
            .where('storeId', isEqualTo: storeId)
            .get()
            .timeout(const Duration(seconds: 4));

        for (var doc in snap.docs) {
          totalFirebase += SafeCast.toDoubleDefault(
            doc.data()['totalAmount'],
            0.0,
          );
        }
      } catch (_) {
        /* On ignore l'erreur pour rester fluide */
      }

      return {
        'totalSales': totalLocal + totalFirebase,
        'lastUpdate': DateTime.now(),
      };
    } catch (e) {
      debugPrint("❌ Erreur critique ReportsService: $e");
      return _emptyData();
    }
  }

  /// Version simplifiée pour la compatibilité
  Future<Map<String, dynamic>> getPerformanceReport() async {
    try {
      final salesReport = await getInstantReport();
      return {
        'salesMetrics': salesReport,
        'inventoryMetrics': {
          'totalProducts': 0,
          'lowStockItems': [],
          'outOfStockItems': [],
        },
        'storeId': _sessionService.currentUserStoreId,
        'generatedAt': DateTime.now().toIso8601String(),
      };
    } catch (e) {
      debugPrint('❌ ReportsService: Erreur getPerformanceReport: $e');
      return {
        'salesMetrics': _emptyData(),
        'inventoryMetrics': {
          'totalProducts': 0,
          'lowStockItems': [],
          'outOfStockItems': [],
        },
        'storeId': null,
        'generatedAt': DateTime.now().toIso8601String(),
      };
    }
  }

  Map<String, dynamic> _emptyData() => {'totalSales': 0.0, 'topProducts': []};
}
