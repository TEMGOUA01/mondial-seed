import 'package:flutter/foundation.dart';
 
import 'hive_adapter_registry.dart';
import '../models/sync_operation.dart';

/// Adaptateurs Hive pour la sérialisation des objets personnalisés
class HiveAdapters {
  static void register() {
    // Enregistrer tous les adaptateurs Hive de manière sûre (idempotente)
    try {
      HiveAdapterRegistry.register(SyncOperationAdapter());
      debugPrint('✅ HiveAdapters: SyncOperationAdapter enregistré');
    } catch (e) {
      debugPrint('⚠️ HiveAdapters: SyncOperationAdapter non enregistré (peut déjà exister) : $e');
    }
  }
}
