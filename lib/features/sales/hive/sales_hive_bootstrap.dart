import '../../../core/hive/hive_adapter_registry.dart';
import '../models/pending_sale.dart';
import '../models/cart_item.dart';

class SalesHiveBootstrap {
  static void registerAdapters() {
    HiveAdapterRegistry.register(PendingSaleAdapter());
    HiveAdapterRegistry.register(CartItemAdapter());
  }
}
