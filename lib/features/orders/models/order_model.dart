import 'package:cloud_firestore/cloud_firestore.dart';

class OrderModel {
  final String id;
  final String type;
  final String storeId;
  final double totalAmount;
  final String status;
  final DateTime createdAt;

  // Champs préparatoires pour le mode offline (futur)
  // TODO: Ajouter Hive annotations quand offline sera implémenté
  // @HiveField(6)
  final bool isOffline;

  // Statut de synchronisation avec Firestore
  // @HiveField(7)
  final bool synced;

  OrderModel({
    required this.id,
    required this.type,
    required this.storeId,
    required this.totalAmount,
    required this.status,
    required this.createdAt,
    this.isOffline = false, // Par défaut false (commande synchronisée)
    this.synced = true, // Par défaut true (synchronisé)
  });

  // Créer depuis Firestore
  factory OrderModel.fromFirestore(DocumentSnapshot doc) {
    // Conversion sûre des données Firestore
    final rawData = doc.data();
    final data = rawData is Map<String, dynamic>
        ? rawData
        : rawData is Map
            ? Map<String, dynamic>.fromEntries(
                rawData.entries.map((entry) => MapEntry(
                  entry.key.toString(),
                  entry.value,
                )),
              )
            : <String, dynamic>{};

    return OrderModel(
      id: doc.id,
      type: data['type'] ?? 'sale',
      storeId: data['storeId'] ?? '',
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      status: data['status'] ?? 'pending',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isOffline: false, // Les commandes Firestore sont synchronisées
      synced: true, // Les données Firestore sont synchronisées
    );
  }

  // Convertir pour Firestore
  Map<String, dynamic> toFirestore() {
    return {
      'type': type,
      'storeId': storeId,
      'totalAmount': totalAmount,
      'status': status,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }

  // Copie avec modifications
  OrderModel copyWith({
    String? id,
    String? type,
    String? storeId,
    double? totalAmount,
    String? status,
    DateTime? createdAt,
    bool? isOffline,
    bool? synced,
  }) {
    return OrderModel(
      id: id ?? this.id,
      type: type ?? this.type,
      storeId: storeId ?? this.storeId,
      totalAmount: totalAmount ?? this.totalAmount,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      isOffline: isOffline ?? this.isOffline,
      synced: synced ?? this.synced,
    );
  }
}
