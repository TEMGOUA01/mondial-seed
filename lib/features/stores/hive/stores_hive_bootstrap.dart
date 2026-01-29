import '../../../core/hive/hive_adapter_registry.dart';
import '../models/store_adapter.dart';

class StoresHiveBootstrap {
  static void registerAdapters() {
    HiveAdapterRegistry.register(StoreAdapter());
  }
}
