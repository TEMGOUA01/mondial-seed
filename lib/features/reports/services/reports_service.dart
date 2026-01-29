import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../../core/services/session_service.dart';
import '../../sales/models/pending_sale.dart';
import '../../orders/models/order_hive_model.dart';
import '../../inventory/models/product.dart';
import '../../invoices/models/invoice_hive_model.dart';

class ReportsService {
  final SessionService _sessionService;

  static const bool _verboseLogs = false;

  void _log(String message) {
    if (_verboseLogs) {
      debugPrint(message);
    }
  }

  ReportsService(this._sessionService);

  /// Calcul complet des métriques pour les rapports
  /// Version stream de getInstantReport - se met à jour automatiquement lors des changements Hive
  Stream<Map<String, dynamic>> getReportStream(
    DateTime selectedMonth, {
    String? storeIdOverride,
  }) {
    if (_verboseLogs) {
      debugPrint('🚀 [REPORTS] ===== INITIALISATION getReportStream() =====');
    }

    try {
      final storeId = (storeIdOverride ?? _sessionService.currentUserStoreId);
      if (_verboseLogs) {
        debugPrint(
          '🔍 [REPORTS] StoreId récupéré depuis SessionService: $storeId',
        );
      }

      if (storeId == null) {
        if (_verboseLogs) {
          debugPrint('⚠️ [REPORTS] StoreId null, retour stream vide');
        }
        return Stream.value(_emptyData());
      }

      if (_verboseLogs) {
        debugPrint('🏪 [REPORTS] Configuration du stream pour storeId: $storeId');
      }

      // Écouter les changements dans orders_pending et local_products
      final ordersBox = Hive.box<OrderHiveModel>('orders_pending');
      final productsBox = Hive.box<Product>('local_products');

      // Combiner les deux streams de watch (sans dépendance externe)
      final combinedStreamController = StreamController<void>();
      StreamSubscription? ordersSub;
      StreamSubscription? productsSub;

      void onAnyChange(_) {
        if (!combinedStreamController.isClosed) {
          combinedStreamController.add(null);
        }
      }

      ordersSub = ordersBox.watch().listen(onAnyChange);
      productsSub = productsBox.watch().listen(onAnyChange);
      final combinedStream = combinedStreamController.stream;

      if (_verboseLogs) {
        debugPrint(
          '👂 [REPORTS] Stream combiné configuré pour orders_pending et local_products',
        );
      }

      // Debounce pour éviter de recalculer 100x/sec pendant les syncs
      final controller = StreamController<Map<String, dynamic>>();
      StreamSubscription? sub;
      Timer? timer;
      bool disposed = false;

      Future<void> emit() async {
        try {
          final reportData = await _calculateReportData(storeId, selectedMonth);
          if (!disposed) controller.add(reportData);
        } catch (e) {
          if (!disposed) controller.add(_emptyData());
        }
      }

      controller.onListen = () {
        emit();
        sub = combinedStream.listen(
          (_) {
            timer?.cancel();
            timer = Timer(const Duration(milliseconds: 350), emit);
          },
          onError: (error) {
            debugPrint('❌ [REPORTS] Erreur stream: $error');
            if (!disposed) controller.add(_emptyData());
          },
        );
      };

      controller.onCancel = () async {
        disposed = true;
        timer?.cancel();
        await sub?.cancel();
        await ordersSub?.cancel();
        await productsSub?.cancel();
        await combinedStreamController.close();
        await controller.close();
      };

      return controller.stream;
    } catch (e) {
      debugPrint("❌ [REPORTS] Erreur initialisation stream: $e");
      return Stream.value(_emptyData());
    }
  }

