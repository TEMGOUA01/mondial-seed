import '../../../core/hive/hive_adapter_registry.dart';
import '../models/product.dart';
import '../models/stock_movement_adapter.dart';
import '../models/inventory_item_adapter.dart';
import '../models/embedded_stock.dart';

class InventoryHiveBootstrap {
  static void registerAdapters() {
    HiveAdapterRegistry.register(ProductAdapter());
    HiveAdapterRegistry.register(StockMovementAdapter());
    HiveAdapterRegistry.register(InventoryItemAdapter());
    HiveAdapterRegistry.register(EmbeddedStockAdapter());
  }
}
