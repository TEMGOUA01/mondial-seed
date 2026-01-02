import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import '../../../core/services/session_service.dart';
import '../models/pending_sale.dart';

class LocalSaleRepository {
  final Box<PendingSale> _pendingSalesBox;
  final SessionService _sessionService;

  LocalSaleRepository(this._pendingSalesBox, this._sessionService);

  /// Expose un Stream des ventes en attente pour le magasin actuel, filtrées pour aujourd'hui.
  Stream<List<PendingSale>> watchTodayPendingSales() {
    return _pendingSalesBox.watch().map<List<PendingSale>>((_) {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) {
        return [];
      }
      return _getTodaySalesFromBox(storeId);
    }).handleError((e) {
      debugPrint('Erreur dans watchTodayPendingSales: $e');
      return <PendingSale>[];
    });
  }

  /// Calcule le total des ventes en attente pour aujourd'hui.
  Stream<double> watchTodayPendingSalesTotal() {
    return watchTodayPendingSales().map((sales) {
      return sales.fold(0.0, (sum, sale) => sum + sale.totalAmount);
    }).handleError((e) {
      debugPrint('Erreur dans watchTodayPendingSalesTotal: $e');
      return 0.0;
    });
  }

  List<PendingSale> _getTodaySalesFromBox(String storeId) {
    final now = DateTime.now();
    return _pendingSalesBox.values
        .where((sale) =>
            sale.storeId == storeId &&
            sale.createdAt.year == now.year &&
            sale.createdAt.month == now.month &&
            sale.createdAt.day == now.day)
        .toList();
  }
}