  /// Méthode helper pour calculer les données du rapport
  Future<Map<String, dynamic>> _calculateReportData(
    String storeId,
    DateTime selectedMonth,
  ) async {
    _log(
      '🔄 [REPORTS] _calculateReportData() appelé pour storeId: $storeId, mois: ${selectedMonth.month}/${selectedMonth.year}',
    );

    // Dates pour les calculs
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    // Utiliser le mois sélectionné au lieu du mois actuel
    final monthStart = DateTime.utc(selectedMonth.year, selectedMonth.month, 1);
    final monthEnd = DateTime.utc(
      selectedMonth.year,
      selectedMonth.month + 1,
      1,
    );

    _log(
      '📅 [REPORTS] Période mensuelle pour ${selectedMonth.month}/${selectedMonth.year}: $monthStart à $monthEnd',
    );

    // Calculer toutes les métriques en parallèle pour optimiser
    final results = await Future.wait([
      _calculateSalesToday(storeId, today, tomorrow),
      _calculateSalesMonth(storeId, monthStart, monthEnd),
      _calculateTotalOrders(storeId, monthStart, monthEnd),
      _calculateTotalStockValue(storeId),
      _calculateCriticalProductsCount(storeId),
      _calculateDeliveryStats(storeId),
    ]);

    final salesToday = results[0] as double;
    final salesMonth = results[1] as double;
    final totalOrders = results[2] as int;
    final totalStockValue = results[3] as double;
    final criticalProductsCount = results[4] as int;
    final deliveryStats = results[5] as Map<String, int>;

    final result = {
      'salesToday': salesToday,
      'salesMonth': salesMonth,
      'totalOrders': totalOrders,
      'totalStockValue': totalStockValue,
      'criticalProductsCount': criticalProductsCount,
      'deliveriesPending': deliveryStats['pending'] ?? 0,
      'deliveriesInTransit': deliveryStats['inTransit'] ?? 0,
      'deliveriesCompleted': deliveryStats['completed'] ?? 0,
      'lastUpdate': DateTime.now(),
      'storeId': storeId,
    };

    _log('✅ [REPORTS] Métriques recalculées:');
    _log('   - Ventes du jour: ${salesToday.toStringAsFixed(0)} CFA');
    _log('   - Ventes du mois: ${salesMonth.toStringAsFixed(0)} CFA');
    _log('   - Total commandes: $totalOrders');
    _log('   - Valeur stock: ${totalStockValue.toStringAsFixed(0)} CFA');
    _log('   - Produits critiques: $criticalProductsCount');

    // Log spécial pour la valeur du stock
    if (totalStockValue > 0) {
      _log(
        '💰 [REPORTS] VALEUR STOCK DÉTECTÉE: ${totalStockValue.toStringAsFixed(0)} CFA',
      );
    } else {
      _log(
        '⚠️ [REPORTS] VALEUR STOCK À ZÉRO - Vérifier synchronisation produits',
      );
    }

    return result;
  }

