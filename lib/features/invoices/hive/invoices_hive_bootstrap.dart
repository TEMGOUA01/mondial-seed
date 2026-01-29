import '../../../core/hive/hive_adapter_registry.dart';
import '../models/invoice_hive_model.dart';

class InvoicesHiveBootstrap {
  static void registerAdapters() {
    HiveAdapterRegistry.register(InvoiceHiveModelAdapter());
  }
}
