import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import '../../features/sales/models/pending_sale.dart';
import '../../features/sales/models/cart_item.dart';
import '../../features/inventory/models/product.dart';
import '../../features/inventory/models/stock_movement_adapter.dart';
import '../../features/orders/models/order_hive_model.dart';
import '../../features/invoices/models/invoice_hive_model.dart';
import '../models/sync_operation.dart';

/// Adaptateurs Hive pour la sérialisation des objets personnalisés
class HiveAdapters {
  static void register() {
    // Enregistrer tous les adaptateurs Hive de manière sûre (idempotente)
    try {
      Hive.registerAdapter(PendingSaleAdapter());
      debugPrint('✅ HiveAdapters: PendingSaleAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: PendingSaleAdapter non enregistré (peut déjà exister) : $e');
    }

    try {
      Hive.registerAdapter(CartItemAdapter());
      debugPrint('✅ HiveAdapters: CartItemAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: CartItemAdapter non enregistré (peut déjà exister) : $e');
    }

    try {
      Hive.registerAdapter(ProductAdapter());
      debugPrint('✅ HiveAdapters: ProductAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: ProductAdapter non enregistré (peut déjà exister) : $e');
    }

    try {
      Hive.registerAdapter(StockMovementAdapter());
      debugPrint('✅ HiveAdapters: StockMovementAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: StockMovementAdapter non enregistré (peut déjà exister) : $e');
    }

    try {
      Hive.registerAdapter(OrderHiveModelAdapter());
      debugPrint('✅ HiveAdapters: OrderHiveModelAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: OrderHiveModelAdapter non enregistré (peut déjà exister) : $e');
    }

    try {
      Hive.registerAdapter(InvoiceHiveModelAdapter());
      debugPrint('✅ HiveAdapters: InvoiceHiveModelAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: InvoiceHiveModelAdapter non enregistré (peut déjà exister) : $e');
    }

    try {
      Hive.registerAdapter(SyncOperationAdapter());
      debugPrint('✅ HiveAdapters: SyncOperationAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: SyncOperationAdapter non enregistré (peut déjà exister) : $e');
    }
  }
}
