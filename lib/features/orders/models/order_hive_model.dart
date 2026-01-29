import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'order_model.dart';

/// Adapter personnalisé pour OrderHiveModel qui gère les données corrompues/null
/// Utilisé pour éviter les crashes Hive avec l'évolution du schéma
class OrderHiveModelAdapter extends TypeAdapter<OrderHiveModel> {
  @override
  final int typeId = 4;

  @override
  OrderHiveModel read(BinaryReader reader) {
    try {
      final numOfFields = reader.readByte();
      final fields = <int, dynamic>{
        for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
      };

      // Utilisation du constructeur safe pour gérer les valeurs null
      return OrderHiveModel.safe(
        localId: fields[0] as String?,
        orderId: fields[1] as String?,
        type: fields[2] as String?,
        storeId: fields[3] as String?,
        totalAmount: fields[4] as double?,
        status: fields[5] as String?,
        createdAt: fields[6] as DateTime?,
        isOffline: fields[7] as bool?,
        synced: fields[8] as bool?,
      );
    } catch (e) {
      // En cas d'erreur de désérialisation, créer une commande vide sécurisée
      debugPrint(
        '⚠️ OrderHiveModelAdapter: Erreur de désérialisation, création d\'une commande vide: $e',
      );
      return OrderHiveModel.safe();
    }
  }

  @override
  void write(BinaryWriter writer, OrderHiveModel obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.localId)
      ..writeByte(1)
      ..write(obj.orderId)
      ..writeByte(2)
      ..write(obj.type)
      ..writeByte(3)
      ..write(obj.storeId)
      ..writeByte(4)
      ..write(obj.totalAmount)
      ..writeByte(5)
      ..write(obj.status)
      ..writeByte(6)
      ..write(obj.createdAt)
      ..writeByte(7)
      ..write(obj.isOffline)
      ..writeByte(8)
      ..write(obj.synced);
  }
}

/// Modèle sécurisé pour les commandes Hive
/// Compatible avec les anciennes données corrompues
class OrderHiveModel {
  final String localId;
  final String orderId;
  final String type;
  final String storeId;
  final double totalAmount;
  final String status;
  final DateTime createdAt;
  final bool isOffline;
  final bool synced;

  /// Constructeur sécurisé avec valeurs par défaut pour rétrocompatibilité
  /// Évite les crashes Hive avec données corrompues/null
  OrderHiveModel({
    required this.localId,
    required this.orderId,
    required this.type,
    required this.storeId,
    required this.totalAmount,
    required this.status,
    required this.createdAt,
    required this.isOffline,
    this.synced = false, // Par défaut non synchronisé pour les données Hive
  });

  /// Factory pour créer depuis des données potentiellement corrompues
  /// Utilisé par l'adapter Hive en cas de données null
  factory OrderHiveModel.safe({
    String? localId,
    String? orderId,
    String? type,
    String? storeId,
    double? totalAmount,
    String? status,
    DateTime? createdAt,
    bool? isOffline,
    bool? synced,
  }) {
    return OrderHiveModel(
      localId: localId ?? '',
      orderId: orderId ?? '',
      type: type ?? 'sale',
      storeId: storeId ?? '',
      totalAmount: totalAmount ?? 0.0,
      status: status ?? 'pending',
      createdAt: createdAt ?? DateTime.now(),
      isOffline: isOffline ?? true,
      synced: synced ?? false,
    );
  }

  /// Créer depuis OrderModel (pour sauvegarder offline)
  factory OrderHiveModel.fromOrderModel(String orderId, OrderModel order, {bool fromFirestore = false}) {
    return OrderHiveModel(
      localId: '${order.storeId}_${orderId}_${DateTime.now().millisecondsSinceEpoch}',
      orderId: orderId,
      type: order.type,
      storeId: order.storeId,
      totalAmount: order.totalAmount,
      status: order.status,
      createdAt: order.createdAt,
      isOffline: fromFirestore ? false : true, // Si depuis Firestore, pas offline
      synced: fromFirestore ? true : false, // Si depuis Firestore, déjà synchronisé
    );
  }

  /// Créer une copie synchronisée
  OrderHiveModel copyWithSynced() {
    return OrderHiveModel(
      localId: localId,
      orderId: orderId,
      type: type,
      storeId: storeId,
      totalAmount: totalAmount,
      status: status,
      createdAt: createdAt,
      isOffline: false, // Maintenant synchronisée
      synced: true, // Marquer comme synchronisée
    );
  }

  /// Convertir vers OrderModel (pour l'affichage)
  OrderModel toOrderModel() {
    return OrderModel(
      id: orderId,
      localId: localId,
      firestoreId: orderId, // Pour les commandes synchronisées, orderId = firestoreId
      type: type,
      storeId: storeId,
      totalAmount: totalAmount,
      status: status,
      createdAt: createdAt,
      isSynced: synced,
    );
  }

}
