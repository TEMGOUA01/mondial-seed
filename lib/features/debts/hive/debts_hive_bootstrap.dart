import '../../../core/hive/hive_adapter_registry.dart';
import '../models/debt.dart';

class DebtsHiveBootstrap {
  static void registerAdapters() {
    HiveAdapterRegistry.register(DebtAdapter());
  }
}
