import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

/// Adapter personnalisé pour SyncOperation qui gère les données corrompues/null
/// Utilisé pour éviter les crashes Hive avec l'évolution du schéma
class SyncOperationAdapter extends TypeAdapter<SyncOperation> {
  @override
  final int typeId = 10;

  @override
  SyncOperation read(BinaryReader reader) {
    try {
      final numOfFields = reader.readByte();
      final fields = <int, dynamic>{
        for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
      };

      // Conversion sûre des données Map
      Map<String, dynamic> safeData = {};
      if (fields[2] != null) {
        if (fields[2] is Map<String, dynamic>) {
          safeData = fields[2] as Map<String, dynamic>;
        } else if (fields[2] is Map) {
          // Conversion depuis Map<dynamic, dynamic>
          safeData = Map<String, dynamic>.fromEntries(
            (fields[2] as Map).entries.map((entry) => MapEntry(
              entry.key.toString(),
              entry.value,
            )),
          );
        }
      }

      return SyncOperation(
        id: fields[0] as String? ?? '',
        type: fields[1] as SyncOperationType? ?? SyncOperationType.sale,
        data: safeData,
        status: fields[3] as SyncStatus? ?? SyncStatus.pending,
        createdAt: fields[4] as DateTime?,
        syncedAt: fields[5] as DateTime?,
        retryCount: fields[6] as int? ?? 0,
        errorMessage: fields[7] as String?,
        priority: fields[8] as int? ?? 0,
        userId: fields[9] as String?,
        storeId: fields[10] as String?,
        operationId: fields[11] as String?,
      );
    } catch (e) {
      debugPrint('⚠️ SyncOperationAdapter: Erreur de désérialisation, création d\'opération vide: $e');
      return SyncOperation(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        type: SyncOperationType.sale,
        data: {},
        status: SyncStatus.failed,
        createdAt: DateTime.now(),
        retryCount: 0,
      );
    }
  }

  @override
  void write(BinaryWriter writer, SyncOperation obj) {
    writer
      ..writeByte(12)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.type)
      ..writeByte(2)
      ..write(obj.data)
      ..writeByte(3)
      ..write(obj.status)
      ..writeByte(4)
      ..write(obj.createdAt)
      ..writeByte(5)
      ..write(obj.syncedAt)
      ..writeByte(6)
      ..write(obj.retryCount)
      ..writeByte(7)
      ..write(obj.errorMessage)
      ..writeByte(8)
      ..write(obj.priority)
      ..writeByte(9)
      ..write(obj.userId)
      ..writeByte(10)
      ..write(obj.storeId)
      ..writeByte(11)
      ..write(obj.operationId);
  }
}

/// Types d'opérations qui peuvent être synchronisées
enum SyncOperationType {
  sale,
  order,
  invoice,
  productUpdate,
  stockMovement,
  userAction,
}

/// Statut de synchronisation d'une opération
enum SyncStatus {
  pending,     // En attente de synchronisation
  syncing,     // En cours de synchronisation
  completed,   // Synchronisée avec succès
  failed,      // Échec de synchronisation
  retry,       // En attente de retry
}

/// Modèle sécurisé pour les opérations de synchronisation
/// Compatible avec les anciennes données corrompues
class SyncOperation {
  final String id;
  final SyncOperationType type;
  final Map<String, dynamic> data;
  final SyncStatus status;
  final DateTime createdAt;
  final DateTime? syncedAt;
  final int retryCount;
  final String? errorMessage;
  final int priority; // 1 = basse, 5 = haute
  final String? userId;
  final String? storeId;
  final String? operationId;

  SyncOperation({
    required this.id,
    required this.type,
    required this.data,
    this.status = SyncStatus.pending,
    DateTime? createdAt,
    this.syncedAt,
    this.retryCount = 0,
    this.errorMessage,
    this.priority = 3,
    this.userId,
    this.storeId,
    this.operationId,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Crée une copie avec des propriétés modifiées
  SyncOperation copyWith({
    String? id,
    SyncOperationType? type,
    Map<String, dynamic>? data,
    SyncStatus? status,
    DateTime? createdAt,
    DateTime? syncedAt,
    int? retryCount,
    String? errorMessage,
    int? priority,
    String? userId,
    String? storeId,
    String? operationId,
  }) {
    return SyncOperation(
      id: id ?? this.id,
      type: type ?? this.type,
      data: data ?? this.data,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      syncedAt: syncedAt ?? this.syncedAt,
      retryCount: retryCount ?? this.retryCount,
      errorMessage: errorMessage ?? this.errorMessage,
      priority: priority ?? this.priority,
      userId: userId ?? this.userId,
      storeId: storeId ?? this.storeId,
      operationId: operationId ?? this.operationId,
    );
  }

  /// Marque l'opération comme en cours de synchronisation
  SyncOperation markAsSyncing() {
    return copyWith(
      status: SyncStatus.syncing,
      retryCount: retryCount + 1,
    );
  }

  /// Marque l'opération comme terminée
  SyncOperation markAsCompleted() {
    return copyWith(
      status: SyncStatus.completed,
      syncedAt: DateTime.now(),
      errorMessage: null,
    );
  }

  /// Marque l'opération comme échouée
  SyncOperation markAsFailed(String error) {
    return copyWith(
      status: SyncStatus.failed,
      errorMessage: error,
    );
  }

  /// Marque l'opération pour retry
  SyncOperation markForRetry() {
    return copyWith(
      status: SyncStatus.retry,
      errorMessage: null,
    );
  }

  /// Vérifie si l'opération peut être retentée
  bool canRetry() {
    return retryCount < 5 && status != SyncStatus.completed;
  }

  /// Calcule le délai avant le prochain retry (backoff exponentiel)
  Duration getNextRetryDelay() {
    // 30 secondes * 2^(retryCount - 1), max 5 minutes
    final delaySeconds = 30 * (1 << (retryCount - 1));
    return Duration(seconds: delaySeconds.clamp(30, 300));
  }

  @override
  String toString() {
    return 'SyncOperation(id: $id, type: $type, status: $status, retryCount: $retryCount, priority: $priority)';
  }
}
