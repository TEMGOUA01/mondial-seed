import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

class HiveAdapterRegistry {
  static void register<T>(TypeAdapter<T> adapter) {
    try {
      final typeId = adapter.typeId;
      if (Hive.isAdapterRegistered(typeId)) {
        return;
      }
      Hive.registerAdapter<T>(adapter);
      debugPrint('✅ HiveAdapterRegistry: adapter enregistré (typeId=$typeId)');
    } catch (e) {
      debugPrint('⚠️ HiveAdapterRegistry: adapter non enregistré (peut déjà exister): $e');
    }
  }
}
