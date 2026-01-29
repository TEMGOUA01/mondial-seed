import '../../../core/hive/hive_adapter_registry.dart';
import '../models/order_hive_model.dart';

class OrdersHiveBootstrap {
  static void registerAdapters() {
    HiveAdapterRegistry.register(OrderHiveModelAdapter());
  }
}