  /// Version Future gardée pour compatibilité (sera supprimée plus tard)
  @Deprecated('Utiliser getReportStream()')
  Future<Map<String, dynamic>> getInstantReport() async {
    debugPrint(
      '⚠️ [REPORTS] getInstantReport() est déprécié, utiliser getReportStream()',
    );
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);
    return _calculateReportData(
      _sessionService.currentUserStoreId ?? '',
      currentMonth,
    );
  }

  Future<double> _calculateSalesToday(
    String storeId,
    DateTime today,
    DateTime tomorrow,
  ) async {
    double total = 0.0;
    _log(
      '🔍 [REPORTS] _calculateSalesToday pour storeId: $storeId, date: $today',
    );

    try {
      // Utiliser la même approche que le dashboard
      final pendingSalesBox = Hive.box<PendingSale>('pending_sales');
      final allSales = pendingSalesBox.values.toList();
      _log(
        '📦 [REPORTS] Box pending_sales: ${allSales.length} ventes totales',
      );

      final storeSales = allSales.where((sale) => sale.storeId == storeId);
      _log(
        '🏪 [REPORTS] Ventes pour store $storeId: ${storeSales.length}',
      );

      final todaySales = storeSales.where((sale) {
        final saleDate = DateTime(
          sale.createdAt.year,
          sale.createdAt.month,
          sale.createdAt.day,
        );
        final isToday = saleDate.isAtSameMomentAs(today);
        if (_verboseLogs && !isToday && storeSales.take(3).contains(sale)) {
          debugPrint(
            '🔍 [REPORTS] Vente ${sale.id} date: ${sale.createdAt} -> $saleDate != $today',
          );
        }
        return isToday;
      });

      _log('📊 [REPORTS] Ventes du jour trouvées: ${todaySales.length}');
      for (var sale in todaySales) {
        total += sale.totalAmount;
        _log(
          '💰 [REPORTS] Vente ajoutée: ${sale.totalAmount} CFA (ID: ${sale.id})',
        );
      }

      // Factures payées du jour
      final invoicesBox = Hive.box<InvoiceHiveModel>('invoices');
      final todayInvoices = invoicesBox.values.toList().where((invoice) {
        if (invoice.storeId != storeId || invoice.status != 'paid') {
          return false;
        }
        final invoiceDate = DateTime(
          invoice.createdAt.year,
          invoice.createdAt.month,
          invoice.createdAt.day,
        );
        return invoiceDate.isAtSameMomentAs(today);
      });
      _log(
        '📊 [REPORTS] Factures du jour trouvées: ${todayInvoices.length}',
      );
      for (var invoice in todayInvoices) {
        total += invoice.totalAmount;
        _log(
          '💰 [REPORTS] Facture ajoutée: ${invoice.totalAmount} CFA (ID: ${invoice.invoiceId})',
        );
      }

      // Commandes du jour (toutes, synchronisées ou non)
      final ordersBox = Hive.box<OrderHiveModel>('orders_pending');
      final allOrders = ordersBox.values.toList();
      _log(
        '📦 [REPORTS] Box orders_pending: ${allOrders.length} commandes totales',
      );

      final storeOrders = allOrders.where((order) => order.storeId == storeId);
      _log(
        '🏪 [REPORTS] Commandes pour store $storeId: ${storeOrders.length}',
      );

      final todayOrders = storeOrders.where((order) {
        final orderDate = DateTime(
          order.createdAt.year,
          order.createdAt.month,
          order.createdAt.day,
        );
        final isToday = orderDate.isAtSameMomentAs(today);
        if (_verboseLogs && !isToday && storeOrders.take(3).contains(order)) {
          debugPrint(
            '🔍 [REPORTS] Commande ${order.orderId} date: ${order.createdAt} -> $orderDate != $today',
          );
        }
        return isToday;
      });

      _log(
        '📊 [REPORTS] Commandes du jour trouvées: ${todayOrders.length}',
      );
      for (var order in todayOrders) {
        total += order.totalAmount;
        _log(
          '💰 [REPORTS] Commande ajoutée: ${order.totalAmount} CFA (ID: ${order.orderId})',
        );
      }

      _log(
        '📊 [REPORTS] Ventes du jour calculées: ${total.toStringAsFixed(0)} CFA',
      );
    } catch (e) {
      debugPrint('❌ [REPORTS] Erreur calcul ventes du jour: $e');
    }

    return total;
  }

  Future<double> _calculateSalesMonth(
    String storeId,
    DateTime monthStart,
    DateTime monthEnd,
  ) async {
    double total = 0.0;
    _log(
      '🔍 [REPORTS] _calculateSalesMonth pour storeId: $storeId, période: $monthStart à $monthEnd',
    );

    try {
      // Ventes en attente du mois
      final pendingSalesBox = Hive.box<PendingSale>('pending_sales');
      final allSales = pendingSalesBox.values.toList();
      _log('📦 [REPORTS] Ventes totales dans box: ${allSales.length}');

      final storeSales = allSales.where((sale) => sale.storeId == storeId);
      _log('🏪 [REPORTS] Ventes pour store: ${storeSales.length}');

      final monthSales = storeSales.where((sale) {
        // Utiliser la même logique que le dashboard
        final saleDate = DateTime(
          sale.createdAt.year,
          sale.createdAt.month,
          sale.createdAt.day,
        );
        final isInMonth =
            saleDate.isAtSameMomentAs(monthStart) ||
            (saleDate.isAfter(monthStart) && saleDate.isBefore(monthEnd));
        if (_verboseLogs && !isInMonth && storeSales.take(2).contains(sale)) {
          debugPrint(
            '🔍 [REPORTS] Vente hors période: ${sale.createdAt} -> $saleDate (monthStart: $monthStart, monthEnd: $monthEnd)',
          );
        }
        return isInMonth;
      });

      _log('📊 [REPORTS] Ventes du mois trouvées: ${monthSales.length}');
      for (var sale in monthSales) {
        total += sale.totalAmount;
      }

      // Factures payées du mois
      final invoicesBox = Hive.box<InvoiceHiveModel>('invoices');
      final monthInvoices = invoicesBox.values.toList().where((invoice) {
        if (invoice.storeId != storeId || invoice.status != 'paid') {
          return false;
        }
        // Utiliser la même logique que le dashboard
        final invoiceDate = DateTime(
          invoice.createdAt.year,
          invoice.createdAt.month,
          invoice.createdAt.day,
        );
        return invoiceDate.isAtSameMomentAs(monthStart) ||
            (invoiceDate.isAfter(monthStart) && invoiceDate.isBefore(monthEnd));
      });
      _log(
        '📊 [REPORTS] Factures du mois trouvées: ${monthInvoices.length}',
      );
      for (var invoice in monthInvoices) {
        total += invoice.totalAmount;
      }

      // Toutes les commandes du mois
      final ordersBox = Hive.box<OrderHiveModel>('orders_pending');
      final allOrders = ordersBox.values.toList();
      _log(
        '📦 [REPORTS] Commandes totales dans box: ${allOrders.length}',
      );

      final storeOrders = allOrders.where((order) => order.storeId == storeId);
      _log('🏪 [REPORTS] Commandes pour store: ${storeOrders.length}');

      final monthOrders = storeOrders.where((order) {
        // Utiliser la même logique que le dashboard
        final orderDate = DateTime(
          order.createdAt.year,
          order.createdAt.month,
          order.createdAt.day,
        );
        final isInMonth =
            orderDate.isAtSameMomentAs(monthStart) ||
            (orderDate.isAfter(monthStart) && orderDate.isBefore(monthEnd));
        if (_verboseLogs && !isInMonth && storeOrders.take(3).contains(order)) {
          debugPrint(
            '🔍 [REPORTS] Commande hors période: ${order.createdAt} -> $orderDate (ID: ${order.orderId}, store: ${order.storeId})',
          );
        }
        return isInMonth;
      });

      _log(
        '📊 [REPORTS] Commandes du mois trouvées: ${monthOrders.length}',
      );
      for (var order in monthOrders) {
        total += order.totalAmount;
        if (_verboseLogs && monthOrders.take(3).contains(order)) {
          debugPrint(
            '💰 [REPORTS] Commande ajoutée: ${order.totalAmount} CFA (ID: ${order.orderId})',
          );
        }
      }

      _log(
        '📊 [REPORTS] Ventes du mois calculées: ${total.toStringAsFixed(0)} CFA',
      );
    } catch (e) {
      debugPrint('❌ [REPORTS] Erreur calcul ventes du mois: $e');
    }

    return total;
  }

  Future<int> _calculateTotalOrders(
    String storeId,
    DateTime monthStart,
    DateTime monthEnd,
  ) async {
    int total = 0;
    _log(
      '🔍 [REPORTS] _calculateTotalOrders pour storeId: $storeId, période: ${monthStart.month}/${monthStart.year}',
    );

    try {
      final ordersBox = Hive.box<OrderHiveModel>('orders_pending');
      final allOrders = ordersBox.values.toList();
      _log(
        '📦 [REPORTS] Box orders_pending: ${allOrders.length} commandes',
      );

      // Filtrer par storeId et par mois
      final monthOrders = allOrders.where((order) {
        if (order.storeId != storeId) return false;
        final orderDate = DateTime(
          order.createdAt.year,
          order.createdAt.month,
          order.createdAt.day,
        );
        return orderDate.isAtSameMomentAs(monthStart) ||
            (orderDate.isAfter(monthStart) && orderDate.isBefore(monthEnd));
      });

      total = monthOrders.length;
      _log('🏪 [REPORTS] Commandes pour store et mois: $total');

      if (_verboseLogs && total > 0 && total < 10) {
        debugPrint('📋 [REPORTS] Échantillon commandes:');
        for (var order in monthOrders.take(3)) {
          debugPrint(
            '   - ID: ${order.orderId}, Date: ${order.createdAt}, Amount: ${order.totalAmount}',
          );
        }
      }

      // Ajouter les factures qui correspondent à des commandes du mois
      final invoicesBox = Hive.box<InvoiceHiveModel>('invoices');
      final allInvoices = invoicesBox.values.toList();
      _log('📦 [REPORTS] Box invoices: ${allInvoices.length} factures');

      final monthInvoices = allInvoices.where((invoice) {
        if (invoice.storeId != storeId) return false;
        final invoiceDate = DateTime(
          invoice.createdAt.year,
          invoice.createdAt.month,
          invoice.createdAt.day,
        );
        return invoiceDate.isAtSameMomentAs(monthStart) ||
            (invoiceDate.isAfter(monthStart) && invoiceDate.isBefore(monthEnd));
      });

      final invoiceOrders = monthInvoices.length;
      _log('🏪 [REPORTS] Factures pour store et mois: $invoiceOrders');
      total += invoiceOrders;

      _log('📊 [REPORTS] Total commandes du mois calculé: $total');
    } catch (e) {
      debugPrint('❌ [REPORTS] Erreur calcul total commandes: $e');
    }

    return total;
  }

  Future<double> _calculateTotalStockValue(String storeId) async {
    double total = 0.0;

    try {
      final productsBox = Hive.box<Product>('local_products');
      final products = productsBox.values.toList().where(
        (product) => product.storeId == storeId && product.quantity > 0,
      );
      for (var product in products) {
        total += product.quantity * product.price;
      }

      debugPrint(
        '📊 [REPORTS] Valeur stock calculée: ${total.toStringAsFixed(0)} CFA (${products.length} produits)',
      );
    } catch (e) {
      debugPrint('❌ [REPORTS] Erreur calcul valeur stock: $e');
    }

    return total;
  }

  Future<int> _calculateCriticalProductsCount(String storeId) async {
    int count = 0;

    try {
      final productsBox = Hive.box<Product>('local_products');
      final now = DateTime.now();
      final limit = now.add(const Duration(days: 30));

      count = productsBox.values
          .toList()
          .where((product) {
            if (product.storeId != storeId) return false;
            final isLowStock = product.quantity < 20;
            final exp = product.expirationDate;
            final isExpiringSoon = exp != null && exp.isBefore(limit);
            return isLowStock || isExpiringSoon;
          })
          .length;

      debugPrint('📊 [REPORTS] Produits critiques calculés: $count');
    } catch (e) {
      debugPrint('❌ [REPORTS] Erreur calcul produits critiques: $e');
    }

    return count;
  }

  Future<Map<String, int>> _calculateDeliveryStats(String storeId) async {
    final stats = {'pending': 0, 'inTransit': 0, 'completed': 0};

    try {
      // Pour l'instant, on retourne des valeurs par défaut car la logique des livraisons
      // n'est pas encore complètement implémentée dans le système
      // TODO: Implémenter la vraie logique quand le système de livraisons sera complet

      debugPrint(
        '📊 [REPORTS] Stats livraisons: P=${stats['pending']}, T=${stats['inTransit']}, C=${stats['completed']}',
      );
    } catch (e) {
      debugPrint('❌ [REPORTS] Erreur calcul stats livraisons: $e');
    }

    return stats.cast<String, int>();
  }

  /// Version simplifiée pour la compatibilité
  Future<Map<String, dynamic>> getPerformanceReport() async {
    try {
      final now = DateTime.now();
      final currentMonth = DateTime(now.year, now.month, 1);
      final salesReport = await getReportStream(currentMonth).first;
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

  Map<String, dynamic> _emptyData() => {
    'salesToday': 0.0,
    'salesMonth': 0.0,
    'totalOrders': 0,
    'totalStockValue': 0.0,
    'criticalProductsCount': 0,
    'deliveriesPending': 0,
    'deliveriesInTransit': 0,
    'deliveriesCompleted': 0,
    'lastUpdate': DateTime.now(),
  };
}
